//
//  BarGridSolver.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Deterministic Bar Grid calculation and Ordinary Least Squares (OLS) regression solver.
//

import Foundation

public struct BarGridInfo: Sendable {
    public let activeBarIndex: Int
    public let activeBeatIndex: Int // 0-indexed (e.g. 0, 1, 2, 3)
    public let beatFraction: Double // 0.0 to 1.0 progress through current beat
    public let currentBarStartTime: TimeInterval
    public let nextBarStartTime: TimeInterval
}

public final class BarGridSolver: Sendable {
    public static let shared = BarGridSolver()
    
    public init() {}
    
    /// Solves for zero-phase t0 and barInterval using Ordinary Least Squares linear regression across multiple tapped Beat 1 anchors
    /// - Parameters:
    ///   - anchors: Array of tapped timestamps (seconds)
    ///   - estimatedBarInterval: Nominal bar interval from BPM
    /// - Returns: Tuple of (t0, refinedBarInterval)
    public func solveLinearGrid(anchors: [TimeInterval], estimatedBarInterval: TimeInterval) -> (t0: TimeInterval, barInterval: TimeInterval)? {
        guard anchors.count >= 2, estimatedBarInterval > 0.1 else {
            return nil
        }
        
        let sorted = anchors.sorted()
        let first = sorted[0]
        
        // Estimate bar indices (k_i) relative to the first tap
        var kIndices: [Double] = []
        for t in sorted {
            let delta = t - first
            let k = round(delta / estimatedBarInterval)
            kIndices.append(k)
        }
        
        // Ordinary Least Squares (OLS) to fit t_i = t0 + k_i * T_bar
        let n = Double(sorted.count)
        let sumK = kIndices.reduce(0, +)
        let sumT = sorted.reduce(0, +)
        let sumK2 = kIndices.map { $0 * $0 }.reduce(0, +)
        let sumKT = zip(kIndices, sorted).map { $0 * $1 }.reduce(0, +)
        
        let denominator = (n * sumK2) - (sumK * sumK)
        guard abs(denominator) > 1e-6 else {
            return (sorted[0], estimatedBarInterval)
        }
        
        let refinedBarInterval = ((n * sumKT) - (sumK * sumT)) / denominator
        let t0 = (sumT - (refinedBarInterval * sumK)) / n
        
        return (t0, max(0.2, refinedBarInterval))
    }
    
    /// Computes the exact musical bar and beat position at time t
    public func computeGridInfo(
        at time: TimeInterval,
        t0: TimeInterval,
        barInterval: TimeInterval,
        beatsPerBar: Int
    ) -> BarGridInfo {
        guard barInterval > 0.01, beatsPerBar > 0 else {
            return BarGridInfo(activeBarIndex: 0, activeBeatIndex: 0, beatFraction: 0, currentBarStartTime: 0, nextBarStartTime: 1)
        }
        
        let deltaFromT0 = time - t0
        let barPositionFloat = deltaFromT0 / barInterval
        let barIndex = Int(floor(barPositionFloat))
        
        let currentBarStart = t0 + (Double(barIndex) * barInterval)
        let nextBarStart = currentBarStart + barInterval
        
        let timeInBar = max(0.0, time - currentBarStart)
        let beatDuration = barInterval / Double(beatsPerBar)
        
        let beatIndex = min(beatsPerBar - 1, max(0, Int(floor(timeInBar / beatDuration))))
        let timeInBeat = timeInBar - (Double(beatIndex) * beatDuration)
        let beatFraction = max(0.0, min(1.0, timeInBeat / beatDuration))
        
        return BarGridInfo(
            activeBarIndex: barIndex,
            activeBeatIndex: beatIndex,
            beatFraction: beatFraction,
            currentBarStartTime: currentBarStart,
            nextBarStartTime: nextBarStart
        )
    }
}
