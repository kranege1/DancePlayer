//
//  LibraryCacheRepairService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  On launch, ensures every registered track has a local sandbox copy in AudioCache,
//  re-caching from its security-scoped bookmark if the copy is missing.
//

import Foundation
import SwiftData

@MainActor
public enum LibraryCacheRepairService {
    public static func repairMissingCaches(in context: ModelContext) async {
        guard let tracks = try? context.fetch(FetchDescriptor<Track>()) else { return }
        var repaired = 0
        var missing = 0
        
        for track in tracks {
            // Already cached locally -> make sure relative path is recorded
            if let cached = AudioCacheManager.shared.localCacheURL(for: track) {
                if track.localCacheRelativePath == nil {
                    track.localCacheRelativePath = AudioCacheManager.shared.cacheRelativePath(
                        for: track.id, fileExtension: cached.pathExtension)
                }
                continue
            }
            
            // Not cached: try to restore from the original file via bookmark
            guard let bookmark = track.bookmarkData,
                  let resolved = FileAccessService.shared.resolveBookmark(from: bookmark) else {
                missing += 1
                continue
            }
            defer { resolved.url.stopAccessingSecurityScopedResource() }
            
            if let cached = try? await AudioCacheManager.shared.getOrCacheAudioFile(from: resolved.url, trackID: track.id) {
                track.localCacheRelativePath = AudioCacheManager.shared.cacheRelativePath(
                    for: track.id, fileExtension: cached.pathExtension)
                repaired += 1
            } else {
                missing += 1
            }
        }
        
        try? context.save()
        debugLog("Cache repair: \(tracks.count) tracks, \(repaired) re-cached, \(missing) unavailable")
    }
}
