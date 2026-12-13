//
//  Track.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  SwiftData Model for persistent dance audio tracks.
//

import Foundation
import SwiftData

@Model
public final class Track {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var artist: String
    public var danceTypeRaw: String
    public var bpm: Double
    public var qualityRating: Int // 0 to 5 stars
    public var rhythmRating: Int
    public var cueStartSec: Double
    public var targetPlaytimeSec: Double
    public var beat1OffsetSec: Double
    public var tappedBeat1s: [Double]
    public var bookmarkData: Data?
    public var localCacheRelativePath: String?
    public var fileHash: String
    public var isFavorite: Bool
    public var dateAdded: Date
    /// Set once ShazamKit successfully identified this track; later recognition
    /// runs skip it.
    public var identifiedAt: Date?
    /// Cover art downloaded from the Shazam match, stored outside the main
    /// store file.
    @Attribute(.externalStorage) public var artworkData: Data?
    /// How the metadata was matched: "shazam" (audio) or "metadata" (title
    /// lookup). `nil` while unidentified.
    public var identificationSourceRaw: String?
    public var durationSec: Double
    
    // A-B Looper points
    public var loopInSec: Double?
    public var loopOutSec: Double?
    
    // Custom Counting Style override (Numbers, Slow/Quick, Syllables)
    public var countingStyleRaw: String? = nil
    
    public init(
        id: UUID = UUID(),
        title: String,
        artist: String = "",
        danceType: DanceType = .other,
        bpm: Double = 0.0,
        qualityRating: Int = 0,
        rhythmRating: Int = 0,
        cueStartSec: Double = 0.0,
        targetPlaytimeSec: Double = 90.0,
        beat1OffsetSec: Double = 0.0,
        tappedBeat1s: [Double] = [],
        bookmarkData: Data? = nil,
        localCacheRelativePath: String? = nil,
        fileHash: String = "",
        isFavorite: Bool = false,
        durationSec: Double = 0.0,
        loopInSec: Double? = nil,
        loopOutSec: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.danceTypeRaw = danceType.rawValue
        self.bpm = bpm
        self.qualityRating = max(0, min(5, qualityRating))
        self.rhythmRating = rhythmRating
        self.cueStartSec = cueStartSec
        self.targetPlaytimeSec = targetPlaytimeSec
        self.beat1OffsetSec = beat1OffsetSec
        self.tappedBeat1s = tappedBeat1s
        self.bookmarkData = bookmarkData
        self.localCacheRelativePath = localCacheRelativePath
        self.fileHash = fileHash
        self.isFavorite = isFavorite
        self.dateAdded = Date()
        self.durationSec = durationSec
        self.loopInSec = loopInSec
        self.loopOutSec = loopOutSec
    }
    
    public var danceType: DanceType {
        get {
            DanceType(rawValue: danceTypeRaw) ?? .other
        }
        set {
            danceTypeRaw = newValue.rawValue
        }
    }
    
    /// Pedagogical counting style for this track (defaults to the dance's standard style if not overridden)
    public var countingStyle: CountingStyle {
        get {
            if let raw = countingStyleRaw, let style = CountingStyle(rawValue: raw) {
                return style
            }
            return danceType.defaultCountingStyle
        }
        set {
            countingStyleRaw = newValue.rawValue
        }
    }
    
    /// Measures Per Minute (MPM = BPM / beatsPerBar)
    public var mpm: Double {
        get {
            let beats = max(1, danceType.beatsPerBar)
            return bpm / Double(beats)
        }
        set {
            let beats = max(1, danceType.beatsPerBar)
            self.bpm = newValue * Double(beats)
        }
    }
    
    /// Estimated bar interval based on BPM and dance beats per bar
    public var barIntervalSec: Double {
        guard bpm > 0 else { return 2.0 }
        return (Double(danceType.beatsPerBar) * 60.0) / bpm
    }
    
    /// Updates rating (0 to 5 stars) and writes the change directly back to the file metadata
    public func updateRating(_ newRating: Int) {
        let clamped = max(0, min(5, newRating))
        self.qualityRating = clamped
        
        // Write back asynchronously to disk file
        Task.detached(priority: .userInitiated) { [bookmark = self.bookmarkData, relPath = self.localCacheRelativePath] in
            
            // 1. Resolve security-scoped bookmark if present
            if let bookmark = bookmark {
                if let resolved = FileAccessService.shared.resolveBookmark(from: bookmark) {
                    defer {
                        FileAccessService.shared.stopAccessing(url: resolved.url)
                    }
                    do {
                        try await AudioMetadataWriterService.shared.writeRating(clamped, to: resolved.url)
                        debugLog("Successfully wrote Bewertung \(clamped)★ to original file: \(resolved.url.path)")
                    } catch {
                        debugLog("Failed writing Bewertung to original file: \(error)")
                    }
                }
            }
            
            // 2. Also write to cached copy if available
            let searchBases = [
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ].compactMap { $0 }
            
            if let relPath = relPath {
                for base in searchBases {
                    let cachedPath = base.appendingPathComponent(relPath)
                    if FileManager.default.fileExists(atPath: cachedPath.path) {
                        try? await AudioMetadataWriterService.shared.writeRating(clamped, to: cachedPath)
                        debugLog("Successfully wrote Bewertung \(clamped)★ to cached file: \(cachedPath.path)")
                    }
                }
            }
        }
    }
    
    /// Adds a manually tapped Beat 1 timestamp, recalculates exact barInterval and MPM if >= 2 points, and writes to tags
    public func addTappedBeat1(_ timestamp: Double) {
        var points = self.tappedBeat1s
        // Avoid duplicate taps within 0.3s
        if points.contains(where: { abs($0 - timestamp) < 0.3 }) {
            return
        }
        points.append(timestamp)
        points.sort()
        self.tappedBeat1s = points
        recalculateTempoFromTappedBeat1s()
        persistTempoAndBeat1s()
    }
    
    /// Removes the most recently tapped Beat 1 or clears all
    public func removeLastBeat1() {
        guard !tappedBeat1s.isEmpty else { return }
        tappedBeat1s.removeLast()
        recalculateTempoFromTappedBeat1s()
        persistTempoAndBeat1s()
    }
    
    /// Fits the bar grid through ALL tapped Beat 1s:
    /// 1. Median interval -> rough MPM, normalized into the WDSF regulation range
    /// 2. Ordinary Least Squares fit across every tap -> exact bar interval (no accumulated drift)
    private func recalculateTempoFromTappedBeat1s() {
        let points = tappedBeat1s.sorted()
        if let first = points.first {
            beat1OffsetSec = first
        }
        guard points.count >= 2 else { return }
        
        let intervals = zip(points, points.dropFirst()).map { $1 - $0 }
        let validIntervals = intervals.filter { $0 > 0.4 && $0 < 12.0 }
        guard !validIntervals.isEmpty else { return }
        
        let sortedIntervals = validIntervals.sorted()
        let medianBar = sortedIntervals[sortedIntervals.count / 2]
        let normalizedMPM = danceType.normalizeMPMToRegulationRange(60.0 / medianBar)
        guard normalizedMPM > 0 else { return }
        let estimatedBarInterval = 60.0 / normalizedMPM
        
        // Refine the bar interval with a least-squares fit through all taps
        if let fit = BarGridSolver.shared.solveLinearGrid(anchors: points, estimatedBarInterval: estimatedBarInterval),
           fit.barInterval > 0.2,
           abs(fit.barInterval - estimatedBarInterval) / estimatedBarInterval < 0.15 {
            self.mpm = 60.0 / fit.barInterval
        } else {
            self.mpm = normalizedMPM
        }
    }
    
    /// Returns the grid phase anchor for a given playback time:
    /// the latest user-tapped Beat 1 at or before `time` (or the first tap / auto offset otherwise).
    /// This makes the bar grid pass exactly through every user-defined Beat 1.
    public func beat1Anchor(near time: Double) -> Double {
        let points = tappedBeat1s.sorted()
        guard let first = points.first else { return beat1OffsetSec }
        return points.last(where: { $0 <= time }) ?? first
    }
    
    /// Updates track tempo (in MPM), converts to BPM, and persists changes to audio file tags (TXXX:MPM and TBPM)
    public func updateTempo(newMPM: Double) {
        self.mpm = newMPM
        persistTempoAndBeat1s()
    }
    
    /// Writes current MPM, BPM, and Beat 1 timestamps directly to original audio file tags
    public func persistTempoAndBeat1s() {
        let currentMPM = self.mpm
        let currentBPM = self.bpm
        let currentBeat1s = self.tappedBeat1s
        
        Task.detached(priority: .userInitiated) { [bookmark = self.bookmarkData, relPath = self.localCacheRelativePath] in
            // 1. Resolve security-scoped bookmark if present
            if let bookmark = bookmark {
                if let resolved = FileAccessService.shared.resolveBookmark(from: bookmark) {
                    defer {
                        FileAccessService.shared.stopAccessing(url: resolved.url)
                    }
                    do {
                        try await AudioMetadataWriterService.shared.writeTempo(
                            mpm: currentMPM,
                            bpm: currentBPM,
                            beat1s: currentBeat1s,
                            to: resolved.url
                        )
                        debugLog("Successfully wrote MPM \(Int(round(currentMPM))) and \(currentBeat1s.count) Beat1s to original file: \(resolved.url.path)")
                    } catch {
                        debugLog("Failed writing MPM/Beat1s to original file: \(error)")
                    }
                }
            }
            
            // 2. Also write to cached copy if available
            let searchBases = [
                FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
                FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ].compactMap { $0 }
            
            if let relPath = relPath {
                for base in searchBases {
                    let cachedPath = base.appendingPathComponent(relPath)
                    if FileManager.default.fileExists(atPath: cachedPath.path) {
                        try? await AudioMetadataWriterService.shared.writeTempo(
                            mpm: currentMPM,
                            bpm: currentBPM,
                            beat1s: currentBeat1s,
                            to: cachedPath
                        )
                        debugLog("Successfully wrote MPM \(Int(round(currentMPM))) and \(currentBeat1s.count) Beat1s to cached file: \(cachedPath.path)")
                    }
                }
            }
        }
    }
}

public extension Track {
    /// True when title/artist/artwork came from a title lookup rather than an
    /// audio match; the UI marks these covers with a question mark.
    var isHeuristicIdentification: Bool {
        identificationSourceRaw == "metadata"
    }
}
