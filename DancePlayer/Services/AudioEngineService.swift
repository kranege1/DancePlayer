//
//  AudioEngineService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Native low-latency audio playback pipeline using AVAudioEngine and AVAudioUnitTimePitch.
//

import Foundation
import AVFoundation
import Combine

@Observable
public final class AudioEngineService: @unchecked Sendable {
    public static let shared = AudioEngineService()
    
    // Playback state
    public var isPlaying: Bool = false
    public var currentTime: TimeInterval = 0.0
    public var duration: TimeInterval = 0.0
    public var playbackSpeedPct: Double = 0.0 // -30% to +30%
    public var pitchSemiTones: Double = 0.0 // -6 to +6
    public var volume: Float = 1.0 {
        didSet {
            playerNode.volume = max(0.0, min(1.0, volume * musicVolumeMultiplier))
        }
    }
    /// Music track relative volume factor adjusted by the DJ / Voice Count mixer (0.0 .. 1.0)
    public var musicVolumeMultiplier: Float = 1.0 {
        didSet {
            playerNode.volume = max(0.0, min(1.0, volume * musicVolumeMultiplier))
        }
    }
    
    // Current Track Info
    public var currentTrackTitle: String = ""
    public var currentTrackArtist: String = ""
    public var currentTrackDanceType: DanceType = .other
    
    // WDSF Timed mode parameters
    public var wdsfTimedMode: Bool = true
    public var targetPlaytimeSec: TimeInterval = 90.0
    public var cueStartSec: TimeInterval = 0.0
    public var fadeDurationSec: TimeInterval = 5.0
    
    /// Actual performed time on the current dance, accumulated from every
    /// played piece only. Scrubbing, seeking and pauses never advance it, so
    /// starting the dancers 10 s after the song start still shows 00:00.
    public var performedPlaytimeSec: TimeInterval = 0
    /// Track position where the last measured play piece ended.
    private var lastMeasuredTime: TimeInterval = 0
    
    /// Adds more playtime (e.g. +5 seconds) to the current playing track
    public func addPlaytime(seconds: TimeInterval = 5.0) {
        targetPlaytimeSec += seconds
        // Reset fade out notice so that if we were in the middle of fading out, fade out will recalculate cleanly
        hasPostedFadeOutNotice = false
        debugLog("Extended playtime by \(seconds)s. New target playtime: \(targetPlaytimeSec)s")
    }
    
    // Core Audio Engine components. They are built in `init` on a background
    // queue, because AVAudioEngine's initializers, graph setup and `start()`
    // reach into AVAudioSession and can activate it — work iOS reports as a
    // main-thread hang risk.
    private let engine: AVAudioEngine
    private let playerNode: AVAudioPlayerNode
    private let timePitchUnit: AVAudioUnitTimePitch
    private let clickPlayerNode: AVAudioPlayerNode
    private let clickBuffers: [ClickLevel: AVAudioPCMBuffer]
    private var audioFile: AVAudioFile?
    
    public enum ClickLevel: Sendable {
        case downbeat
        case focus
        case beat
        case subdivision
    }
    
    // Timing & synchronization
    private var timer: Timer?
    private var seekFrameOffset: AVAudioFramePosition = 0
    private var audioSampleRate: Double = 44100.0
    private var audioLengthFrames: AVAudioFramePosition = 0
    private var hasPostedFadeOutNotice: Bool = false
    
    /// Guards against a stale asynchronous activation starting playback after
    /// the user already paused or switched tracks.
    private var playRequestToken: Int = 0
    
    /// When > 0, the current track ramps up from silence over this many seconds
    /// after a crossfade start.
    private var crossfadeInDuration: TimeInterval = 0
    
    public init() {
        // Initialize timed mode parameters from persisted SettingsStore
        let saved = SettingsStore.shared.settings
        self.wdsfTimedMode = saved.wdsfTimedMode
        self.targetPlaytimeSec = saved.targetPlaytimeSec
        self.fadeDurationSec = saved.fadeDurationSec
        
        var builtEngine: AVAudioEngine!
        var builtPlayer: AVAudioPlayerNode!
        var builtPitch: AVAudioUnitTimePitch!
        var builtClickPlayer: AVAudioPlayerNode!
        let clickFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let generatedClicks: [ClickLevel: AVAudioPCMBuffer] = [
            .downbeat: Self.makeClickBuffer(format: clickFormat, freqStart: 1560, freqEnd: 980, durationMs: 38, amplitude: 1.0),
            .focus: Self.makeClickBuffer(format: clickFormat, freqStart: 1120, freqEnd: 820, durationMs: 28, amplitude: 0.78),
            .beat: Self.makeClickBuffer(format: clickFormat, freqStart: 820, freqEnd: 660, durationMs: 24, amplitude: 0.58),
            .subdivision: Self.makeClickBuffer(format: clickFormat, freqStart: 640, freqEnd: 540, durationMs: 16, amplitude: 0.38)
        ].compactMapValues { $0 }
        
        // `sync` on a global queue may run inline on the caller's thread, so the
        // graph is built with an explicit semaphore hand-off. The work happens
        // on a worker thread; the main thread only waits for the ready signal.
        let graphReady = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            defer { graphReady.signal() }
            
            #if os(iOS) || os(visionOS) || os(tvOS)
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(
                    .playback,
                    mode: .default,
                    options: [.allowBluetoothHFP, .allowAirPlay]
                )
                try session.setActive(true)
            } catch {
                debugLog("Failed to configure AVAudioSession: \(error)")
            }
            #endif
            
            builtEngine = AVAudioEngine()
            builtPlayer = AVAudioPlayerNode()
            builtPitch = AVAudioUnitTimePitch()
            builtClickPlayer = AVAudioPlayerNode()
            
            // Pitch-preserving time stretch
            builtPitch.overlap = 8.0
            
            builtEngine.attach(builtPlayer)
            builtEngine.attach(builtPitch)
            builtEngine.attach(builtClickPlayer)
            
            do {
                try builtEngine.connectNode(builtPlayer, to: builtPitch, format: nil)
                try builtEngine.connectNode(builtPitch, to: builtEngine.mainMixerNode, format: nil)
                try builtEngine.connectNode(builtClickPlayer, to: builtEngine.mainMixerNode, format: clickFormat)
                try builtEngine.start()
                builtClickPlayer.play()
                // Pre-warm clickPlayerNode with a silent buffer so the very first
                // audible click never triggers lazy CoreAudio graph allocation.
                if let warmup = generatedClicks[.beat] {
                    builtClickPlayer.volume = 0.0
                    builtClickPlayer.scheduleBuffer(warmup, at: nil, options: [], completionHandler: nil)
                }
            } catch {
                debugLog("Failed to build/start AVAudioEngine: \(error)")
            }
        }
        graphReady.wait()
        
        self.engine = builtEngine
        self.playerNode = builtPlayer
        self.timePitchUnit = builtPitch
        self.clickPlayerNode = builtClickPlayer
        self.clickBuffers = generatedClicks
        
        // Master volume and mixer balance are persisted settings. Apply them
        // before the first track loads so music and count start on the same
        // ceiling instead of music defaulting to 100%.
        self.volume = Float(max(0.0, min(1.0, saved.audioCountVolume)))
        self.musicVolumeMultiplier = PlayerSettings.musicMixGain(for: saved.countVoiceBalance)
        self.playerNode.volume = max(0.0, min(1.0, self.volume * self.musicVolumeMultiplier))
    }
    
    /// Synchronize engine runtime timing and fade settings with player settings
    public func syncSettings(wdsfTimedMode: Bool, targetPlaytimeSec: TimeInterval, fadeDurationSec: TimeInterval) {
        self.wdsfTimedMode = wdsfTimedMode
        self.targetPlaytimeSec = targetPlaytimeSec
        self.fadeDurationSec = fadeDurationSec
    }
    
    /// Re-activates the shared audio session off the main thread and reports
    /// back on the main queue. `setActive` has no async variant, so this keeps
    /// the main thread responsive when playback resumes after an interruption.
    private func activateAudioSession(completion: (() -> Void)? = nil) {
        #if os(iOS) || os(visionOS) || os(tvOS)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(
                    .playback,
                    mode: .default,
                    options: [.allowBluetoothHFP, .allowAirPlay]
                )
                try session.setActive(true)
            } catch {
                debugLog("AVAudioSession activation error: \(error)")
            }
            
            if let completion {
                DispatchQueue.main.async(execute: completion)
            }
        }
        #else
        completion?()
        #endif
    }
    
    public func loadTrack(from url: URL, cueStart: TimeInterval = 0.0, targetPlaytime: TimeInterval = 90.0) throws {
        stop()
        crossfadeInDuration = 0
        
        let file = try AVAudioFile(forReading: url)
        self.audioFile = file
        self.audioSampleRate = file.processingFormat.sampleRate
        self.audioLengthFrames = file.length
        self.duration = Double(file.length) / file.processingFormat.sampleRate
        self.cueStartSec = cueStart
        self.targetPlaytimeSec = targetPlaytime
        self.currentTime = cueStart
        self.performedPlaytimeSec = 0
        self.lastMeasuredTime = cueStart
        
        // Reconnect with explicit audio file format to avoid mixer mismatch
        let format = file.processingFormat
        engine.disconnectNodeOutput(playerNode)
        engine.disconnectNodeOutput(timePitchUnit)
        try engine.connectNode(playerNode, to: timePitchUnit, format: format)
        try engine.connectNode(timePitchUnit, to: engine.mainMixerNode, format: format)
        
        ensureEngineRunning()
        
        scheduleBuffer(from: cueStart)
    }
    
    private func scheduleBuffer(from timeSec: TimeInterval) {
        guard let file = audioFile else { return }
        
        playerNode.stop()
        
        let startFrame = AVAudioFramePosition(max(0, timeSec * audioSampleRate))
        let remainingFrames = max(0, audioLengthFrames - startFrame)
        guard remainingFrames > 0 else { return }
        
        seekFrameOffset = startFrame
        
        playerNode.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: AVAudioFrameCount(remainingFrames),
            at: nil,
            completionHandler: nil
        )
    }
    
    public func play() {
        guard audioFile != nil else {
            debugLog("Cannot play: audioFile is nil")
            return
        }
        
        playRequestToken += 1
        let requestToken = playRequestToken
        
        // Reactivate before starting, but never on the main thread.
        activateAudioSession { [weak self] in
            guard let self, self.playRequestToken == requestToken else { return }
            self.beginPlayback()
        }
    }
    
    /// Runs on the main queue once the audio session is active.
    private func beginPlayback() {
        ensureEngineRunning()
        
        // Re-anchor the play-piece measurement; time spent paused is not
        // performed time.
        lastMeasuredTime = currentTime
        do {
            try playerNode.playAudio()
        } catch {
            debugLog("Failed to start AVAudioPlayerNode: \(error)")
            return
        }
        isPlaying = true
        startTimer()
        
        let rate = Float(1.0 + (playbackSpeedPct / 100.0))
        NowPlayingService.shared.updateNowPlaying(
            title: currentTrackTitle,
            artist: currentTrackArtist,
            danceType: currentTrackDanceType,
            currentTime: currentTime,
            duration: duration,
            playbackRate: rate
        )
    }
    
    /// Starts the engine off the main thread when it is not running, so
    /// AVAudioSession activation never happens during UI work.
    private func ensureEngineRunning() {
        guard !engine.isRunning else { return }
        
        let ready = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else {
                ready.signal()
                return
            }
            try? self.engine.start()
            ready.signal()
        }
        ready.wait()
    }
    
    /// Starts the current track from silence and ramps up over `duration` — used
    /// for the song-to-song handover when crossfade is enabled.
    public func armCrossfadeIn(duration: TimeInterval = 5.0) {
        crossfadeInDuration = max(0.2, duration)
        playerNode.volume = 0
        hasPostedFadeOutNotice = false
    }
    
    /// Returns true while the crossfade fade-in owns the player volume.
    private func applyCrossfadeIn(effectiveTime: TimeInterval, baseVolume: Float) -> Bool {
        guard crossfadeInDuration > 0 else { return false }
        let elapsed = max(0, effectiveTime - cueStartSec)
        let progress = min(1.0, elapsed / crossfadeInDuration)
        playerNode.volume = baseVolume * Float(progress)
        if progress >= 1.0 {
            crossfadeInDuration = 0
            playerNode.volume = baseVolume
        }
        return true
    }
    
    public func pause() {
        playRequestToken += 1
        // Bank the last piece up to the latest known position before the
        // timer stops; anything beyond that is pause time.
        measurePerformedPiece(at: currentTime)
        lastMeasuredTime = currentTime
        playerNode.pause()
        isPlaying = false
        stopTimer()
        
        NowPlayingService.shared.updateNowPlaying(
            title: currentTrackTitle,
            artist: currentTrackArtist,
            danceType: currentTrackDanceType,
            currentTime: currentTime,
            duration: duration,
            playbackRate: 0.0
        )
    }
    
    public func stop() {
        playRequestToken += 1
        playerNode.stop()
        isPlaying = false
        stopTimer()
        currentTime = cueStartSec
        lastMeasuredTime = cueStartSec
        NowPlayingService.shared.clearNowPlaying()
    }
    
    public func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }
    
    public func seek(to time: TimeInterval) {
        let clampedTime = max(0, min(duration, time))
        currentTime = clampedTime
        // Anchor before moving: the seek jump is not performed time.
        lastMeasuredTime = clampedTime
        let wasPlaying = isPlaying
        
        scheduleBuffer(from: clampedTime)
        
        let rate = wasPlaying ? Float(1.0 + (playbackSpeedPct / 100.0)) : 0.0
        NowPlayingService.shared.updateNowPlaying(
            title: currentTrackTitle,
            artist: currentTrackArtist,
            danceType: currentTrackDanceType,
            currentTime: clampedTime,
            duration: duration,
            playbackRate: rate
        )
        
        if wasPlaying {
            try? playerNode.playAudio()
        }
    }
    
    public func setSpeed(percentage: Double) {
        self.playbackSpeedPct = max(-30.0, min(30.0, percentage))
        let rate = Float(1.0 + (playbackSpeedPct / 100.0))
        timePitchUnit.rate = rate
    }
    
    public func setPitch(semiTones: Double) {
        self.pitchSemiTones = max(-6.0, min(6.0, semiTones))
        let cents = Float(pitchSemiTones * 100.0)
        timePitchUnit.pitch = cents
    }
    
    private func startTimer() {
        stopTimer()
        // The timer is added to the main run loop, so the main-actor state
        // update is safe to assert here (and silences the actor warning).
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.updatePlaybackTime()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        self.timer = t
    }
    
    /// Adds the distance travelled since the last measurement to
    /// `performedPlaytimeSec`. Rewinds and seeks (which move the clock
    /// backwards or jump it without playing) contribute nothing.
    private func measurePerformedPiece(at time: TimeInterval) {
        let delta = time - lastMeasuredTime
        if delta > 0, delta <= 1.0 {
            performedPlaytimeSec += delta
        }
        lastMeasuredTime = time
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    @MainActor
    private func updatePlaybackTime() {
        guard isPlaying, let nodeTime = playerNode.lastRenderTime, let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return
        }
        
        let elapsed = Double(playerTime.sampleTime) / audioSampleRate
        let effectiveTime = (Double(seekFrameOffset) / audioSampleRate) + elapsed
        
        self.currentTime = effectiveTime
        measurePerformedPiece(at: effectiveTime)
        
        // Immediately sync rhythmic counting state with precise audio time
        if let track = QueueController.shared.currentTrack {
            RhythmicCountingService.shared.update(
                currentTime: effectiveTime,
                track: track,
                settings: SettingsStore.shared.settings
            )
        }
        
        // A timed window that ends exactly at the track end used to fire both
        // `.wdsfTrackDidFinish` and `.trackDidReachEnd` in the same tick, which made
        // the queue start the transition twice (double break, double applause).
        var didPostTimedFinish = false
        
        // Handle WDSF Fade-Out
        if wdsfTimedMode {
            let endTime = cueStartSec + targetPlaytimeSec
            let fadeStartTime = endTime - fadeDurationSec
            
            let baseVolume = max(0.0, min(1.0, volume * musicVolumeMultiplier))
            if effectiveTime >= fadeStartTime && effectiveTime < endTime {
                // Smooth equal-power S-curve (cosine) fade-out to eliminate step-gain "clicks"
                let normalizedProgress = max(0.0, min(1.0, (endTime - effectiveTime) / fadeDurationSec))
                let smoothFactor = Float(0.5 * (1.0 - cos(Double(normalizedProgress) * .pi)))
                let targetVol = max(0.0, min(1.0, baseVolume * smoothFactor))
                
                // Apply the curve directly. The former extra exponential smoothing lagged
                // behind it and, combined with an irregular 60 Hz main-thread timer, stepped
                // audibly — that was the "stumble" during the fade.
                playerNode.volume = targetVol
                
                // Notify once when fade-out begins (for applause fade-in crossfade)
                if !hasPostedFadeOutNotice {
                    hasPostedFadeOutNotice = true
                    NotificationCenter.default.post(name: .trackWillFadeOut, object: nil, userInfo: ["duration": fadeDurationSec])
                }
            } else if effectiveTime >= endTime {
                // Smoothly finish at absolute zero before stopping node to avoid DC-offset pop
                playerNode.volume = 0.0
                hasPostedFadeOutNotice = false
                
                // Advance to pause and post finish notification
                pause()
                didPostTimedFinish = true
                NotificationCenter.default.post(name: .wdsfTrackDidFinish, object: nil)
            } else {
                // Normal playback prior to fade-out: smoothly transition to base volume
                if !applyCrossfadeIn(effectiveTime: effectiveTime, baseVolume: baseVolume) {
                    let currentVol = playerNode.volume
                    if abs(currentVol - baseVolume) > 0.01 {
                        playerNode.volume = currentVol + (baseVolume - currentVol) * 0.3
                    } else {
                        playerNode.volume = baseVolume
                    }
                }
                hasPostedFadeOutNotice = false
            }
        } else {
            let baseVolume = max(0.0, min(1.0, volume * musicVolumeMultiplier))
            if !applyCrossfadeIn(effectiveTime: effectiveTime, baseVolume: baseVolume) {
                playerNode.volume = baseVolume
            }
            hasPostedFadeOutNotice = false
        }
        
        if effectiveTime >= duration && !didPostTimedFinish {
            playerNode.volume = 0.0
            stop()
            hasPostedFadeOutNotice = false
            NotificationCenter.default.post(name: .trackDidReachEnd, object: nil)
        }
    }
    
    // MARK: - Low-Latency Click Metronome
    
    /// Plays a synthesized, accented click directly through the shared AVAudioEngine
    /// graph so it stays sample-locked to the music without AVAudioPlayer jitter.
    public func playClick(level: ClickLevel, volume: Float = 1.0) {
        guard let buffer = clickBuffers[level] else { return }
        if !engine.isRunning {
            try? engine.start()
        }
        clickPlayerNode.volume = max(0.0, min(1.0, volume))
        if !clickPlayerNode.isPlaying {
            clickPlayerNode.play()
        }
        clickPlayerNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }
    
    private static func makeClickBuffer(
        format: AVAudioFormat,
        freqStart: Double,
        freqEnd: Double,
        durationMs: Double,
        amplitude: Float
    ) -> AVAudioPCMBuffer? {
        let sampleRate = format.sampleRate
        let frameCount = AVAudioFrameCount((durationMs / 1000.0) * sampleRate)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = frameCount
        
        var phase = 0.0
        let total = Double(frameCount)
        for i in 0..<Int(frameCount) {
            let progress = Double(i) / total
            let freq = freqStart + (freqEnd - freqStart) * progress
            phase += 2.0 * .pi * freq / sampleRate
            
            // Fast 1.2 ms attack, punchy harmonic body, and clean exponential decay
            // so the click cuts cleanly through compressed dance music.
            let attack = min(1.0, Double(i) / (0.0012 * sampleRate))
            let decay = exp(-4.0 * progress)
            let fundamental = sin(phase)
            let harmonic = 0.35 * sin(phase * 2.0)
            let raw = Float((fundamental + harmonic) * 0.75 * attack * decay) * amplitude
            channel[i] = max(-1.0, min(1.0, raw))
        }
        return buffer
    }
}

extension Notification.Name {
    public static let trackWillFadeOut = Notification.Name("trackWillFadeOut")
    public static let wdsfTrackDidFinish = Notification.Name("wdsfTrackDidFinish")
    public static let trackDidReachEnd = Notification.Name("trackDidReachEnd")
}
