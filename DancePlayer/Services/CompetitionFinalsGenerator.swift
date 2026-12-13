//
//  CompetitionFinalsGenerator.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  WDSF/WDC 5-dance competition finals generation, multi-heat rotation, and breaks.
//

import Foundation

public struct FinalGenerationError: LocalizedError {
    public let discipline: CompetitionFinalsGenerator.Discipline
    public let missingDances: [DanceType]
    
    public var errorDescription: String? {
        let names = missingDances.map(\.rawValue).joined(separator: ", ")
        return "Not enough songs for a \(discipline.rawValue) final. No eligible tracks for: \(names). Add at least one song for each of the five dances (or lower the minimum rating)."
    }
}

public final class CompetitionFinalsGenerator: Sendable {
    public static let shared = CompetitionFinalsGenerator()
    
    public init() {}
    
    public enum Discipline: String, CaseIterable, Identifiable, Sendable {
        case standard = "Standard"
        case latin = "Latin"
        
        public var id: String { rawValue }
        
        public var dances: [DanceType] {
            switch self {
            case .standard:
                return [.waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep]
            case .latin:
                return [.samba, .chacha, .rumba, .pasoDoble, .jive]
            }
        }
    }
    
    /// Generates a competition playlist with tracks only. Breaks, announcements and
    /// pacing are player settings — a final is just an ordered sequence of songs.
    public func generateFinal(
        name: String? = nil,
        discipline: Discipline,
        availableTracks: [Track],
        minRating: Int = 0,
        heatsCount: Int = 1,
        sameSongForAllHeats: Bool = true
    ) throws -> Playlist {
        let defaultName: String
        if heatsCount > 1 {
            defaultName = "\(discipline.rawValue) Final (\(heatsCount) Heats)"
        } else {
            defaultName = "\(discipline.rawValue) Final"
        }
        
        let playlistName = name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? name!.trimmingCharacters(in: .whitespacesAndNewlines)
            : defaultName
        
        let playlist = Playlist(
            name: playlistName,
            isCompetitionFinal: true
        )
        
        var entries: [PlaylistEntry] = []
        var orderIndex = 0
        
        let dances = discipline.dances
        
        // A final is only valid when every one of its five dances has at least
        // one eligible track. Never fill a missing dance with another dance's
        // song (that is how Quicksteps ended up in Latin finals).
        var tracksByDance: [DanceType: [Track]] = [:]
        var missingDances: [DanceType] = []
        
        for dance in dances {
            var matching = availableTracks.filter { $0.danceType == dance && $0.qualityRating >= minRating }
            if matching.isEmpty {
                matching = availableTracks.filter { $0.danceType == dance }
            }
            if matching.isEmpty {
                missingDances.append(dance)
            } else {
                tracksByDance[dance] = matching
            }
        }
        
        guard missingDances.isEmpty else {
            throw FinalGenerationError(discipline: discipline, missingDances: missingDances)
        }
        
        // Grouping sequence: All Heats for Dance 1 (e.g. Samba Heat 1, Heat 2, Heat 3),
        // then move to next dance (e.g. Cha Cha Cha Heat 1, Heat 2, Heat 3)
        for dance in dances {
            let matching = tracksByDance[dance] ?? []
            let sharedTrack = matching.randomElement()
            
            for heat in 1...heatsCount {
                let chosenTrack: Track?
                if sameSongForAllHeats {
                    chosenTrack = sharedTrack
                } else {
                    chosenTrack = matching.randomElement()
                }
                
                guard let track = chosenTrack else { continue }
                
                let trackEntry = PlaylistEntry(orderIndex: orderIndex, track: track)
                // Only attach Heat announcement if there is more than 1 heat
                if heatsCount > 1 {
                    trackEntry.announcementText = "Heat \(heat)"
                } else {
                    trackEntry.announcementText = nil
                }
                entries.append(trackEntry)
                orderIndex += 1
            }
        }
        
        playlist.entries = entries
        return playlist
    }
}
