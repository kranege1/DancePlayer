//
//  PlayerSettings.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Persistent settings and session configuration.
//

import Foundation

public enum PlaySequence: String, Codable, CaseIterable, Identifiable, Sendable {
    case defaultOrder = "default"
    case rating = "rating"
    case shuffle = "shuffle"
    
    public var id: String { rawValue }
    
    public var displayName: String {
        switch self {
        case .defaultOrder: return "Default (Playlist)"
        case .rating: return "Best to Worst (Rating)"
        case .shuffle: return "Shuffle"
        }
    }
    
    public var iconName: String {
        switch self {
        case .defaultOrder: return "list.number"
        case .rating: return "star.fill"
        case .shuffle: return "shuffle"
        }
    }
}

public enum AudioCountMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case muted = "muted"
    case metronome = "metronome"
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try? container.decode(String.self)
        if raw == "voice" {
            // Migrate removed voice mode to the accented click metronome.
            self = .metronome
        } else {
            self = AudioCountMode(rawValue: raw ?? "") ?? .muted
        }
    }
    
    public var id: String { rawValue }
    
    public var displayName: String {
        switch self {
        case .muted: return "Muted"
        case .metronome: return "Click"
        }
    }
    
    public var iconName: String {
        switch self {
        case .muted: return "speaker.slash.fill"
        case .metronome: return "metronome"
        }
    }
}

public struct PlayerSettings: Codable, Sendable {
    public var speedPct: Double // -30.0 to +30.0
    public var pitchSemiTones: Double // -6.0 to +6.0
    public var wdsfTimedMode: Bool
    public var targetPlaytimeSec: Double
    public var fadeDurationSec: Double
    public var playSequence: PlaySequence
    public var repeatPlaylist: Bool
    
    public var audioCountMode: AudioCountMode
    public var audioCountVolume: Double
    /// Volume balance mixer between Song Music (0.0) and Voice Count (1.0). Default is 0.5 (balanced 50/50).
    public var countVoiceBalance: Double
    public var audioCountOffsetMs: Double
    public var tapLatencyMs: Double
    public var hapticFeedbackEnabled: Bool
    
    /// Linear balance gain for the song, 1.0 (left) → 0.0 (right).
    /// Music and count share the same 0…1 ceiling, so neither side is boosted.
    public static func musicMixGain(for balance: Double) -> Float {
        Float(max(0, min(1, 1.0 - balance)))
    }
    
    /// Linear balance gain for the voice / beep count, 0.0 (left) → 1.0 (right).
    public static func voiceMixGain(for balance: Double) -> Float {
        Float(max(0, min(1, balance)))
    }
    
    public var breakDurationSec: Double
    public var breakMode: BreakMode
    public var announcementEnabled: Bool
    /// When on, tracks hand over with a short fade instead of an inter-track
    /// break; countdown, applause and announcements are not applicable.
    public var crossfadeEnabled: Bool
    public var announcementLanguage: String
    public var studioHighContrastMode: Bool
    
    public init(
        speedPct: Double = 0.0,
        pitchSemiTones: Double = 0.0,
        wdsfTimedMode: Bool = true,
        targetPlaytimeSec: Double = 90.0,
        fadeDurationSec: Double = 5.0,
        playSequence: PlaySequence = .defaultOrder,
        repeatPlaylist: Bool = false,
        audioCountMode: AudioCountMode = .muted,
        audioCountVolume: Double = 0.8,
        countVoiceBalance: Double = 0.5,
        audioCountOffsetMs: Double = 0.0,
        tapLatencyMs: Double = 50.0,
        hapticFeedbackEnabled: Bool = false,
        breakDurationSec: Double = 15.0,
        breakMode: BreakMode = .countdown,
        announcementEnabled: Bool = false,
        crossfadeEnabled: Bool = false,
        announcementLanguage: String = "en-US",
        studioHighContrastMode: Bool = false
    ) {
        self.speedPct = speedPct
        self.pitchSemiTones = pitchSemiTones
        self.wdsfTimedMode = wdsfTimedMode
        self.targetPlaytimeSec = targetPlaytimeSec
        self.fadeDurationSec = fadeDurationSec
        self.playSequence = playSequence
        self.repeatPlaylist = repeatPlaylist
        self.audioCountMode = audioCountMode
        self.audioCountVolume = audioCountVolume
        self.countVoiceBalance = countVoiceBalance
        self.audioCountOffsetMs = audioCountOffsetMs
        self.tapLatencyMs = tapLatencyMs
        self.hapticFeedbackEnabled = hapticFeedbackEnabled
        self.breakDurationSec = breakDurationSec
        self.breakMode = breakMode
        self.announcementEnabled = announcementEnabled
        self.crossfadeEnabled = crossfadeEnabled
        self.announcementLanguage = announcementLanguage
        self.studioHighContrastMode = studioHighContrastMode
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        speedPct = try container.decodeIfPresent(Double.self, forKey: .speedPct) ?? 0.0
        pitchSemiTones = try container.decodeIfPresent(Double.self, forKey: .pitchSemiTones) ?? 0.0
        wdsfTimedMode = try container.decodeIfPresent(Bool.self, forKey: .wdsfTimedMode) ?? true
        targetPlaytimeSec = try container.decodeIfPresent(Double.self, forKey: .targetPlaytimeSec) ?? 90.0
        fadeDurationSec = try container.decodeIfPresent(Double.self, forKey: .fadeDurationSec) ?? 5.0
        playSequence = try container.decodeIfPresent(PlaySequence.self, forKey: .playSequence) ?? .defaultOrder
        repeatPlaylist = try container.decodeIfPresent(Bool.self, forKey: .repeatPlaylist) ?? false
        audioCountMode = try container.decodeIfPresent(AudioCountMode.self, forKey: .audioCountMode) ?? .muted
        audioCountVolume = try container.decodeIfPresent(Double.self, forKey: .audioCountVolume) ?? 0.8
        countVoiceBalance = try container.decodeIfPresent(Double.self, forKey: .countVoiceBalance) ?? 0.5
        audioCountOffsetMs = try container.decodeIfPresent(Double.self, forKey: .audioCountOffsetMs) ?? 0.0
        tapLatencyMs = try container.decodeIfPresent(Double.self, forKey: .tapLatencyMs) ?? 50.0
        hapticFeedbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticFeedbackEnabled) ?? false
        breakDurationSec = try container.decodeIfPresent(Double.self, forKey: .breakDurationSec) ?? 15.0
        breakMode = try container.decodeIfPresent(BreakMode.self, forKey: .breakMode) ?? .countdown
        announcementEnabled = try container.decodeIfPresent(Bool.self, forKey: .announcementEnabled) ?? false
        crossfadeEnabled = try container.decodeIfPresent(Bool.self, forKey: .crossfadeEnabled) ?? false
        announcementLanguage = try container.decodeIfPresent(String.self, forKey: .announcementLanguage) ?? "en-US"
        studioHighContrastMode = try container.decodeIfPresent(Bool.self, forKey: .studioHighContrastMode) ?? false
    }
}
