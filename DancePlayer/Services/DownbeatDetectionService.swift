//
//  DownbeatDetectionService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Native DSP-based Beat Grid & Beat 1 (Downbeat) analyzer.
//  Analyzes the rhythmic body of the track (avoiding rubato intros), computes
//  a 200 Hz onset-strength envelope, refines BPM around the nominal tag tempo,
//  and picks the strongest bass-kick phase as Beat 1.
//

import Foundation
import AVFoundation
import Accelerate

public struct BeatGridEstimate: Sendable {
    public let beat1OffsetSec: TimeInterval
    public let refinedBPM: Double
}

public nonisolated final class DownbeatDetectionService: Sendable {
    public nonisolated static let shared = DownbeatDetectionService()
    
    public nonisolated init() {}
    
    /// Estimates both the exact BPM (within ±4 % of `nominalBPM`) and the Beat 1
    /// phase anchor from the rhythmic body of the track.
    public nonisolated func detectBeatGrid(
        in fileURL: URL,
        danceType: DanceType,
        nominalBPM: Double
    ) -> BeatGridEstimate? {
        guard nominalBPM > 40.0 else { return nil }
        let beatsPerBar = max(1, danceType.beatsPerBar)
        
        let didAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }
        
        do {
            let file = try AVAudioFile(forReading: fileURL)
            let sampleRate = file.processingFormat.sampleRate
            let totalFrames = file.length
            let totalDuration = Double(totalFrames) / max(1.0, sampleRate)
            guard totalDuration > 4.0, sampleRate > 0 else { return nil }
            
            // Analyze the rhythmic body of the song (20–65 s when long enough)
            // to skip rubato intros, applause or fade-ins.
            let windowStartSec: TimeInterval
            let windowEndSec: TimeInterval
            if totalDuration >= 50.0 {
                windowStartSec = 20.0
                windowEndSec = min(totalDuration - 2.0, 65.0)
            } else {
                windowStartSec = totalDuration * 0.20
                windowEndSec = totalDuration * 0.85
            }
            let analysisDuration = windowEndSec - windowStartSec
            guard analysisDuration >= 6.0 else { return nil }
            
            // 200 Hz envelope (5 ms per bin)
            let envRate = 200.0
            let hopFrames = max(1, Int(sampleRate / envRate))
            let actualEnvRate = sampleRate / Double(hopFrames)
            
            let startFrame = AVAudioFramePosition(windowStartSec * sampleRate)
            let framesToRead = AVAudioFramePosition(analysisDuration * sampleRate)
            file.framePosition = startFrame
            
            let chunkSize: AVAudioFrameCount = 8192
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunkSize) else {
                return nil
            }
            let channelCount = Int(file.processingFormat.channelCount)
            let invChannels = 1.0 / Float(max(1, channelCount))
            
            // Low-pass filter state (~170 Hz) to isolate bass/kick transients
            let cutoffHz = 170.0
            let dt = 1.0 / sampleRate
            let rc = 1.0 / (2.0 * .pi * cutoffHz)
            let alpha = Float(dt / (rc + dt))
            var lpState: Float = 0.0
            
            var lowEnergyBins: [Float] = []
            var fullEnergyBins: [Float] = []
            lowEnergyBins.reserveCapacity(Int(analysisDuration * actualEnvRate) + 16)
            fullEnergyBins.reserveCapacity(Int(analysisDuration * actualEnvRate) + 16)
            
            var hopAccumLow: Float = 0.0
            var hopAccumFull: Float = 0.0
            var hopCounter = 0
            var remaining = framesToRead
            
            while remaining > 0 {
                let toRead = AVAudioFrameCount(min(AVAudioFramePosition(chunkSize), remaining))
                try file.read(into: buffer, frameCount: toRead)
                let count = Int(buffer.frameLength)
                if count == 0 { break }
                guard let floatData = buffer.floatChannelData else { break }
                
                for f in 0..<count {
                    var mono: Float = 0.0
                    for ch in 0..<channelCount {
                        mono += floatData[ch][f]
                    }
                    mono *= invChannels
                    
                    lpState += alpha * (mono - lpState)
                    hopAccumLow += lpState * lpState
                    hopAccumFull += mono * mono
                    hopCounter += 1
                    
                    if hopCounter >= hopFrames {
                        let invHop = 1.0 / Float(hopCounter)
                        lowEnergyBins.append(sqrtf(hopAccumLow * invHop))
                        fullEnergyBins.append(sqrtf(hopAccumFull * invHop))
                        hopAccumLow = 0.0
                        hopAccumFull = 0.0
                        hopCounter = 0
                    }
                }
                remaining -= AVAudioFramePosition(count)
            }
            
            let binCount = fullEnergyBins.count
            guard binCount > 200 else { return nil }
            
            // Half-wave rectified onset strength (positive energy rise over local baseline)
            var onset = [Float](repeating: 0.0, count: binCount)
            var lowOnset = [Float](repeating: 0.0, count: binCount)
            let baseBins = 6 // ~30 ms lookback
            for i in baseBins..<binCount {
                var baseFull: Float = 0.0
                var baseLow: Float = 0.0
                for j in (i - baseBins)..<i {
                    baseFull += fullEnergyBins[j]
                    baseLow += lowEnergyBins[j]
                }
                baseFull /= Float(baseBins)
                baseLow /= Float(baseBins)
                
                let diffFull = max(0.0, fullEnergyBins[i] - baseFull)
                let diffLow = max(0.0, lowEnergyBins[i] - baseLow)
                onset[i] = (diffLow * 0.65) + (diffFull * 0.35)
                lowOnset[i] = diffLow
            }
            
            // Step 1: Refine BPM around nominalBPM (±4 %) and find the beat grid phase
            let minBPM = max(40.0, nominalBPM * 0.96)
            let maxBPM = nominalBPM * 1.04
            
            func bestPhaseScore(for bpm: Double, phaseStepSec: Double) -> (phase: Double, score: Float) {
                let beatSec = 60.0 / bpm
                let stepCount = max(1, Int(beatSec / phaseStepSec))
                let beatCount = Int(analysisDuration / beatSec) - 1
                guard beatCount > 4 else { return (0, 0) }
                
                var bestP = 0.0
                var bestS: Float = -1.0
                for pIdx in 0..<stepCount {
                    let phase = Double(pIdx) * phaseStepSec
                    var s: Float = 0.0
                    for b in 0..<beatCount {
                        let t = phase + Double(b) * beatSec
                        let center = Int(t * actualEnvRate)
                        // ±15 ms (±3 bins) tolerance per beat
                        let lo = max(0, center - 3)
                        let hi = min(binCount - 1, center + 3)
                        if lo <= hi {
                            var peak: Float = 0.0
                            for k in lo...hi where onset[k] > peak { peak = onset[k] }
                            s += peak
                        }
                    }
                    if s > bestS {
                        bestS = s
                        bestP = phase
                    }
                }
                return (bestP, bestS)
            }
            
            // Coarse BPM search (0.25 BPM steps)
            var coarseBPM = nominalBPM
            var coarseScore: Float = -1.0
            var bpmCursor = minBPM
            while bpmCursor <= maxBPM {
                let (_, s) = bestPhaseScore(for: bpmCursor, phaseStepSec: 0.010)
                if s > coarseScore {
                    coarseScore = s
                    coarseBPM = bpmCursor
                }
                bpmCursor += 0.25
            }
            
            // Fine BPM search (±0.35 BPM in 0.05 BPM steps)
            var bestBPM = coarseBPM
            var bestBeatPhase = 0.0
            var fineScore: Float = -1.0
            var fineCursor = max(minBPM, coarseBPM - 0.35)
            let fineEnd = min(maxBPM, coarseBPM + 0.35)
            while fineCursor <= fineEnd {
                let (p, s) = bestPhaseScore(for: fineCursor, phaseStepSec: 0.005)
                if s > fineScore {
                    fineScore = s
                    bestBPM = fineCursor
                    bestBeatPhase = p
                }
                fineCursor += 0.05
            }
            
            // Ultra-fine BPM search (±0.08 BPM in 0.01 BPM steps) to prevent drift over long tracks
            let ultraCenter = bestBPM
            var ultraCursor = max(minBPM, ultraCenter - 0.08)
            let ultraEnd = min(maxBPM, ultraCenter + 0.08)
            while ultraCursor <= ultraEnd {
                let (p, s) = bestPhaseScore(for: ultraCursor, phaseStepSec: 0.005)
                if s > fineScore {
                    fineScore = s
                    bestBPM = ultraCursor
                    bestBeatPhase = p
                }
                ultraCursor += 0.01
            }
            
            // Step 2: Among the `beatsPerBar` (3 or 4) beat positions, pick Beat 1
            // using bass-kick onset dominance across all bars in the analysis window.
            let beatSec = 60.0 / bestBPM
            let barInterval = beatSec * Double(beatsPerBar)
            let totalBars = Int((analysisDuration - bestBeatPhase) / barInterval)
            var bestBeatIndex = 0
            if totalBars >= 2 {
                var bestBarScore: Float = -1.0
                for k in 0..<beatsPerBar {
                    var score: Float = 0.0
                    for bar in 0..<totalBars {
                        let t = bestBeatPhase + (Double(bar * beatsPerBar + k) * beatSec)
                        let center = Int(t * actualEnvRate)
                        let lo = max(0, center - 4)
                        let hi = min(binCount - 1, center + 4)
                        if lo <= hi {
                            var peak: Float = 0.0
                            for idx in lo...hi where lowOnset[idx] > peak { peak = lowOnset[idx] }
                            score += peak
                        }
                    }
                    if score > bestBarScore {
                        bestBarScore = score
                        bestBeatIndex = k
                    }
                }
            }
            
            // Absolute Beat 1 timestamp inside the song, snapped to the exact audio peak
            let beat1InWindow = windowStartSec + bestBeatPhase + Double(bestBeatIndex) * beatSec
            let snappedBeat1 = TransientSnappingEngine.shared.snapToNearestTransient(
                in: fileURL,
                tapTime: beat1InWindow,
                windowSec: 0.04
            )
            // Wrap back to the first bar near t=0 while keeping exact phase alignment
            let offsetNearZero = snappedBeat1.truncatingRemainder(dividingBy: barInterval)
            let finalOffset = offsetNearZero >= 0 ? offsetNearZero : (offsetNearZero + barInterval)
            
            return BeatGridEstimate(
                beat1OffsetSec: finalOffset,
                refinedBPM: bestBPM
            )
        } catch {
            return nil
        }
    }
    
    /// Legacy wrapper returning only the Beat 1 phase timestamp.
    public nonisolated func detectCandidateBeat1(in fileURL: URL, danceType: DanceType, nominalBPM: Double) -> TimeInterval {
        detectBeatGrid(in: fileURL, danceType: danceType, nominalBPM: nominalBPM)?.beat1OffsetSec ?? 0.0
    }
    
    /// Shifts an existing Beat 1 anchor by a number of musical beats (e.g. +1 or -1 beat)
    public nonisolated func shiftPhase(currentBeat1: TimeInterval, beatShift: Int, bpm: Double) -> TimeInterval {
        guard bpm > 0 else { return currentBeat1 }
        let beatDuration = 60.0 / bpm
        let newBeat1 = currentBeat1 + (Double(beatShift) * beatDuration)
        return max(0.0, newBeat1)
    }
}
