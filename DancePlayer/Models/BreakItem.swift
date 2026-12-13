//
//  BreakItem.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Compliant with WDSF/WDC competition round break specifications.
//

import Foundation

public enum BreakMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case countdown = "countdown"
    case applause = "applause"
    case silence = "silence"
    
    public var id: String { rawValue }
    
    public var displayName: String {
        switch self {
        case .countdown: return "Countdown Beeps"
        case .applause: return "Crowd Applause"
        case .silence: return "Silence"
        }
    }
    
    public var iconName: String {
        switch self {
        case .countdown: return "timer"
        case .applause: return "hands.clap.fill"
        case .silence: return "speaker.slash.fill"
        }
    }
    
    /// Compact single-word label for tight module headers.
    public var shortName: String {
        switch self {
        case .countdown: return "Beeps"
        case .applause: return "Applause"
        case .silence: return "Silence"
        }
    }
}

public struct BreakItem: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var durationSec: TimeInterval
    public var mode: BreakMode
    public var announcementText: String?
    public var nextDance: DanceType?
    public var currentHeat: Int?
    public var totalHeats: Int?
    
    public init(
        id: UUID = UUID(),
        durationSec: TimeInterval = 15.0,
        mode: BreakMode = .countdown,
        announcementText: String? = nil,
        nextDance: DanceType? = nil,
        currentHeat: Int? = nil,
        totalHeats: Int? = nil
    ) {
        self.id = id
        self.durationSec = durationSec
        self.mode = mode
        self.announcementText = announcementText
        self.nextDance = nextDance
        self.currentHeat = currentHeat
        self.totalHeats = totalHeats
    }
}
