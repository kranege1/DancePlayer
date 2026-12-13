//
//  ApplausePlayerService.swift
//  DancePlayer
//
//  Dedicated audio service for managing crowd applause sound during competition breaks:
//  - Closes previous song with a 5s fade-in / 5s fade-out burst
//  - Re-triggers 8s before the next song begins, fading out cleanly as music starts
//  - Respects Paso Doble silence regulation timing (4s silence before music)
//

import Foundation
import AVFoundation

@MainActor
public final class ApplausePlayerService: NSObject, @unchecked Sendable, AVAudioPlayerDelegate {
    public static let shared = ApplausePlayerService()
    
    private var player: AVAudioPlayer?
    private var fadeTimer: Timer?
    private var burstTimer: Timer?
    /// Hard ceiling so a looping applause can never outlive its break, even if the
    /// caller forgets to fade it out (e.g. while a break is paused).
    private var safetyTimer: Timer?
    private let maximumPlaybackSec: TimeInterval = 45
    /// Set while the user has paused playback: timers keep running but stop stepping,
    /// so an in-flight fade resumes exactly where it froze.
    private var isPlaybackPaused = false
    private var pausedWhilePlaying = false
    private let targetVolume: Float = 0.85
    
    public override init() {
        super.init()
    }
    
    /// Starts fading in the applause sound over duration (default 5 seconds)
    public func startFadeIn(duration: TimeInterval = 5.0, autoFadeOutAfter: TimeInterval? = nil) {
        fadeTimer?.invalidate()
        fadeTimer = nil
        burstTimer?.invalidate()
        burstTimer = nil
        safetyTimer?.invalidate()
        safetyTimer = nil
        // A fresh applause implies playback is running again.
        isPlaybackPaused = false
        pausedWhilePlaying = false
        
        guard let url = findApplauseURL() else {
            debugLog("Applause sound file not found in bundle")
            return
        }
        
        if player == nil {
            // Prepare the player away from the main thread: prepareToPlay()
            // activates the audio session, which iOS flags as a hang risk.
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let prepared = await AudioPlayerFactory.preparedPlayer(contentsOf: url) else { return }
                prepared.delegate = self
                prepared.numberOfLoops = -1
                prepared.volume = 0.0
                if self.player == nil {
                    self.player = prepared
                }
                self.startFadeIn(duration: duration, autoFadeOutAfter: autoFadeOutAfter)
            }
            return
        }
        
        if player?.isPlaying != true {
                player?.volume = 0.0
                player?.play()
            }
            
            safetyTimer = Timer.scheduledTimer(withTimeInterval: maximumPlaybackSec, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.startFadeOut(duration: 2.0)
                }
            }
            
            let steps = 25
            let interval = duration / Double(steps)
            let volStep = targetVolume / Float(steps)
            var currentStep = 0
            
            fadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] t in
                // Timers are scheduled on the main run loop; assert the actor
                // instead of hopping for every fade step.
                MainActor.assumeIsolated {
                    guard let self, let p = self.player else {
                        t.invalidate()
                        return
                    }
                    guard !self.isPlaybackPaused else { return }
                    currentStep += 1
                    p.volume = min(self.targetVolume, Float(currentStep) * volStep)
                    if currentStep >= steps {
                        p.volume = self.targetVolume
                        t.invalidate()
                        self.fadeTimer = nil
                        
                        // If an autoFadeOutAfter delay was requested (e.g. at song close)
                        if let holdDelay = autoFadeOutAfter {
                            self.burstTimer = Timer.scheduledTimer(withTimeInterval: holdDelay, repeats: false) { [weak self] _ in
                                MainActor.assumeIsolated {
                                    self?.startFadeOut(duration: 4.0)
                                }
                            }
                        }
                    }
                }
            }
    }
    
    /// Plays an applause closing burst for the finishing song:
    /// Fades in over fadeInSec (concurrent with music fade), holds briefly, then fades out to silence.
    public func playSongClosingApplause(fadeInDuration: TimeInterval = 5.0, holdDuration: TimeInterval = 2.0, fadeOutDuration: TimeInterval = 4.0) {
        startFadeIn(duration: fadeInDuration, autoFadeOutAfter: holdDuration)
    }
    
    /// Starts fading out applause over duration (default 5 seconds) then stops
    public func startFadeOut(duration: TimeInterval = 5.0, onComplete: (() -> Void)? = nil) {
        fadeTimer?.invalidate()
        fadeTimer = nil
        burstTimer?.invalidate()
        burstTimer = nil
        safetyTimer?.invalidate()
        safetyTimer = nil
        
        guard let p = player, p.isPlaying else {
            onComplete?()
            return
        }
        
        let startVol = p.volume
        let steps = 25
        let interval = duration / Double(steps)
        var currentStep = 0
        
        fadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self, let p = self.player else {
                    t.invalidate()
                    onComplete?()
                    return
                }
                currentStep += 1
                let progress = 1.0 - (Float(currentStep) / Float(steps))
                p.volume = max(0.0, startVol * progress)
                
                if currentStep >= steps {
                    p.volume = 0.0
                    p.stop()
                    self.player = nil
                    t.invalidate()
                    self.fadeTimer = nil
                    onComplete?()
                }
            }
        }
    }
    
    /// Builds the applause player ahead of time so the first burst does not allocate
    /// at the exact moment a fade-out starts (that hitch was audible as a stumble).
    public func prewarm() {
        guard player == nil, let url = findApplauseURL() else { return }
        
        // `prepareToPlay()` activates the shared audio session; on the main
        // thread iOS reports that as a hang risk. Prepare on a background task
        // and publish the ready player back on the main actor.
        Task.detached(priority: .utility) {
            let prepared = try? AVAudioPlayer(contentsOf: url)
            prepared?.numberOfLoops = -1
            prepared?.volume = 0
            prepared?.prepareToPlay()
            
            await MainActor.run {
                guard self.player == nil, let prepared else { return }
                prepared.delegate = self
                self.player = prepared
            }
        }
    }
    
    /// Freezes applause playback and its fades without losing their position.
    public func pausePlayback() {
        isPlaybackPaused = true
        if player?.isPlaying == true {
            pausedWhilePlaying = true
            player?.pause()
        }
    }
    
    /// Resumes applause playback and whatever fade was in flight.
    public func resumePlayback() {
        isPlaybackPaused = false
        guard pausedWhilePlaying else { return }
        pausedWhilePlaying = false
        player?.play()
    }
    
    /// Immediately stops the applause player and any active timers
    public func stopImmediate() {
        isPlaybackPaused = false
        pausedWhilePlaying = false
        fadeTimer?.invalidate()
        fadeTimer = nil
        burstTimer?.invalidate()
        burstTimer = nil
        safetyTimer?.invalidate()
        safetyTimer = nil
        player?.stop()
        player = nil
    }
    
    private func findApplauseURL() -> URL? {
        if let url = Bundle.main.url(forResource: "crowd_applause", withExtension: "mp3") {
            return url
        }
        if let url = Bundle.main.url(forResource: "crowd_applause", withExtension: "mp3", subdirectory: "Resources/Audio/Announcements") {
            return url
        }
        return nil
    }
}
