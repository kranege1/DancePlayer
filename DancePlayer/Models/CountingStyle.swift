//
//  CountingStyle.swift
//  DancePlayer
//
//  Pedagogical counting styles for ballroom & Latin dancing ("Zählweise der Tänzer").
//  Supports Numbers, Slow/Quick, Syncopations, and Dance-specific syllables.
//

import Foundation

public enum CountingStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case standardNumbers = "Numbers"          // e.g. "1, 2, 3, 4" or "2, 3, 4, 1"
    case slowQuick = "Slow / Quick"           // e.g. "S, S, Q, Q, S" or "S, Q, Q"
    case syllables = "Rhythm / Syllables"      // e.g. "1, a, 2" or "2, 3, cha-cha-cha"
    
    public var id: String { rawValue }
    
    public var displayName: String {
        switch self {
        case .standardNumbers:
            return "Numbers"
        case .slowQuick:
            return "S / Q"
        case .syllables:
            return "Rhythm"
        }
    }
    
    public var iconName: String {
        switch self {
        case .standardNumbers:
            return "textformat.123"
        case .slowQuick:
            return "speedometer"
        case .syllables:
            return "music.quarternote.3"
        }
    }
    
    /// Returns the counting tokens for a given dance and counting style
    public func tokens(for dance: DanceType) -> [String] {
        switch self {
        case .standardNumbers:
            switch dance {
            case .chacha:
                // WDSF standard practice count: 2, 3, 4, &, 1 (Resolution on 1)
                return ["2", "3", "4", "&", "1"]
            case .rumba:
                // WDSF count: 2, 3, 4 - 1 (Step on 2, 3, hold/extend 4 through 1)
                return ["2", "3", "4", "1"]
            case .samba:
                // WDSF standard 2-measure bounce action count: 1, a, 2, 3, a, 4
                return ["1", "a", "2", "3", "a", "4"]
            case .waltz, .vienneseWaltz:
                // WDSF 3/4 time: 1, 2, 3
                return ["1", "2", "3"]
            case .tango:
                // WDSF 2/4 - 4/4 march timing
                return ["1", "2", "3", "4"]
            case .pasoDoble:
                // Spanish march cadence, counted 1-2-3-4 across two 2/4 bars
                return ["1", "2", "3", "4"]
            case .jive:
                // WDSF 6-beat basic: 1, 2, 3-a-4, 5-a-6
                return ["1", "2", "3", "a", "4", "5", "a", "6"]
            case .foxtrot, .quickstep:
                return ["1", "2", "3", "4"]
            default:
                return (1...dance.beatsPerBar).map { String($0) }
            }
            
        case .slowQuick:
            switch dance {
            case .tango:
                // WDSF Tango walk & link timing: Slow (2 beats), Slow (2 beats), Quick, Quick, Slow
                return ["S", "S", "Q", "Q", "S"]
            case .foxtrot:
                // WDSF Feather step / Three step timing: Slow (2 beats), Quick (1), Quick (1)
                return ["S", "Q", "Q"]
            case .quickstep:
                // WDSF Quarter turn / Chassé timing: Slow, Slow, Quick, Quick
                return ["S", "S", "Q", "Q"]
            case .rumba:
                // WDSF Rumba basic timing in SQQ: Quick (beat 2), Quick (beat 3), Slow (beats 4 & 1)
                return ["Q", "Q", "S"]
            case .chacha:
                // Chassé in SQQ: Slow (2), Slow (3), Quick (4), Quick (&), Slow (1)
                return ["S", "S", "Q", "Q", "S"]
            case .samba:
                // Samba bounce timing: Slow (3/4), Quick (1/4), Slow (1)
                return ["S", "Q", "S"]
            case .jive:
                // Jive chassés: Quick (1), Quick (2), Quick (3), Quick (&), Quick (4)...
                return ["Q", "Q", "Q", "Q", "Q", "Q"]
            case .waltz, .vienneseWaltz:
                // 3/4 standard waltz figure timing in SQ: 1 slow (2 beats) + 1 quick (1 beat) or continuous slows
                return ["S", "S", "S"]
            case .pasoDoble:
                return ["S", "S"]
            default:
                return ["S", "Q", "Q"]
            }
            
        case .syllables:
            switch dance {
            case .chacha:
                // Advanced WDSF Rhythm: "Cha-Cha-1, 2, 3" (Cha on 4, Cha on &, 1 on 1, 2 on 2, 3 on 3)
                return ["Cha", "Cha", "1", "2", "3"]
            case .samba:
                return ["1", "a", "2"]
            case .rumba:
                // WDSF Cuban Motion rhythm: 2, 3, 4, Hold (or 2, 3, 4-1)
                return ["2", "3", "4", "Hold"]
            case .jive:
                return ["1", "2", "triple", "step", "triple", "step"]
            default:
                return (1...dance.beatsPerBar).map { String($0) }
            }
        }
    }
    
    /// Returns the indices of the primary focus/accent beats according to WDSF technique
    /// e.g. for ChaCha, the primary musical & dancing accent (Hauptakzent) is Beat 1.
    public func focusIndices(for dance: DanceType) -> Set<Int> {
        let allTokens = tokens(for: dance)
        var result = Set<Int>()
        
        switch self {
        case .standardNumbers:
            switch dance {
            case .chacha:
                // "2", "3", "4", "&", "1" -> Index 4 ("1") is the primary focus beat
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            case .rumba:
                // "2", "3", "4", "1" -> Musical resolution is "1", step initiation is "2"
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
                if let idx = allTokens.firstIndex(of: "2") { result.insert(idx) }
            case .samba:
                // Downbeats "1" and "3" (measure downbeats across 2-bar cycle) are accented
                if let idx1 = allTokens.firstIndex(of: "1") { result.insert(idx1) }
                if let idx3 = allTokens.firstIndex(of: "3") { result.insert(idx3) }
            case .waltz, .vienneseWaltz:
                // "1", "2", "3" -> "1" is primary downbeat
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            case .jive:
                // "1", "2", "3", "a", "4", "5", "a", "6" -> Rock step "1" and chassé resolutions "4", "6"
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            default:
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            }
            
        case .slowQuick:
            switch dance {
            case .chacha:
                // "S", "S", "Q", "Q", "S" -> The last "S" lands on Beat 1 (index 4)
                if allTokens.count > 4 { result.insert(4) }
            case .rumba:
                // "Q", "Q", "S" -> The "S" lands on 4-1 (index 2)
                if allTokens.count > 2 { result.insert(2) }
            case .tango:
                // "S", "S", "Q", "Q", "S" -> Primary downbeat is index 0
                result.insert(0)
            default:
                result.insert(0)
            }
            
        case .syllables:
            switch dance {
            case .chacha:
                // ["Cha", "Cha", "1", "2", "3"] -> "1" (index 2) is the WDSF Hauptakzent!
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            case .samba:
                if let idx = allTokens.firstIndex(of: "1") { result.insert(idx) }
            case .rumba:
                if let idx = allTokens.firstIndex(of: "2") { result.insert(idx) }
            default:
                result.insert(0)
            }
        }
        
        return result
    }
    
    /// Returns the rhythmic duration of each token in fractional beats (e.g. 1.0 for full beat, 0.75 for 3/4, 0.5 for 1/2, 0.25 for 1/4)
    public func beatLengths(for dance: DanceType) -> [Double] {
        switch self {
        case .standardNumbers:
            switch dance {
            case .chacha:
                // Tokens: ["2", "3", "4", "&", "1"] -> 1, 1, 1/2, 1/2, 1
                return [1.0, 1.0, 0.5, 0.5, 1.0]
            case .rumba:
                // Tokens: ["2", "3", "4", "1"] -> 1, 1, 1 (step on 4), 1 (hold through 1) -> 4-1 is 2 beats, represented as 1 and 1
                return [1.0, 1.0, 1.0, 1.0]
            case .samba:
                // Tokens: ["1", "a", "2", "3", "a", "4"] -> 3/4, 1/4, 1, 3/4, 1/4, 1
                return [0.75, 0.25, 1.0, 0.75, 0.25, 1.0]
            case .jive:
                // Tokens: ["1", "2", "3", "a", "4", "5", "a", "6"] -> 1, 1, 3/4, 1/4, 1, 3/4, 1/4, 1
                return [1.0, 1.0, 0.75, 0.25, 1.0, 0.75, 0.25, 1.0]
            case .waltz, .vienneseWaltz:
                // Tokens: ["1", "2", "3"] -> 1, 1, 1
                return [1.0, 1.0, 1.0]
            default:
                return Array(repeating: 1.0, count: tokens(for: dance).count)
            }
        case .slowQuick:
            switch dance {
            case .tango:
                // S, S, Q, Q, S -> 2, 2, 1, 1, 2
                return [2.0, 2.0, 1.0, 1.0, 2.0]
            case .foxtrot:
                // S, Q, Q -> 2, 1, 1
                return [2.0, 1.0, 1.0]
            case .quickstep:
                // S, S, Q, Q -> 2, 2, 1, 1
                return [2.0, 2.0, 1.0, 1.0]
            case .rumba:
                // Q, Q, S -> 1, 1, 2
                return [1.0, 1.0, 2.0]
            case .samba:
                // S, Q, S -> 0.75, 0.25, 1.0
                return [0.75, 0.25, 1.0]
            default:
                return Array(repeating: 1.0, count: tokens(for: dance).count)
            }
        case .syllables:
            switch dance {
            case .chacha:
                // "Cha", "Cha", "1", "2", "3" -> 0.5, 0.5, 1, 1, 1
                return [0.5, 0.5, 1.0, 1.0, 1.0]
            case .samba:
                return [0.75, 0.25, 1.0]
            case .jive:
                return [1.0, 1.0, 0.75, 0.25, 0.75, 0.25]
            default:
                return Array(repeating: 1.0, count: tokens(for: dance).count)
            }
        }
    }
}
