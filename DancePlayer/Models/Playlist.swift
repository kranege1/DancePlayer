//
//  Playlist.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  SwiftData Model for custom playlists and competition round queues.
//

import Foundation
import SwiftUI
import SwiftData

public enum PlaylistEntryType: String, Codable, Sendable {
    case track = "track"
    case `break` = "break"
}

@Model
public final class PlaylistEntry {
    @Attribute(.unique) public var id: UUID
    public var orderIndex: Int
    public var entryTypeRaw: String
    
    // Track reference
    public var track: Track?
    
    // Break reference / configuration
    public var breakDurationSec: Double
    public var breakModeRaw: String
    public var announcementText: String?
    
    public init(
        id: UUID = UUID(),
        orderIndex: Int,
        track: Track
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.entryTypeRaw = PlaylistEntryType.track.rawValue
        self.track = track
        self.breakDurationSec = 15.0
        self.breakModeRaw = BreakMode.countdown.rawValue
        self.announcementText = nil
    }
    
    public init(
        id: UUID = UUID(),
        orderIndex: Int,
        breakItem: BreakItem
    ) {
        self.id = id
        self.orderIndex = orderIndex
        self.entryTypeRaw = PlaylistEntryType.break.rawValue
        self.track = nil
        self.breakDurationSec = breakItem.durationSec
        self.breakModeRaw = breakItem.mode.rawValue
        self.announcementText = breakItem.announcementText
    }
    
    public var entryType: PlaylistEntryType {
        PlaylistEntryType(rawValue: entryTypeRaw) ?? .track
    }
    
    public var breakMode: BreakMode {
        BreakMode(rawValue: breakModeRaw) ?? .countdown
    }
}

@Model
public final class Playlist {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var dateCreated: Date
    public var isCompetitionFinal: Bool
    public var defaultBreakDurationSec: Double
    public var defaultBreakModeRaw: String?
    public var defaultAnnouncementsEnabled: Bool?
    
    @Relationship(deleteRule: .cascade)
    public var entries: [PlaylistEntry]
    
    public init(
        id: UUID = UUID(),
        name: String,
        isCompetitionFinal: Bool = false,
        defaultBreakDurationSec: Double = 15.0,
        defaultBreakMode: BreakMode = .countdown,
        defaultAnnouncementsEnabled: Bool = true,
        entries: [PlaylistEntry] = []
    ) {
        self.id = id
        self.name = name
        self.dateCreated = Date()
        self.isCompetitionFinal = isCompetitionFinal
        self.defaultBreakDurationSec = defaultBreakDurationSec
        self.defaultBreakModeRaw = defaultBreakMode.rawValue
        self.defaultAnnouncementsEnabled = defaultAnnouncementsEnabled
        self.entries = entries
    }
    
    public var defaultBreakMode: BreakMode {
        get { BreakMode(rawValue: defaultBreakModeRaw ?? "") ?? .countdown }
        set { defaultBreakModeRaw = newValue.rawValue }
    }
    
    public var announcementsEnabled: Bool {
        get { defaultAnnouncementsEnabled ?? true }
        set { defaultAnnouncementsEnabled = newValue }
    }
    
    public var sortedEntries: [PlaylistEntry] {
        entries.sorted { $0.orderIndex < $1.orderIndex }
    }
    
    /// Normalizes orderIndex across all entries so they are strictly contiguous (0, 1, 2...)
    public func normalizeOrderIndices() {
        let sorted = entries.sorted { $0.orderIndex < $1.orderIndex }
        for (idx, entry) in sorted.enumerated() {
            entry.orderIndex = idx
        }
    }
    
    /// Moves an entry from source offset to destination offset (compatible with onDelete / onMove)
    public func moveEntries(from source: IndexSet, to destination: Int) {
        var sorted = sortedEntries
        sorted.move(fromOffsets: source, toOffset: destination)
        for (idx, entry) in sorted.enumerated() {
            entry.orderIndex = idx
        }
    }
    
    /// Swaps/moves an entry up or down by 1 position
    public func moveEntry(at index: Int, direction: Int) {
        let sorted = sortedEntries
        let targetIndex = index + direction
        guard index >= 0, index < sorted.count, targetIndex >= 0, targetIndex < sorted.count else { return }
        let currentEntry = sorted[index]
        let targetEntry = sorted[targetIndex]
        let temp = currentEntry.orderIndex
        currentEntry.orderIndex = targetEntry.orderIndex
        targetEntry.orderIndex = temp
        normalizeOrderIndices()
    }
    
    /// Adds a track at the end of the playlist
    public func addTrack(_ track: Track) {
        let nextIndex = (entries.map(\.orderIndex).max() ?? -1) + 1
        let entry = PlaylistEntry(orderIndex: nextIndex, track: track)
        entries.append(entry)
    }
    
    /// Removes an entry and normalizes order
    public func removeEntry(_ entry: PlaylistEntry) {
        entries.removeAll { $0.id == entry.id }
        normalizeOrderIndices()
    }
}

// MARK: - Category Accent

public extension Playlist {
    /// Accent colour derived from the dance categories of the tracks in this
    /// playlist: Standard blue, Latin amber, Social green. Mixed sets read
    /// purple and empty playlists stay neutral.
    var categoryAccent: Color {
        let categories = Set(entries.compactMap { $0.track?.danceType.category })
        
        if categories.isEmpty {
            return Color(white: 0.55)
        }
        
        if categories.count == 1, let category = categories.first {
            return category.accentColor
        }
        
        return Color(red: 0.55, green: 0.35, blue: 0.78) // Mixed
    }
}

// MARK: - Finals Badge

public extension Playlist {
    /// Asset name of the circular finals artwork for single-category finals,
    /// or `nil` when the playlist is not a Standard/Latin competition final.
    var finalsBadgeAssetName: String? {
        guard isCompetitionFinal else { return nil }
        
        let categories = Set(entries.compactMap { $0.track?.danceType.category })
        guard categories.count == 1, let category = categories.first else { return nil }
        
        switch category {
        case .standard: return "FinalIconStandard"
        case .latin: return "FinalIconLatin"
        case .social: return nil
        }
    }
}
