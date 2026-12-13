//
//  VoiceCountingAudioPlayer.swift
//  DancePlayer
//
//  Ultra-low-latency in-memory audio player for dance counting voice MP3s ("1", "2", "3", "4", "&", "a", etc.).
//  Preloads audio data into memory for zero-lag beat synchronization.
//

import Foundation
import AVFoundation

public final class VoiceCountingAudioPlayer: @unchecked Sendable {
    public static let shared = VoiceCountingAudioPlayer()
    
    // In-memory preloaded audio data buffers keyed by token
    private var preloadedBuffers: [String: Data] = [:]
    /// Players prepared off-main at launch so beat-synced playback never calls
    /// `prepareToPlay()` (and thus AVAudioSession activation) on the main thread.
    private var preparedPlayers: [String: AVAudioPlayer] = [:]
    private var activePlayer: AVAudioPlayer?
    
    // Mapping from pedagogical token to bundled asset name
    private let tokenFileMapping: [String: String] = [
        "1": "count_1",
        "1_accent": "count_1_accent",
        "2": "count_2",
        "3": "count_3",
        "4": "count_4",
        "5": "count_5",
        "6": "count_6",
        "7": "count_7",
        "8": "count_8",
        "&": "count_and",
        "a": "count_a",
        "S": "count_slow",
        "slow_2beat": "count_slow_2beat",
        "Q": "count_quick",
        "cha": "count_cha",
        "rumba_4": "count_rumba_4",
        "rumba_1": "count_rumba_1",
        "metronome_hi": "metronome_hi",
        "metronome_lo": "metronome_lo",
        "drum_kick": "drum_kick"
    ]
    
    public init() {
        preloadAudioFiles()
        preparePlayersInBackground()
    }
    
    private func preparePlayersInBackground() {
        let buffers = preloadedBuffers
        Task.detached(priority: .utility) { [self] in
            var players: [String: AVAudioPlayer] = [:]
            for (token, data) in buffers {
                if let player = try? AVAudioPlayer(data: data) {
                    player.prepareToPlay()
                    players[token] = player
                }
            }
            let prepared = players
            await MainActor.run {
                self.preparedPlayers = prepared
            }
        }
    }
    
    private func preloadAudioFiles() {
        for (token, fileName) in tokenFileMapping {
            // Check WAV first (uncompressed, instant playback), then MP3 / M4A
            for ext in ["wav", "mp3", "m4a"] {
                var fileURL: URL? = Bundle.main.url(forResource: fileName, withExtension: ext)
                if fileURL == nil {
                    fileURL = Bundle.main.url(forResource: fileName, withExtension: ext, subdirectory: "Resources/Audio/Voice")
                }
                
                if let url = fileURL, let data = try? Data(contentsOf: url) {
                    preloadedBuffers[token] = data
                    break
                }
            }
        }
    }
    
    /// Plays the pre-recorded studio voice count for the specified token (e.g., "1", "2", "S", "Q", "&", "a")
    /// If isBeat1 is true and token is "1", uses the emphasized downbeat voice sample.
    public func playCount(token: String, danceType: DanceType = .other, isBeat1: Bool = false, volume: Float = 1.0) {
        let lookupKey: String
        let effectiveVolume: Float
        
        if danceType == .foxtrot && token == "S" && preloadedBuffers["slow_2beat"] != nil {
            lookupKey = "slow_2beat"
            effectiveVolume = volume
        } else if danceType == .rumba {
            if token == "4" && preloadedBuffers["rumba_4"] != nil {
                lookupKey = "rumba_4"
            } else if (token == "1" || isBeat1) && preloadedBuffers["rumba_1"] != nil {
                lookupKey = "rumba_1"
            } else if isBeat1 && token == "1" {
                lookupKey = preloadedBuffers["1_accent"] != nil ? "1_accent" : token
            } else {
                lookupKey = token
            }
            effectiveVolume = volume
        } else if isBeat1 && token == "1" {
            lookupKey = preloadedBuffers["1_accent"] != nil ? "1_accent" : token
            // Emphasized downbeat sample
            effectiveVolume = volume
        } else {
            lookupKey = token
            effectiveVolume = volume
        }
        
        guard let data = preloadedBuffers[lookupKey] ?? preloadedBuffers[token] else {
            // Lazy load fallback if not yet in preloadedBuffers
            let targetFile = tokenFileMapping[lookupKey] ?? tokenFileMapping[token]
            if let fileName = targetFile {
                for ext in ["wav", "mp3"] {
                    if let url = Bundle.main.url(forResource: fileName, withExtension: ext) ?? Bundle.main.url(forResource: fileName, withExtension: ext, subdirectory: "Resources/Audio/Voice"),
                       let freshData = try? Data(contentsOf: url) {
                        preloadedBuffers[lookupKey] = freshData
                        playData(freshData, volume: effectiveVolume)
                        return
                    }
                }
            }
            return
        }
        
        if let prepared = preparedPlayers[lookupKey] ?? preparedPlayers[token] {
            prepared.currentTime = 0
            prepared.volume = max(0.0, effectiveVolume)
            prepared.play()
            activePlayer = prepared
            return
        }
        
        playData(data, volume: effectiveVolume)
    }
    
    private func playData(_ data: Data, volume: Float) {
        do {
            let player = try AVAudioPlayer(data: data)
            // AVAudioPlayer supports volume > 1.0 (gain boost)
            player.volume = max(0.0, volume)
            player.prepareToPlay()
            player.play()
            self.activePlayer = player
        } catch {
            debugLog("VoiceCountingAudioPlayer playback error: \(error)")
        }
    }
    
    public func stop() {
        activePlayer?.stop()
        activePlayer = nil
    }
    
    /// Freezes countdown beeps while playback is paused.
    private static var pausedWhilePlaying = false
    
    public func pausePlayback() {
        if let p = activePlayer, p.isPlaying {
            Self.pausedWhilePlaying = true
            p.pause()
        }
    }
    
    public func resumePlayback() {
        guard Self.pausedWhilePlaying, let p = activePlayer else { return }
        Self.pausedWhilePlaying = false
        p.play()
    }
}
