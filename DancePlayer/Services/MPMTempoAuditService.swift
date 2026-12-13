//
//  MPMTempoAuditService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Audits and verifies song tempo (MPM) across all registered tracks:
//  - Inspects file tags vs dance type regulation MPM ranges
//  - Detects if tempo was prefilled, missing, or mismatched
//  - Persists audited MPM (and synced TBPM) directly to audio files and database
//

import Foundation
import SwiftData

public struct MPMTrackAuditResult: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let artist: String
    public let danceType: DanceType
    public let originalBPM: Double
    public let detectedOriginalMPM: Double
    public let correctedMPM: Double
    public let correctedBPM: Double
    public let statusDescription: String
    public let hasDiscrepancy: Bool
    
    public var originalMPMFormatted: String {
        if detectedOriginalMPM <= 0 {
            return "None (0)"
        }
        return "\(Int(round(detectedOriginalMPM))) MPM"
    }
    
    public var correctedMPMFormatted: String {
        return "\(Int(round(correctedMPM))) MPM"
    }
}

public struct MPMBatchAuditSummary: Sendable {
    public let totalScanned: Int
    public let alreadyCorrectCount: Int
    public let normalizedCount: Int
    public let defaultAssignedCount: Int
    public let results: [MPMTrackAuditResult]
}

@MainActor
public final class MPMTempoAuditService {
    public static let shared = MPMTempoAuditService()
    
    public init() {}
    
    /// Analyzes all tracks in the database and returns a detailed audit report before any disk changes
    public func analyzeTracks(_ tracks: [Track]) -> MPMBatchAuditSummary {
        var results: [MPMTrackAuditResult] = []
        var alreadyCorrect = 0
        var normalized = 0
        var defaultAssigned = 0
        
        for track in tracks {
            let dance = track.danceType
            let beats = max(1, dance.beatsPerBar)
            let currentBPM = track.bpm
            let currentMPM = currentBPM / Double(beats)
            
            var targetMPM: Double = 0.0
            var status = ""
            var hasDiscrepancy = false
            
            // Priority 1: If track has manually tapped / verified Beat 1 points
            if track.tappedBeat1s.count >= 2 {
                let intervals = zip(track.tappedBeat1s, track.tappedBeat1s.dropFirst()).map { $1 - $0 }
                let validIntervals = intervals.filter { $0 > 0.4 && $0 < 12.0 }
                if !validIntervals.isEmpty {
                    let medianBar = validIntervals.sorted()[validIntervals.count / 2]
                    let rawMPM = 60.0 / medianBar
                    let exactMPM = dance.normalizeMPMToRegulationRange(rawMPM)
                    targetMPM = exactMPM
                    status = "Calculated from \(track.tappedBeat1s.count) tapped Beat 1 markers (\(String(format: "%.1f", exactMPM)) MPM)"
                    hasDiscrepancy = (abs(round(currentMPM) - round(exactMPM)) >= 1.0)
                    if hasDiscrepancy {
                        normalized += 1
                    } else {
                        alreadyCorrect += 1
                    }
                }
            }
            
            if targetMPM == 0.0 {
                if currentBPM <= 0 {
                    // Missing BPM: Assign regulation midpoint
                    let midMPM = Double(dance.regulationMPMRange.lowerBound + dance.regulationMPMRange.upperBound) / 2.0
                    targetMPM = midMPM
                    status = "Missing tempo: assigned standard midpoint (\(Int(midMPM)) MPM)"
                    hasDiscrepancy = true
                    defaultAssigned += 1
                } else if dance != .other {
                    let mpmRange = dance.regulationMPMRange
                    let bpmRange = dance.regulationBPMRange
                    
                    // Case: Was entered as MPM into the BPM field (e.g. 29 for Slow Waltz where BPM should be 87)
                    if currentBPM >= Double(mpmRange.lowerBound - 5) && currentBPM <= Double(mpmRange.upperBound + 5) &&
                        currentBPM < Double(bpmRange.lowerBound - 10) {
                        targetMPM = currentBPM // The value was actually MPM!
                        status = "Corrected MPM tag misinterpreted as BPM (\(Int(currentBPM)) MPM -> \(Int(currentBPM * Double(beats))) BPM)"
                        hasDiscrepancy = true
                        normalized += 1
                    } else {
                        // Valid BPM: derive MPM
                        targetMPM = currentBPM / Double(beats)
                        if mpmRange.contains(Int(round(targetMPM))) {
                            status = "In regulation range (\(Int(round(targetMPM))) MPM)"
                            alreadyCorrect += 1
                        } else {
                            status = "Outside regulation range (\(Int(round(targetMPM))) MPM)"
                            alreadyCorrect += 1
                        }
                    }
                } else {
                    targetMPM = currentBPM / Double(beats)
                    status = "Tempo verified (\(Int(round(targetMPM))) MPM)"
                    alreadyCorrect += 1
                }
            }
            
            let targetBPM = targetMPM * Double(beats)
            
            results.append(MPMTrackAuditResult(
                id: track.id,
                title: track.title,
                artist: track.artist,
                danceType: dance,
                originalBPM: currentBPM,
                detectedOriginalMPM: currentMPM,
                correctedMPM: targetMPM,
                correctedBPM: targetBPM,
                statusDescription: status,
                hasDiscrepancy: hasDiscrepancy
            ))
        }
        
        return MPMBatchAuditSummary(
            totalScanned: tracks.count,
            alreadyCorrectCount: alreadyCorrect,
            normalizedCount: normalized,
            defaultAssignedCount: defaultAssigned,
            results: results
        )
    }
    
    /// Applies audited tempo to database and writes MPM to audio file tags (TXXX:MPM and TBPM)
    public func applyAuditUpdates(tracks: [Track], auditResults: [MPMTrackAuditResult]) async -> Int {
        var updatedCount = 0
        let resultMap = Dictionary(uniqueKeysWithValues: auditResults.map { ($0.id, $0) })
        
        for track in tracks {
            guard let result = resultMap[track.id] else { continue }
            
            let needsUpdate = result.hasDiscrepancy || track.mpm != result.correctedMPM
            if needsUpdate {
                track.bpm = result.correctedBPM
                track.updateTempo(newMPM: result.correctedMPM)
                updatedCount += 1
            } else {
                // Ensure tag exists on disk even if memory value was already set
                track.updateTempo(newMPM: track.mpm)
            }
        }
        
        return updatedCount
    }
}
