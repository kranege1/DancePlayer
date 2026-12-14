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
    
    /// Registers a Beat 1 click at `timestamp`.
    /// - 1st click: sets the Beat 1 anchor immediately.
    /// - 2nd click: computes the exact bar/phrase duration directly from `t2 - t1`.
    /// - 3rd+ click (anywhere in the song): refines the bar duration and phase
    ///   across all clicks via OLS without discarding earlier points.
    public func registerBeat1Click(at timestamp: Double) {
        let beatsPerBar = max(1, danceType.beatsPerBar)
        let phraseBeats = danceType.countingPhraseBeats
        let isSixBeatPhrase = (phraseBeats == 6)
        let currentBeatSec = bpm > 20 ? (60.0 / bpm) : 0.5
        let currentPhraseSec = currentBeatSec * Double(phraseBeats)
        
        // Ignore accidental double-clicks within 0.35s
        var points = tappedBeat1s
        if let nearIdx = points.firstIndex(where: { abs($0 - timestamp) < 0.35 }) {
            points[nearIdx] = timestamp
            points.sort()
            self.tappedBeat1s = points
            setNormalizedBeat1Offset(from: timestamp, phraseInterval: currentPhraseSec)
            persistTempoAndBeat1s()
            return
        }
        
        points.append(timestamp)
        points.sort()
        self.tappedBeat1s = points
        
        if points.count == 1 {
            setNormalizedBeat1Offset(from: points[0], phraseInterval: currentPhraseSec)
        } else if points.count == 2 {
            // 2nd click: measure the direct interval between the two taps
            let delta = points[1] - points[0]
            let newBPM = estimateBPMFromTwoBeat1Clicks(delta: delta, beatsPerBar: beatsPerBar, isSixBeatPhrase: isSixBeatPhrase)
            self.bpm = newBPM
            let newPhraseSec = (60.0 / max(20.0, newBPM)) * Double(phraseBeats)
            setNormalizedBeat1Offset(from: points[0], phraseInterval: newPhraseSec)
        } else {
            // 3rd+ click: refine BPM and phase across all clicks using OLS
            let estPhraseSec = (60.0 / max(20.0, self.bpm)) * Double(phraseBeats)
            if let fit = BarGridSolver.shared.solveLinearGrid(anchors: points, estimatedBarInterval: estPhraseSec) {
                let candidateBPM = (60.0 * Double(phraseBeats)) / fit.barInterval
                if candidateBPM > 30.0 && candidateBPM < 300.0 {
                    self.bpm = candidateBPM
                }
                let finalPhraseSec = (60.0 / max(20.0, self.bpm)) * Double(phraseBeats)
                setNormalizedBeat1Offset(from: fit.t0, phraseInterval: finalPhraseSec)
            }
        }
        persistTempoAndBeat1s()
    }
    
    /// Converts the interval `delta` between 2 user Beat-1 clicks into BPM,
    /// supporting single-bar, multi-bar, and (for Jive/Quickstep) 6-beat figures.
    private func estimateBPMFromTwoBeat1Clicks(delta: Double, beatsPerBar: Int, isSixBeatPhrase: Bool) -> Double {
        let regRange = danceType.regulationMPMRange
        let targetMidMPM = Double(regRange.lowerBound + regRange.upperBound) / 2.0
        
        var bestBPM = bpm > 20 ? bpm : (targetMidMPM * Double(beatsPerBar))
        var bestDist = Double.infinity
        
        // Test plausible multiples: 1..8 bars, or 1..4 6-beat phrases
        let beatCountsToTry: [Int] = isSixBeatPhrase
            ? [4, 6, 8, 12, 16, 18, 24]
            : (1...8).map { $0 * beatsPerBar }
        
        for beatCount in beatCountsToTry {
            let candidateBPM = (60.0 * Double(beatCount)) / delta
            let candidateMPM = candidateBPM / Double(beatsPerBar)
            let dist = abs(candidateMPM - targetMidMPM)
            if candidateMPM >= 15.0 && candidateMPM <= 90.0 && dist < bestDist {
                bestDist = dist
                bestBPM = candidateBPM
            }
        }
        return bestBPM
    }
    
    /// Sets a single Beat 1 phase anchor normalized near the start of the song
    /// so the bar/phrase grid stays positive and never resets mid-song.
    public func setBeat1Phase(at timestamp: Double) {
        let beatSec = bpm > 0 ? (60.0 / bpm) : 0.5
        let phraseBeats = danceType.countingPhraseBeats
        let phraseInterval = beatSec * Double(phraseBeats)
        setNormalizedBeat1Offset(from: timestamp, phraseInterval: phraseInterval)
        self.tappedBeat1s = [timestamp]
        persistTempoAndBeat1s()
    }
    
    private func setNormalizedBeat1Offset(from timestamp: Double, phraseInterval: Double) {
        guard phraseInterval > 0.1 else {
            self.beat1OffsetSec = max(0.0, timestamp)
            return
        }
        let wrapped = timestamp.truncatingRemainder(dividingBy: phraseInterval)
        self.beat1OffsetSec = wrapped >= 0 ? wrapped : (wrapped + phraseInterval)
    }
    
    /// Shifts the current Beat 1 phase by `beatShift` beats, keeping both
    /// `beat1OffsetSec` and any saved `tappedBeat1s` aligned.
    public func shiftBeat1Phase(by beatShift: Int) {
        let shifted = DownbeatDetectionService.shared.shiftPhase(
            currentBeat1: beat1OffsetSec,
            beatShift: beatShift,
            bpm: bpm
        )
        let delta = shifted - beat1OffsetSec
        self.beat1OffsetSec = shifted
        if !tappedBeat1s.isEmpty {
            self.tappedBeat1s = tappedBeat1s.map { max(0.0, $0 + delta) }
        }
        persistTempoAndBeat1s()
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
    
    /// Returns the continuous Beat 1 phase anchor for the entire track grid so
    /// the bar/phrase count never jumps mid-song.
    public func beat1Anchor(near time: Double) -> Double {
        return beat1OffsetSec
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
        // Avoid rewriting audio files on disk while AVAudioPlayerNode is actively
        // streaming, which can cause an audible crackle/glitch.
        guard !AudioEngineService.shared.isPlaying else { return }
        
        Task.detached(priority: .utility) { [bookmark = self.bookmarkData, relPath = self.localCacheRelativePath] in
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
