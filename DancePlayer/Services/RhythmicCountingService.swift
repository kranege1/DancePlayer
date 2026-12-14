//
//  RhythmicCountingService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Synchronizes real-time dance pedagogical counting ("Zählweise der Tänzer"),
//  audio metronome/voice count synthesis, and Apple CoreHaptics.
//

import SwiftUI
import AVFoundation
import AudioToolbox
#if canImport(UIKit)
import UIKit
#endif

@Observable
public final class RhythmicCountingService: @unchecked Sendable {
    public static let shared = RhythmicCountingService()
    
    public var activeToken: String = ""
    public var activeTokenIndex: Int = 0
    public var tokens: [String] = ["1", "2", "3", "4"]
    public var beatLengths: [Double] = [1.0, 1.0, 1.0, 1.0]
    public var focusIndices: Set<Int> = []
    public var isBeat1: Bool = false
    public var beatProgress: Double = 0.0 // 0.0 to 1.0 within active beat
    
    // Audio synthesis components
    private var clickPlayer: AVAudioPlayer?
    private var lastTriggeredTokenUniqueKey: String = ""
    
    /// Resets the counter state (called immediately when a new song is loaded or stopped)
    public func reset(for track: Track? = nil) {
        lastTriggeredTokenUniqueKey = ""
        activeToken = ""
        activeTokenIndex = 0
        beatProgress = 0.0
        isBeat1 = false
        if let track = track {
            let style = track.countingStyle
            self.tokens = style.tokens(for: track.danceType)
            self.beatLengths = style.beatLengths(for: track.danceType)
            self.focusIndices = style.focusIndices(for: track.danceType)
        } else {
            self.tokens = ["1", "2", "3", "4"]
            self.beatLengths = [1.0, 1.0, 1.0, 1.0]
            self.focusIndices = [0]
        }
    }
    
    /// Updates the counting state for the current playback time
    public func update(
        currentTime: TimeInterval,
        track: Track?,
        settings: PlayerSettings
    ) {
        guard let track = track, track.bpm > 20, track.danceType.isDancerCountSupported else {
            activeToken = ""
            isBeat1 = false
            AudioEngineService.shared.musicVolumeMultiplier = 1.0
            return
        }
        
        let barInterval = track.barIntervalSec
        let beatsPerBar = track.danceType.beatsPerBar
        
        // Offset for Bluetooth wireless latency
        let effectiveTime = currentTime + (settings.audioCountOffsetMs / 1000.0)
        // Phase anchor: nearest preceding user-tapped Beat 1 (grid passes exactly through every tap)
        let t0 = track.beat1Anchor(near: effectiveTime)
        
        let grid = BarGridSolver.shared.computeGridInfo(
            at: effectiveTime,
            t0: t0,
            barInterval: barInterval,
            beatsPerBar: beatsPerBar
        )
        
        self.beatProgress = grid.beatFraction
        let style = track.countingStyle
        let tokens = style.tokens(for: track.danceType)
        self.tokens = tokens
        self.beatLengths = style.beatLengths(for: track.danceType)
        self.focusIndices = style.focusIndices(for: track.danceType)
        
        // Map grid beat to dance-specific pedagogical token according to style
        let tokenIndex = mapToPedagogicalIndex(
            danceType: track.danceType,
            style: style,
            barIndex: grid.activeBarIndex,
            beatIndex: grid.activeBeatIndex,
            beatFraction: grid.beatFraction,
            tokenCount: tokens.count
        )
        
        self.activeTokenIndex = tokenIndex
        if tokenIndex >= 0 && tokenIndex < tokens.count {
            self.activeToken = tokens[tokenIndex]
        } else {
            self.activeToken = ""
        }
        
        let currentBeat1 = (grid.activeBeatIndex == 0)
        self.isBeat1 = currentBeat1
        
        // Trigger audio/haptic feedback only when the pedagogical token actually changes.
        // Keying by absolute beat count + tokenIndex guarantees 6-beat phrases (Jive/Quickstep)
        // never skip or repeat at 4/4 bar boundaries.
        let beatDuration = barInterval / Double(max(1, beatsPerBar))
        let absBeatIndex = Int(floor((effectiveTime - t0) / max(0.05, beatDuration)))
        let uniqueTokenKey = "\(absBeatIndex)_\(tokenIndex)"
        if uniqueTokenKey != lastTriggeredTokenUniqueKey {
            lastTriggeredTokenUniqueKey = uniqueTokenKey
            let isDownbeatToken = currentBeat1 && (tokenIndex == 0 || activeToken == "1" || activeToken == "S")
            
            // Constant-sum balance: moving right fades the music down and the
            // count up by the same amount. Neither side is boosted, so both
            // reach the same maximum level at their end of the slider.
            let balance = settings.countVoiceBalance
            let musicFactor = PlayerSettings.musicMixGain(for: balance)
            let voiceFactor = PlayerSettings.voiceMixGain(for: balance)
            
            // Sync music volume multiplier on AudioEngineService
            AudioEngineService.shared.musicVolumeMultiplier = musicFactor
            
            let effectiveVoiceVolume = min(1.0, settings.audioCountVolume * (0.65 + 0.65 * Double(voiceFactor)))
            let beatLen = (tokenIndex >= 0 && tokenIndex < self.beatLengths.count) ? self.beatLengths[tokenIndex] : 1.0
            let clickLevel: AudioEngineService.ClickLevel
            if isDownbeatToken {
                clickLevel = .downbeat
            } else if focusIndices.contains(tokenIndex) {
                clickLevel = .focus
            } else if beatLen < 0.99 {
                clickLevel = .subdivision
            } else {
                clickLevel = .beat
            }
            
            triggerSensoryFeedback(
                clickLevel: clickLevel,
                isDownbeat: isDownbeatToken,
                mode: settings.audioCountMode,
                volume: effectiveVoiceVolume,
                hapticsEnabled: settings.hapticFeedbackEnabled
            )
        }
    }
    
    private func mapToPedagogicalIndex(
        danceType: DanceType,
        style: CountingStyle,
        barIndex: Int,
        beatIndex: Int,
        beatFraction: Double,
        tokenCount: Int
    ) -> Int {
        guard tokenCount > 0 else { return 0 }
        
        switch style {
        case .standardNumbers:
            switch danceType {
            case .jive:
                // Jive 6-beat basic across 1.5 bars (or 3 bars for 2 phrases = 12 beats)
                // Total beat index relative to phrase start
                let totalBeat = ((barIndex * 4) + beatIndex)
                let phaseBeat = (totalBeat % 6 + 6) % 6
                // Tokens: ["1", "2", "3", "a", "4", "5", "a", "6"]
                // Index 0: '1' (beat 0)
                // Index 1: '2' (beat 1)
                // Index 2, 3, 4: '3', 'a', '4' (beats 2 & 3: triple step)
                // Index 5, 6, 7: '5', 'a', '6' (beats 4 & 5: triple step)
                switch phaseBeat {
                case 0:
                    return 0 // '1'
                case 1:
                    return 1 // '2'
                case 2:
                    // Beat 2: first part of triple step '3' (0.0 .. 0.75), then 'a' (0.75 .. 1.0)
                    return (beatFraction < 0.75) ? 2 : 3 // '3' and 'a'
                case 3:
                    // Beat 3: resolution of first triple step '4'
                    return 4 // '4'
                case 4:
                    // Beat 4: second triple step '5' (0.0 .. 0.75), then 'a' (0.75 .. 1.0)
                    return (beatFraction < 0.75) ? 5 : 6 // '5' and 'a'
                case 5:
                    // Beat 5: resolution of second triple step '6'
                    return 7 // '6'
                default:
                    return 0
                }
            case .chacha:
                // 2, 3, 4, &, 1 (4 beats, 5 tokens)
                switch beatIndex {
                case 0: return 4 // '1'
                case 1: return 0 // '2'
                case 2: return 1 // '3'
                case 3: return (beatFraction < 0.5) ? 2 : 3 // '4' and '&'
                default: return 0
                }
            case .rumba:
                // 2, 3, 4, 1
                switch beatIndex {
                case 0: return 3
                case 1: return 0
                case 2: return 1
                case 3: return 2
                default: return 0
                }
            case .pasoDoble:
                // 2/4 time: two bars make the 1-2-3-4 phrase used by dancers.
                let measurePhase = (barIndex % 2 + 2) % 2
                let phraseBeat = (measurePhase * 2) + beatIndex
                return min(tokenCount - 1, max(0, phraseBeat))
            case .samba:
                // Tokens: ["1", "a", "2", "3", "a", "4"] across 2 bars (2 beats/bar = 4 beats total)
                let measurePhase = (barIndex % 2 + 2) % 2
                if measurePhase == 0 {
                    // Bar 1: Beats 1 & 2 -> "1", "a", "2"
                    switch beatIndex {
                    case 0: return (beatFraction < 0.75) ? 0 : 1 // '1' (index 0) and 'a' (index 1)
                    case 1: return 2                            // '2' (index 2)
                    default: return 0
                    }
                } else {
                    // Bar 2: Beats 3 & 4 -> "3", "a", "4"
                    switch beatIndex {
                    case 0: return (beatFraction < 0.75) ? 3 : 4 // '3' (index 3) and 'a' (index 4)
                    case 1: return 5                            // '4' (index 5)
                    default: return 3
                    }
                }
            default:
                return min(tokenCount - 1, max(0, beatIndex))
            }
            
        case .slowQuick:
            switch danceType {
            case .foxtrot:
                // S, Q, Q (Slow = 2 beats, Q = 1 beat, Q = 1 beat: beats 0-1 -> S, 2 -> Q, 3 -> Q)
                switch beatIndex {
                case 0, 1: return 0 // 'S'
                case 2: return 1    // 'Q'
                case 3: return 2    // 'Q'
                default: return 0
                }
            case .quickstep:
                // S, S, Q, Q (Slow = 2 beats, Slow = 2 beats, Quick = 1 beat, Quick = 1 beat = 6 beats total)
                // In 4/4 musical time (4 beats/bar), 6 beats span 1.5 bars (or 3 bars per 12 beats / 2 figures)
                let totalBeat = ((barIndex * 4) + beatIndex)
                let phraseBeat = (totalBeat % 6 + 6) % 6
                switch phraseBeat {
                case 0, 1: return 0 // First 'S' (beats 0 and 1)
                case 2, 3: return 1 // Second 'S' (beats 2 and 3)
                case 4:    return 2 // 'Q' (beat 4)
                case 5:    return 3 // 'Q' (beat 5)
                default:   return 0
                }
            case .tango:
                // S, S, Q, Q, S (Slow=2 beats, Quick=1 beat)
                // Bar index % 2 helps map 2-bar phrase
                let totalBeat = ((barIndex % 2) * 4) + beatIndex
                switch totalBeat {
                case 0, 1: return 0 // S
                case 2, 3: return 1 // S
                case 4: return 2    // Q
                case 5: return 3    // Q
                case 6, 7: return 4 // S
                default: return 0
                }
            case .rumba:
                // Q, Q, S (step 2=Q, 3=Q, 4-1=S)
                switch beatIndex {
                case 1: return 0 // Q (beat 2)
                case 2: return 1 // Q (beat 3)
                case 3, 0: return 2 // S (beat 4 & 1)
                default: return 2
                }
            case .chacha:
                // S, S, Q, Q, S
                switch beatIndex {
                case 1: return 0 // S
                case 2: return 1 // S
                case 3: return (beatFraction < 0.5) ? 2 : 3 // Q, Q
                case 0: return 4 // S
                default: return 0
                }
            case .samba:
                // S, Q, S (Samba bounce timing)
                switch beatIndex {
                case 0: return (beatFraction < 0.75) ? 0 : 1
                case 1: return 2
                default: return 0
                }
            case .jive:
                // Q, Q, Q, Q, Q, Q
                let totalBeat = ((barIndex * 4) + beatIndex)
                let phaseBeat = (totalBeat % 6 + 6) % 6
                return min(tokenCount - 1, max(0, phaseBeat))
            case .waltz, .vienneseWaltz:
                // 3 beats per bar: S, S, S
                return min(tokenCount - 1, max(0, beatIndex))
            default:
                return min(tokenCount - 1, max(0, beatIndex))
            }
            
        case .syllables:
            switch danceType {
            case .jive:
                // Jive: 1, 2, triple, step, triple, step
                let totalBeat = ((barIndex * 4) + beatIndex)
                let phaseBeat = (totalBeat % 6 + 6) % 6
                switch phaseBeat {
                case 0: return 0 // '1'
                case 1: return 1 // '2'
                case 2: return 2 // 'triple'
                case 3: return 3 // 'step'
                case 4: return 4 // 'triple'
                case 5: return 5 // 'step'
                default: return 0
                }
            case .chacha:
                // Tokens: ["Cha", "Cha", "1", "2", "3"]
                // Beat 3 (beatIndex 3): Chassé initiation -> "Cha" (index 0) and "Cha" (index 1)
                // Beat 0 (beatIndex 0): Chassé resolution & Hauptakzent -> "1" (index 2)
                // Beat 1 (beatIndex 1): Rock step back/forward -> "2" (index 3)
                // Beat 2 (beatIndex 2): Recover weight -> "3" (index 4)
                switch beatIndex {
                case 3:
                    return (beatFraction < 0.5) ? 0 : 1 // 'Cha' (0) and 'Cha' (1)
                case 0:
                    return 2 // '1' (Hauptakzent)
                case 1:
                    return 3 // '2'
                case 2:
                    return 4 // '3'
                default:
                    return 2
                }
            default:
                return min(tokenCount - 1, max(0, beatIndex))
            }
        }
    }
    
    private func triggerSensoryFeedback(
        clickLevel: AudioEngineService.ClickLevel,
        isDownbeat: Bool,
        mode: AudioCountMode,
        volume: Double,
        hapticsEnabled: Bool
    ) {
        // Haptic feedback on supported iOS devices (guarded by user setting, default OFF)
        #if canImport(UIKit)
        if hapticsEnabled {
            Task { @MainActor in
                if isDownbeat {
                    let generator = UIImpactFeedbackGenerator(style: .heavy)
                    generator.impactOccurred()
                } else {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }
            }
        }
        #endif
        
        guard mode == .metronome, volume > 0 else { return }
        AudioEngineService.shared.playClick(level: clickLevel, volume: Float(volume))
    }
}
