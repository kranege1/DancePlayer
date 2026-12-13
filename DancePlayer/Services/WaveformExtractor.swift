//
//  WaveformExtractor.swift
//  DancePlayer
//
//  Extracts normalized waveform peak samples from audio files using AVFoundation & Accelerate vDSP.
//  Uses logarithmic / dB dynamic scaling for optimal rhythm peak contrast.
//

import Foundation
import AVFoundation
import Accelerate

public actor WaveformExtractor {
    public static let shared = WaveformExtractor()
    
    // In-memory cache keyed by track ID
    private var cache: [UUID: [Float]] = [:]
    
    public init() {}
    
    /// Returns cached peaks or extracts normalized rhythm & bass peak values (0.0...1.0)
    public func getWaveformPeaks(for trackID: UUID, fileURL: URL, samplesPerSecond: Double = 25.0) async -> [Float] {
        let peaks = await Task.detached(priority: .userInitiated) {
            Self.extractPeaks(from: fileURL, samplesPerSecond: samplesPerSecond)
        }.value
        
        cache[trackID] = peaks
        return peaks
    }
    
    /// Synchronously extracts peak values from an audio file and maps them with a rhythm & bass emphasis
    private static func extractPeaks(from url: URL, samplesPerSecond: Double) -> [Float] {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        do {
            let file = try AVAudioFile(forReading: url)
            let totalFrames = file.length
            guard totalFrames > 0 else { return [] }
            
            let sampleRate = file.processingFormat.sampleRate
            let durationSeconds = Double(totalFrames) / max(1.0, sampleRate)
            let sampleCount = max(100, Int(durationSeconds * samplesPerSecond))
            
            let frameStep = max(1, totalFrames / Int64(sampleCount))
            let readChunkSize = AVAudioFrameCount(min(4096, Int(frameStep)))
            
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: readChunkSize) else {
                return []
            }
            
            let channelCount = Int(file.processingFormat.channelCount)
            
            var rawPeaks = [Float]()
            rawPeaks.reserveCapacity(sampleCount)
            
            // RC Low-pass filter coefficient focused on bass/drums (cutoff ~ 180 Hz)
            // RC = 1 / (2 * pi * f_c), alpha = dt / (RC + dt)
            let cutoffHz: Double = 180.0
            let dt = 1.0 / max(1.0, sampleRate)
            let rc = 1.0 / (2.0 * .pi * cutoffHz)
            let alpha = Float(dt / (rc + dt))
            
            for i in 0..<sampleCount {
                let targetFrame = Int64(i) * frameStep
                file.framePosition = min(max(0, targetFrame), max(0, totalFrames - Int64(readChunkSize)))
                
                buffer.frameLength = 0
                do {
                    try file.read(into: buffer, frameCount: readChunkSize)
                } catch {
                    rawPeaks.append(0.0)
                    continue
                }
                
                guard let floatData = buffer.floatChannelData, buffer.frameLength > 0 else {
                    rawPeaks.append(0.0)
                    continue
                }
                
                var maxRhythmScore: Float = 0.0
                let frames = Int(buffer.frameLength)
                
                for ch in 0..<channelCount {
                    let samples = floatData[ch]
                    
                    // 1) Measure bass energy by running single-pole low pass filter over chunk
                    var filteredSample: Float = 0.0
                    var maxBassMagnitude: Float = 0.0
                    
                    for f in 0..<frames {
                        let s = samples[f]
                        filteredSample += alpha * (s - filteredSample)
                        let absBass = abs(filteredSample)
                        if absBass > maxBassMagnitude {
                            maxBassMagnitude = absBass
                        }
                    }
                    
                    // 2) Measure wideband peak
                    var wideMax: Float = 0.0
                    vDSP_maxmgv(samples, 1, &wideMax, vDSP_Length(frames))
                    
                    // 3) Weight bass/drums strongly (75% bass peak + 25% wideband transient)
                    let rhythmScore = (maxBassMagnitude * 0.75) + (wideMax * 0.25)
                    if rhythmScore > maxRhythmScore {
                        maxRhythmScore = rhythmScore
                    }
                }
                
                rawPeaks.append(maxRhythmScore)
            }
            
            // Normalize peaks and apply exponential / power curve to accentuate peaks vs background music
            var maxOverall: Float = 0.0
            vDSP_maxv(rawPeaks, 1, &maxOverall, vDSP_Length(rawPeaks.count))
            guard maxOverall > 0.0001 else {
                return rawPeaks
            }
            
            // Dynamic thresholding and power expansion (pow 1.8 - 2.0)
            // Emphasizes kick/bass hits and suppresses flat background/mid-high pads
            return rawPeaks.map { rawVal in
                let norm = min(1.0, max(0.0, rawVal / maxOverall))
                // Power curve widens contrast: high beats stay high, steady midrange music stays low
                let expanded = pow(norm, 1.85)
                return Float(expanded)
            }
        } catch {
            debugLog("WaveformExtractor error for \(url.lastPathComponent): \(error)")
            return []
        }
    }
}
