//
//  LibraryMaintenanceService.swift
//  DancePlayer
//
//  Library-wide maintenance shared by DanceBucketsView and LibraryView.
//
//  Why this exists: both views carried their own copy of the duplicate rule.
//  A track counts as a duplicate when its file hash was already seen, or when the
//  combination of dance, title and artist repeats. Keeping that rule in one place
//  stops the two screens from drifting apart as the app grows.
//

import Foundation
import SwiftData

@MainActor
enum LibraryMaintenanceService {
    /// Deletes duplicate registrations and returns how many were removed.
    /// Favourites win over non-favourites; otherwise the older entry is kept.
    @discardableResult
    static func removeDuplicates(from tracks: [Track], in context: ModelContext) -> Int {
        var seenHashes = Set<String>()
        var seenDanceKeys = Set<String>()
        var toDelete: [Track] = []
        
        let sorted = tracks.sorted {
            if $0.isFavorite != $1.isFavorite {
                return $0.isFavorite && !$1.isFavorite
            }
            return $0.dateAdded < $1.dateAdded
        }
        
        for track in sorted {
            let normTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let normArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let danceKey = "\(track.danceTypeRaw.lowercased())|\(normTitle)|\(normArtist)"
            let hasValidHash = !track.fileHash.isEmpty
            
            if (hasValidHash && seenHashes.contains(track.fileHash)) || seenDanceKeys.contains(danceKey) {
                toDelete.append(track)
            } else {
                if hasValidHash {
                    seenHashes.insert(track.fileHash)
                }
                seenDanceKeys.insert(danceKey)
            }
        }
        
        for track in toDelete {
            context.delete(track)
        }
        
        try? context.save()
        return toDelete.count
    }
}
