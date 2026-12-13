//
//  DownbeatDetectionService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Native DSP-based automatic Beat 1 (Downbeat) analyzer using Apple Accelerate (vDSP).
//

import Foundation
import AVFoundation
import Accelerate

public nonisolated final class DownbeatDetectionService: Sendable {
    public nonisolated static let shared = DownbeatDetectionService()
    
    public nonisolated init() {}
    
    /// Analyzes the initial bars of an audio file to estimate the candidate Beat 1 (Downbeat) phase
    /// - Parameters:
    ///   - fileURL: Audio file URL
    ///   - danceType: Target dance style with known beats per bar
    ///   - nominalBPM: Estimated or tagged BPM
    /// - Returns: Candidate Beat 1 timestamp (seconds)
    public nonisolated func detectCandidateBeat1(in fileURL: URL, danceType: DanceType, nominalBPM: Double) -> TimeInterval {
        guard nominalBPM > 40.0 else { return 0.0 }
        
        let beatsPerBar = danceType.beatsPerBar
        let barInterval = (Double(beatsPerBar) * 60.0) / nominalBPM
        guard barInterval > 0.2 else { return 0.0 }
        
        let didAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }
        
        do {
            let file = try AVAudioFile(forReading: fileURL)
            let sampleRate = file.processingFormat.sampleRate
            
            // Analyze the first 20 seconds of the track
            let analysisDuration: TimeInterval = min(20.0, Double(file.length) / sampleRate)
            let totalFrames = AVAudioFrameCount(analysisDuration * sampleRate)
            guard totalFrames > 1024, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: totalFrames) else {
                return 0.0
            }
            
            try file.read(into: buffer, frameCount: totalFrames)
            guard let floatData = buffer.floatChannelData else { return 0.0 }
            
            let frameCount = Int(buffer.frameLength)
            var monoSamples = [Float](repeating: 0.0, count: frameCount)
            let channelCount = Int(file.processingFormat.channelCount)
            let invChannels = 1.0 / Float(max(1, channelCount))
            
            // Downmix channels to mono
            for ch in 0..<channelCount {
                let channelData = floatData[ch]
                for f in 0..<frameCount {
                    monoSamples[f] += channelData[f] * invChannels
                }
            }
            
            // Run sub-180Hz low-pass filter to isolate bass and kick drum downbeats
            let cutoffHz: Double = 180.0
            let dt = 1.0 / max(1.0, sampleRate)
            let rc = 1.0 / (2.0 * .pi * cutoffHz)
            let alpha = Float(dt / (rc + dt))
            
            var bassEnergy = [Float](repeating: 0.0, count: frameCount)
            var filteredSample: Float = 0.0
            for f in 0..<frameCount {
                let s = monoSamples[f]
                filteredSample += alpha * (s - filteredSample)
                // Combine bass energy (70%) with wideband transient (30%)
                let combined = (abs(filteredSample) * 0.70) + (abs(s) * 0.30)
                bassEnergy[f] = combined * combined
            }
            
            // Step through candidate phases phi within [0, barInterval) in 15ms steps
            let stepSec: TimeInterval = 0.015
            var bestPhase: TimeInterval = 0.0
            var maxCumulativeScore: Float = -1.0
            
            let candidateCount = Int(barInterval / stepSec)
            let testBars = min(10, Int(analysisDuration / barInterval) - 1)
            guard testBars > 1 else { return 0.0 }
            
            for i in 0..<candidateCount {
                let phase = Double(i) * stepSec
                var score: Float = 0.0
                
                for bar in 0..<testBars {
                    let targetTime = phase + (Double(bar) * barInterval)
                    let centerFrame = Int(targetTime * sampleRate)
                    
                    // Sample localized window around target time (±25ms)
                    let halfWindow = Int(0.025 * sampleRate)
                    let start = max(0, centerFrame - halfWindow)
                    let end = min(frameCount - 1, centerFrame + halfWindow)
                    
                    if start < end {
                        var peak: Float = 0.0
                        vDSP_maxv(Array(bassEnergy[start...end]), 1, &peak, vDSP_Length(end - start))
                        score += peak
                    }
                }
                
                if score > maxCumulativeScore {
                    maxCumulativeScore = score
                    bestPhase = phase
                }
            }
            
            // Snap the best phase to nearest transient peak
            let snapped = TransientSnappingEngine.shared.snapToNearestTransient(in: fileURL, tapTime: bestPhase, windowSec: 0.05)
            return snapped
        } catch {
            return 0.0
        }
    }
    
    /// Shifts an existing Beat 1 anchor by a number of musical beats (e.g. +1 or -1 beat)
    public nonisolated func shiftPhase(currentBeat1: TimeInterval, beatShift: Int, bpm: Double) -> TimeInterval {
        guard bpm > 0 else { return currentBeat1 }
        let beatDuration = 60.0 / bpm
        let newBeat1 = currentBeat1 + (Double(beatShift) * beatDuration)
        return max(0.0, newBeat1)
    }
}
