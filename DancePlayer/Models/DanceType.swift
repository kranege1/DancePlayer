//
//  DanceType.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Compliant with WDSF/WDC regulation standards and Apple Human Interface Guidelines.
//

import SwiftUI

public enum DanceCategory: String, Codable, CaseIterable, Sendable {
    case standard = "Standard"
    case latin = "Latin"
    case social = "Social"
    
    /// Shared accent for this category: playlists, finals and category chips
    /// all use the same colour. Standard reads Royal Dark Blue, Latin dark red,
    /// Social forest green.
    public var accentColor: Color {
        switch self {
        case .standard:
            return Color(red: 0.08, green: 0.27, blue: 0.64) // Royal Dark Blue #1445A3
        case .latin:
            return Color(red: 0.78, green: 0.16, blue: 0.16) // Dark Red #C62828
        case .social:
            return Color(red: 0.12, green: 0.49, blue: 0.26) // Forest Green #1F7D42
        }
    }
    
    /// Kept for callers that specifically style competition finals.
    public var finalsAccentColor: Color { accentColor }
}

public nonisolated enum DanceType: String, Codable, CaseIterable, Identifiable, Sendable {
    // International Standard
    case waltz = "Slow Waltz"
    case tango = "Tango"
    case vienneseWaltz = "Viennese Waltz"
    case foxtrot = "Slow Foxtrot"
    case quickstep = "Quickstep"
    
    // International Latin
    case samba = "Samba"
    case chacha = "Cha Cha Cha"
    case rumba = "Rumba"
    case pasoDoble = "Paso Doble"
    case jive = "Jive"
    
    // Social / Other
    case discofox = "Discofox"
    case salsa = "Salsa"
    case bachata = "Bachata"
    case westCoastSwing = "West Coast Swing"
    case other = "Other"
    
    public var id: String { rawValue }
    
    public var abbreviation: String {
        switch self {
        case .waltz: return "SW"
        case .tango: return "TG"
        case .vienneseWaltz: return "VW"
        case .foxtrot: return "SF"
        case .quickstep: return "QS"
            
        case .samba: return "SA"
        case .chacha: return "CC"
        case .rumba: return "RB"
        case .pasoDoble: return "PD"
        case .jive: return "JV"
            
        case .discofox: return "DF"
        case .salsa: return "SL"
        case .bachata: return "BA"
        case .westCoastSwing: return "WCS"
        case .other: return "OTH"
        }
    }
    
    public var category: DanceCategory {
        switch self {
        case .waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep:
            return .standard
        case .samba, .chacha, .rumba, .pasoDoble, .jive:
            return .latin
        case .discofox, .salsa, .bachata, .westCoastSwing, .other:
            return .social
        }
    }
    
    /// Whether dancer counting ("Zählweise der Tänzer") is supported for this dance (Standard & Latin only).
    public var isDancerCountSupported: Bool {
        category == .standard || category == .latin
    }
    
    public var beatsPerBar: Int {
        switch self {
        case .waltz, .vienneseWaltz:
            return 3
        case .samba, .pasoDoble:
            return 2
        case .chacha, .rumba, .foxtrot, .quickstep, .tango, .jive:
            return 4
        case .discofox, .salsa, .bachata, .westCoastSwing, .other:
            return 4
        }
    }
    
    /// Number of musical beats covered by one full counting phrase (e.g. two 2/4
    /// bars = 4 beats for Paso Doble & Samba, 6 beats for Jive & Quickstep).
    public var countingPhraseBeats: Int {
        switch self {
        case .waltz, .vienneseWaltz: return 3
        case .jive, .quickstep: return 6
        default: return 4
        }
    }
    
    /// Standard WDSF Competition Measures Per Minute (MPM) range
    public var regulationMPMRange: ClosedRange<Int> {
        switch self {
        case .waltz: return 28...30
        case .tango: return 32...34
        case .vienneseWaltz: return 58...60
        case .foxtrot: return 28...30
        case .quickstep: return 50...52
            
        case .samba: return 50...52
        case .chacha: return 30...32
        case .rumba: return 26...28
        case .pasoDoble: return 60...62
        case .jive: return 42...44
            
        case .discofox: return 32...34
        case .salsa: return 45...55
        case .bachata: return 30...34
        case .westCoastSwing: return 26...32
        case .other: return 28...50
        }
    }
    
    /// Normalizes a raw measured MPM (which may have been tapped every 2, 3, or 4 bars or every single beat)
    /// into the musically correct dance tempo range matching regulation tempos
    public func normalizeMPMToRegulationRange(_ rawMPM: Double) -> Double {
        guard rawMPM > 2.0 else { return rawMPM }
        let targetMid = Double(regulationMPMRange.lowerBound + regulationMPMRange.upperBound) / 2.0
        
        // Multipliers/divisors to test (e.g. tapped every 2 bars, 3 bars, 4 bars, or tapped every beat)
        let candidates: [Double] = [
            rawMPM,
            rawMPM * 2.0,
            rawMPM * 3.0,
            rawMPM * 4.0,
            rawMPM * 8.0,
            rawMPM / 2.0,
            rawMPM / Double(max(1, beatsPerBar))
        ]
        
        // Pick candidate closest to regulation midpoint
        var bestCandidate = rawMPM
        var minDistance = Double.infinity
        
        for c in candidates {
            let dist = abs(c - targetMid)
            if dist < minDistance {
                minDistance = dist
                bestCandidate = c
            }
        }
        
        return bestCandidate
    }
    
    /// Target regulation Beats Per Minute (BPM) range
    public var regulationBPMRange: ClosedRange<Int> {
        let factor = beatsPerBar
        return (regulationMPMRange.lowerBound * factor)...(regulationMPMRange.upperBound * factor)
    }
    
    /// Semantic Apple HIG Accent Color matching dark and light mode appearances
    public var accentColor: Color {
        switch self {
        // WDSF Standard — one blue from the Standard palette per dance,
        // running from Medium Blue to Midnight Blue.
        case .waltz:
            return Color(red: 0.12, green: 0.45, blue: 0.85) // Medium Blue #1F73D9
        case .tango:
            return Color(red: 0.10, green: 0.36, blue: 0.75) // Ocean Blue #1A5CBF
        case .vienneseWaltz:
            return Color(red: 0.08, green: 0.27, blue: 0.64) // Royal Dark Blue #1445A3
        case .foxtrot:
            return Color(red: 0.06, green: 0.19, blue: 0.52) // Deep Navy #0F3085
        case .quickstep:
            return Color(red: 0.04, green: 0.12, blue: 0.38) // Midnight Blue #0A1F61
            
        // WDSF Latin
        case .samba:
            return Color(red: 0.90, green: 0.40, blue: 0.05) // Light Orange
        case .chacha:
            return Color(red: 0.78, green: 0.28, blue: 0.06) // Medium Orange
        case .rumba:
            return Color(red: 0.69, green: 0.18, blue: 0.07) // Red-Orange
        case .pasoDoble:
            return Color(red: 0.58, green: 0.08, blue: 0.08) // Dark Red
        case .jive:
            return Color(red: 0.45, green: 0.04, blue: 0.08) // Deep Dark Red
            
        // Social & Other — one green shade per dance, running from
        // Medium Green to Deep Pine (mirrors the blue Standard ramp).
        case .discofox:
            return Color(red: 0.16, green: 0.62, blue: 0.35) // Medium Green #2A9E59
        case .salsa:
            return Color(red: 0.13, green: 0.55, blue: 0.29) // Fresh Green #218C4A
        case .bachata:
            return Color(red: 0.10, green: 0.47, blue: 0.24) // Forest Green #1A783D
        case .westCoastSwing:
            return Color(red: 0.07, green: 0.38, blue: 0.20) // Deep Green #126133
        case .other:
            return Color(red: 0.05, green: 0.30, blue: 0.16) // Deep Pine #0D4D29
        }
    }
    
    /// Default pedagogical counting patterns (Zählweise der Tänzer)
    public var defaultCountingTokens: [String] {
        switch self {
        case .chacha:
            return ["2", "3", "4", "&", "1"]
        case .rumba:
            return ["2", "3", "4", "1"]
        case .samba:
            return ["1", "a", "2"]
        case .waltz, .vienneseWaltz:
            return ["1", "2", "3"]
        case .tango:
            return ["S", "S", "Q", "Q", "S"]
        case .pasoDoble:
            return ["1", "2", "3", "4"]
        case .foxtrot:
            return ["S", "Q", "Q"]
        case .quickstep:
            return ["S", "S", "Q", "Q"]
        case .jive:
            return ["1", "2", "3", "a", "4", "5", "a", "6"]
        default:
            return (1...beatsPerBar).map { String($0) }
        }
    }
    
    /// Default counting style for the dance
    public var defaultCountingStyle: CountingStyle {
        switch self {
        case .foxtrot, .quickstep, .tango:
            return .slowQuick
        default:
            return .standardNumbers
        }
    }
    
    public static var wdsf10: [DanceType] {
        [
            // Standard
            .waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep,
            // Latin
            .samba, .chacha, .rumba, .pasoDoble, .jive
        ]
    }
    
    /// Folder and filename aliases used for automated classification
    public static var folderAliases: [DanceType: [String]] {
        [
            // Standard
            .waltz: ["slow waltz", "langsamer walzer", "english waltz", "ewaltz", "e-waltz", "walzer", "waltz", "sw", "lw", "wz", "w"],
            .tango: ["tango", "tg", "ta", "t"],
            .vienneseWaltz: ["viennese waltz", "wiener walzer", "viennesewaltz", "v-waltz", "vwaltz", "vw", "ww", "v"],
            .foxtrot: ["slow foxtrot", "slowfoxtrot", "slow fox", "slowfox", "foxtrot", "fox", "sf", "ft", "f"],
            .quickstep: ["quickstep", "quick step", "qs", "q"],
            
            // Latin
            .samba: ["samba", "sb", "sa", "sam", "s"],
            .chacha: ["cha cha cha", "cha-cha-cha", "cha cha", "chacha", "cha-cha", "chachacha", "cc", "ch"],
            .rumba: ["rumba", "rhumba", "ru", "rum", "rb", "r"],
            .pasoDoble: ["paso doble", "pasodoble", "paso-doble", "paso", "pd", "p"],
            .jive: ["jive", "jv", "ji", "j"],
            
            // Social
            .discofox: ["discofox", "disco fox", "disco-fox", "df"],
            .salsa: ["salsa", "sl"],
            .bachata: ["bachata", "ba"],
            .westCoastSwing: ["west coast swing", "westcoastswing", "wcs"]
        ]
    }
    
    /// Prefix patterns sorted by specificity so longer multi-word names match before substrings
    private static let prefixPatterns: [(pattern: String, dance: DanceType)] = [
        // Standard
        (#"^slow[\s_\-]?waltz"#, .waltz),
        (#"^langsamer[\s_\-]?walzer"#, .waltz),
        (#"^english[\s_\-]?waltz"#, .waltz),
        (#"^e[\-_]?waltz"#, .waltz),
        (#"^walzer"#, .waltz),
        (#"^waltz"#, .waltz),
        (#"^sw[\s_\-]"#, .waltz),
        (#"^lw[\s_\-]"#, .waltz),
        (#"^wz[\s_\-]"#, .waltz),
        
        (#"^tango"#, .tango),
        (#"^tg[\s_\-]"#, .tango),
        (#"^ta[\s_\-]"#, .tango),
        
        (#"^viennese[\s_\-]?waltz"#, .vienneseWaltz),
        (#"^wiener[\s_\-]?walzer"#, .vienneseWaltz),
        (#"^v[\-_]?waltz"#, .vienneseWaltz),
        (#"^vwaltz"#, .vienneseWaltz),
        (#"^vw[\s_\-]"#, .vienneseWaltz),
        (#"^ww[\s_\-]"#, .vienneseWaltz),
        
        (#"^slow[\s_\-]?foxtrot"#, .foxtrot),
        (#"^slow[\s_\-]?fox"#, .foxtrot),
        (#"^foxtrot"#, .foxtrot),
        (#"^fox[\s_\-]"#, .foxtrot),
        (#"^sf[\s_\-]"#, .foxtrot),
        (#"^ft[\s_\-]"#, .foxtrot),
        
        (#"^quick[\s_\-]?step"#, .quickstep),
        (#"^qs[\s_\-]"#, .quickstep),
        
        // Latin
        (#"^cha[\s_\-]?cha[\s_\-]?cha"#, .chacha),
        (#"^cha[\s_\-]?cha"#, .chacha),
        (#"^chacha"#, .chacha),
        (#"^chachacha"#, .chacha),
        (#"^cc[\s_\-]"#, .chacha),
        (#"^ch[\s_\-]"#, .chacha),
        
        (#"^samba"#, .samba),
        (#"^sb[\s_\-]"#, .samba),
        (#"^sa[\s_\-]"#, .samba),
        (#"^sam[\s_\-]"#, .samba),
        
        (#"^rumba"#, .rumba),
        (#"^rhumba"#, .rumba),
        (#"^ru[\s_\-]"#, .rumba),
        (#"^rb[\s_\-]"#, .rumba),
        (#"^rum[\s_\-]"#, .rumba),
        
        (#"^paso[\s_\-]?doble"#, .pasoDoble),
        (#"^pasodoble"#, .pasoDoble),
        (#"^paso[\s_\-]"#, .pasoDoble),
        (#"^pd[\s_\-]"#, .pasoDoble),
        
        (#"^jive"#, .jive),
        (#"^jv[\s_\-]"#, .jive),
        (#"^ji[\s_\-]"#, .jive),
        
        // Social
        (#"^disco[\s_\-]?fox"#, .discofox),
        (#"^df[\s_\-]"#, .discofox),
        
        (#"^west[\s_\-]?coast[\s_\-]?swing"#, .westCoastSwing),
        (#"^westcoastswing"#, .westCoastSwing),
        (#"^wcs[\s_\-]"#, .westCoastSwing),
        
        (#"^salsa"#, .salsa),
        (#"^sl[\s_\-]"#, .salsa),
        
        (#"^bachata"#, .bachata),
        (#"^ba[\s_\-]"#, .bachata)
    ]

    /// Classifies dance type with high priority given to filename prefixes (e.g. "EWaltz - ...", "SA Samba - ...", "Rumba - ...")
    public static func match(from text: String) -> DanceType? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        let filename = (trimmed as NSString).lastPathComponent
        let baseName = (filename as NSString).deletingPathExtension
        
        // 1. Check for dance prefix right at the beginning of the filename
        if let match = matchPrefix(in: baseName) {
            return match
        }
        
        // 2. Check parent directories in path (e.g. ".../BestDanceMusic/Cha Cha Cha/Song.mp3")
        let components = trimmed.components(separatedBy: "/")
        for comp in components.reversed().dropFirst() {
            let cleanComp = comp.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanComp.isEmpty, let match = matchPrefix(in: cleanComp) {
                return match
            }
        }
        
        // 3. Fallback: Search for multi-word or strong aliases within filename
        let cleanName = baseName.replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .lowercased()
        
        for (pattern, dance) in prefixPatterns {
            let strippedPattern = pattern.replacingOccurrences(of: "^", with: "")
            if let regex = try? NSRegularExpression(pattern: "\\b\(strippedPattern)", options: .caseInsensitive) {
                let range = NSRange(location: 0, length: cleanName.utf16.count)
                if regex.firstMatch(in: cleanName, options: [], range: range) != nil {
                    return dance
                }
            }
        }
        
        return nil
    }
    
    private static func matchPrefix(in text: String) -> DanceType? {
        // Strip leading track numbers (e.g. "01 - ", "1. ") and bracketed tags (e.g. "[SW] ")
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let tagRegex = try? NSRegularExpression(pattern: #"^(\d{1,3}\.?\s*[-\u2013]?\s+|\[([A-Za-z0-9_\-]+)\]\s*)"#, options: .caseInsensitive) {
            clean = tagRegex.stringByReplacingMatches(in: clean, options: [], range: NSRange(location: 0, length: clean.utf16.count), withTemplate: "")
        }
        
        let lower = clean.lowercased()
        for item in prefixPatterns {
            if let regex = try? NSRegularExpression(pattern: item.pattern, options: .caseInsensitive) {
                let range = NSRange(location: 0, length: lower.utf16.count)
                if regex.firstMatch(in: lower, options: [], range: range) != nil {
                    return item.dance
                }
            }
        }
        
        return nil
    }
}

// MARK: - Palette Preview

#Preview("Dance Palette") {
    ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            Text("Standard Palette")
                .font(.headline)
                .foregroundColor(.white)
            
            ForEach(DanceType.allCases.filter { $0.category == .standard }) { dance in
                HStack(spacing: 10) {
                    DanceBadgeView(danceType: dance, isCompact: true)
                    Text(dance.rawValue)
                        .foregroundColor(.white)
                    Spacer()
                }
            }
            
            Divider().background(Color.white.opacity(0.2))
            
            Text("Social Palette")
                .font(.headline)
                .foregroundColor(.white)
            
            ForEach(DanceType.allCases.filter { $0.category == .social }) { dance in
                HStack(spacing: 10) {
                    DanceBadgeView(danceType: dance, isCompact: true)
                    Text(dance.rawValue)
                        .foregroundColor(.white)
                    Spacer()
                }
            }
            
            Divider().background(Color.white.opacity(0.2))
            
            Text("Category / Playlist Accents")
                .font(.headline)
                .foregroundColor(.white)
            
            ForEach(DanceCategory.allCases, id: \.self) { category in
                HStack(spacing: 10) {
                    Circle()
                        .fill(category.finalsAccentColor)
                        .frame(width: 22, height: 22)
                    Text("\(category.rawValue) Final")
                        .foregroundColor(.white)
                    Spacer()
                }
            }
        }
        .padding(20)
    }
    .frame(width: 360, height: 620)
    .background(Color(white: 0.08))
    .preferredColorScheme(.dark)
}
