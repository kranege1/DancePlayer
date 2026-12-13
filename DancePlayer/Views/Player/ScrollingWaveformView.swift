//
//  ScrollingWaveformView.swift
//  DancePlayer
//
//  Smoothly scrolling audio waveform visualizer centered on the current playback head.
//  Uses high-density peak sampling with continuous timeline interpolation and subpixel
//  geometry alignment to ensure ultra-smooth 60/120Hz display refresh without jitter.
//

import SwiftUI

public struct ScrollingWaveformView: View {
    public let peaks: [Float]
    public let currentTime: TimeInterval
    public let duration: TimeInterval
    public let accentColor: Color
    public let beat1OffsetSec: Double
    public let userBeat1Timestamps: [Double]
    public let bpm: Double
    public let beatsPerBar: Int
    public let tokens: [String]
    public let beatLengths: [Double]
    public let onSeek: ((TimeInterval) -> Void)?
    /// Drawing height. Callers can grow this when the player has vertical
    /// room to spare; the waveform scales with it instead of staying at 64 pt.
    public let height: CGFloat
    
    // Timescale: visible window across the screen width (4 seconds)
    private let visibleWindowSeconds: Double = 4.0
    private let barWidth: CGFloat = 3.0
    private let barSpacing: CGFloat = 2.0
    
    public init(
        peaks: [Float],
        currentTime: TimeInterval,
        duration: TimeInterval,
        accentColor: Color,
        beat1OffsetSec: Double = 0.0,
        userBeat1Timestamps: [Double] = [],
        bpm: Double = 0.0,
        beatsPerBar: Int = 4,
        tokens: [String] = [],
        beatLengths: [Double] = [],
        onSeek: ((TimeInterval) -> Void)? = nil,
        height: CGFloat = 64
    ) {
        self.peaks = peaks
        self.currentTime = currentTime
        self.duration = duration
        self.accentColor = accentColor
        self.beat1OffsetSec = beat1OffsetSec
        self.userBeat1Timestamps = userBeat1Timestamps
        self.bpm = bpm
        self.beatsPerBar = max(1, beatsPerBar)
        self.tokens = tokens
        self.beatLengths = beatLengths
        self.onSeek = onSeek
        self.height = max(40, height)
    }
    
    public var body: some View {
        GeometryReader { geometry in
            let viewWidth = geometry.size.width
            let viewHeight = geometry.size.height
            let middleX = viewWidth / 2.0
            
            let totalDuration = max(0.1, duration)
            let safeCurrentTime = max(0.0, min(totalDuration, currentTime))
            
            // Pixels per second to map visibleWindowSeconds (4.0s) to viewWidth
            let pointsPerSecond = viewWidth / visibleWindowSeconds
            let totalBars = peaks.count
            
            ZStack {
                // Background container
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(white: 0.07))
                
                // Unified Canvas drawing beat grid, timing bands, and waveform bars in a single render pass
                Canvas { context, size in
                    let halfWindow = visibleWindowSeconds / 2.0
                    let startTime = safeCurrentTime - halfWindow
                    let endTime = safeCurrentTime + halfWindow
                    
                    // 1. Draw Beat Grid Markers & Beat Timing Bands
                    if bpm > 20.0 {
                        let quarterDuration = 60.0 / bpm // duration of 1 full musical beat
                        let cycleBeatTotal = !beatLengths.isEmpty ? beatLengths.reduce(0.0, +) : Double(beatsPerBar)
                        let cycleDuration = max(0.1, cycleBeatTotal * quarterDuration)
                        
                        // Cumulative offsets within one cycle
                        var cumulativeOffsets: [Double] = [0.0]
                        if !beatLengths.isEmpty {
                            var currentSum = 0.0
                            for len in beatLengths {
                                currentSum += len * quarterDuration
                                cumulativeOffsets.append(currentSum)
                            }
                        }
                        
                        // In pedagogical styles (like Cha-Cha 2-3-4-&-1 or Cha-Cha-1-2-3), determine where Beat 1 falls in the cycle
                        // So beat1OffsetSec in audio aligns exactly with Beat 1 ("1") in the waveform timing bands
                        let beat1TokenIndex: Int = {
                            if let idx = tokens.firstIndex(of: "1") {
                                return idx
                            }
                            return 0
                        }()
                        let beat1OffsetInCycle = (beat1TokenIndex < cumulativeOffsets.count) ? cumulativeOffsets[beat1TokenIndex] : 0.0
                        let cycleReferenceTime = beat1OffsetSec - beat1OffsetInCycle
                        
                        // Range of cycles visible on screen
                        let firstCycle = Int(floor((startTime - cycleReferenceTime) / cycleDuration)) - 1
                        let lastCycle = Int(ceil((endTime - cycleReferenceTime) / cycleDuration)) + 1
                        
                        if !beatLengths.isEmpty {
                            // 1a. Colored beat timing background segments scaled proportionally to beat length
                            for cycle in firstCycle...lastCycle {
                                let cycleStart = cycleReferenceTime + (Double(cycle) * cycleDuration)
                                for (idx, length) in beatLengths.enumerated() {
                                    let segStartTime = cycleStart + cumulativeOffsets[idx]
                                    let segDuration = length * quarterDuration
                                    let segEndTime = segStartTime + segDuration
                                    
                                    guard segEndTime >= startTime && segStartTime <= endTime else { continue }
                                    
                                    let durationColor = colorForBeatLength(length)
                                    let segStartX = middleX + CGFloat(segStartTime - safeCurrentTime) * pointsPerSecond
                                    let segWidth = CGFloat(segDuration) * pointsPerSecond
                                    
                                    let rect = CGRect(x: segStartX, y: 0, width: segWidth, height: size.height)
                                    context.fill(Path(rect), with: .color(durationColor.opacity(0.08)))
                                    
                                    // Top subtle colored timing banner with length fraction (e.g. 3/4, 1/2)
                                    let bannerRect = CGRect(x: segStartX, y: 0, width: segWidth, height: 14)
                                    context.fill(Path(bannerRect), with: .color(durationColor.opacity(0.18)))
                                    
                                    let tokenLabel: String = (idx < tokens.count) ? tokens[idx] : formatBeatLength(length)
                                    let text = Text(tokenLabel)
                                        .font(.system(size: 8.5, weight: .black, design: .rounded))
                                        .foregroundColor(durationColor.opacity(0.95))
                                    context.draw(text, at: CGPoint(x: segStartX + (segWidth / 2.0), y: 7), anchor: .center)
                                }
                            }
                            
                            // 1b. Beat grid boundary lines
                            for cycle in firstCycle...lastCycle {
                                let cycleStart = cycleReferenceTime + (Double(cycle) * cycleDuration)
                                for (idx, length) in beatLengths.enumerated() {
                                    let boundaryTime = cycleStart + cumulativeOffsets[idx]
                                    guard boundaryTime >= startTime && boundaryTime <= endTime else { continue }
                                    
                                    let xPos = middleX + CGFloat(boundaryTime - safeCurrentTime) * pointsPerSecond
                                    let isBeat1 = (idx == beat1TokenIndex)
                                    
                                    var path = Path()
                                    path.move(to: CGPoint(x: xPos, y: 0))
                                    path.addLine(to: CGPoint(x: xPos, y: size.height))
                                    
                                    if isBeat1 {
                                        context.stroke(
                                            path,
                                            with: .color(accentColor.opacity(0.85)),
                                            style: StrokeStyle(lineWidth: 2.0)
                                        )
                                    } else {
                                        let lineColor = colorForBeatLength(length)
                                        context.stroke(
                                            path,
                                            with: .color(lineColor.opacity(0.40)),
                                            style: StrokeStyle(lineWidth: 1.0, dash: [4, 3])
                                        )
                                    }
                                }
                            }
                        } else {
                            // Default uniform beats when beatLengths is empty
                            let firstBeatIndex = Int(floor((startTime - beat1OffsetSec) / quarterDuration))
                            let lastBeatIndex = Int(ceil((endTime - beat1OffsetSec) / quarterDuration))
                            for b in firstBeatIndex...lastBeatIndex {
                                let beatTime = beat1OffsetSec + (Double(b) * quarterDuration)
                                guard beatTime >= startTime && beatTime <= endTime else { continue }
                                
                                let xPos = middleX + CGFloat(beatTime - safeCurrentTime) * pointsPerSecond
                                let isBeat1 = ((b % beatsPerBar + beatsPerBar) % beatsPerBar == 0)
                                
                                var path = Path()
                                path.move(to: CGPoint(x: xPos, y: 0))
                                path.addLine(to: CGPoint(x: xPos, y: size.height))
                                
                                if isBeat1 {
                                    context.stroke(
                                        path,
                                        with: .color(accentColor.opacity(0.85)),
                                        style: StrokeStyle(lineWidth: 2.0)
                                    )
                                } else {
                                    context.stroke(
                                        path,
                                        with: .color(Color.white.opacity(0.18)),
                                        style: StrokeStyle(lineWidth: 1.0, dash: [4, 3])
                                    )
                                }
                            }
                        }
                    } else {
                        // Fallback: 1-second subtle time grid ticks when BPM is unknown
                        let firstSecond = ceil(startTime)
                        let lastSecond = floor(endTime)
                        if firstSecond <= lastSecond {
                            for s in stride(from: firstSecond, through: lastSecond, by: 1.0) {
                                let xPos = middleX + CGFloat(s - safeCurrentTime) * pointsPerSecond
                                var path = Path()
                                path.move(to: CGPoint(x: xPos, y: 0))
                                path.addLine(to: CGPoint(x: xPos, y: size.height))
                                context.stroke(
                                    path,
                                    with: .color(Color.white.opacity(0.06)),
                                    style: StrokeStyle(lineWidth: 1, dash: [2, 3])
                                )
                            }
                        }
                    }
                    
                    // 2. Draw Waveform Bars anchored to absolute song time
                    guard totalBars > 0 else { return }
                    
                    let barStep = barWidth + barSpacing
                    let timePerBar = Double(barStep) / pointsPerSecond
                    
                    // Fixed song-time anchor: index of the first bar in song time
                    let firstBarIndex = Int(floor((startTime - 0.0) / timePerBar)) - 1
                    let lastBarIndex = Int(ceil((endTime - 0.0) / timePerBar)) + 1
                    
                    for i in firstBarIndex...lastBarIndex {
                        let barTime = Double(i) * timePerBar
                        guard barTime >= 0.0 && barTime <= totalDuration else { continue }
                        
                        let x = middleX + CGFloat(barTime - safeCurrentTime) * pointsPerSecond
                        guard x >= -barWidth && x <= viewWidth + barWidth else { continue }
                        
                        // Map barTime to peaks array index with linear interpolation
                        let normalizedIndex = (barTime / totalDuration) * Double(totalBars - 1)
                        let lowerIndex = max(0, min(totalBars - 1, Int(floor(normalizedIndex))))
                        let upperIndex = max(0, min(totalBars - 1, Int(ceil(normalizedIndex))))
                        let fraction = Float(normalizedIndex - Double(lowerIndex))
                        
                        let p0 = peaks[lowerIndex]
                        let p1 = peaks[upperIndex]
                        let peakValue = CGFloat(p0 + (p1 - p0) * fraction)
                        
                        let barHeight = max(3.0, peakValue * (size.height - 14.0))
                        let y = (size.height - barHeight) / 2.0
                        
                        let rect = CGRect(
                            x: x - (barWidth / 2.0),
                            y: y,
                            width: barWidth,
                            height: barHeight
                        )
                        let barPath = Path(roundedRect: rect, cornerRadius: 1.5)
                        
                        let isPast = barTime <= safeCurrentTime
                        let barColor = isPast ? accentColor.opacity(0.95) : Color.white.opacity(0.28)
                        
                        context.fill(barPath, with: .color(barColor))
                    }
                    
                    // 3. Draw User Defined Beat 1 Markers (Arrow down indicator + glowing vertical line)
                    for beatTime in userBeat1Timestamps {
                        guard beatTime >= startTime && beatTime <= endTime else { continue }
                        let xPos = middleX + CGFloat(beatTime - safeCurrentTime) * pointsPerSecond
                        
                        // Solid vertical marker line for Beat 1 tap
                        var path = Path()
                        path.move(to: CGPoint(x: xPos, y: 0))
                        path.addLine(to: CGPoint(x: xPos, y: size.height))
                        context.stroke(
                            path,
                            with: .color(Color.yellow),
                            style: StrokeStyle(lineWidth: 2.0)
                        )
                        
                        // Downward arrow shape at top of waveform
                        var arrowPath = Path()
                        let arrowWidth: CGFloat = 10.0
                        let arrowHeight: CGFloat = 8.0
                        arrowPath.move(to: CGPoint(x: xPos - (arrowWidth / 2.0), y: 0))
                        arrowPath.addLine(to: CGPoint(x: xPos + (arrowWidth / 2.0), y: 0))
                        arrowPath.addLine(to: CGPoint(x: xPos, y: arrowHeight))
                        arrowPath.closeSubpath()
                        context.fill(arrowPath, with: .color(Color.yellow))
                        
                        // Small label "1"
                        let text = Text("1")
                            .font(.system(size: 8, weight: .black, design: .rounded))
                            .foregroundColor(.black)
                        context.draw(text, at: CGPoint(x: xPos, y: 3.5), anchor: .center)
                    }
                }
                
                // Center playhead indicator line
                VStack(spacing: 0) {
                    // Top triangle marker
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 8))
                        .foregroundColor(accentColor)
                    
                    Rectangle()
                        .fill(accentColor)
                        .frame(width: 2)
                        .shadow(color: accentColor.opacity(0.8), radius: 3)
                    
                    // Bottom triangle marker
                    Image(systemName: "arrowtriangle.up.fill")
                        .font(.system(size: 8))
                        .foregroundColor(accentColor)
                }
                .position(x: middleX, y: viewHeight / 2.0)
                
                // Overlay border
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard totalDuration > 0, let onSeek = onSeek else { return }
                        // User clicked or dragged relative to the center
                        let deltaX = value.location.x - middleX
                        let timeDelta = Double(deltaX / pointsPerSecond)
                        let newTime = min(totalDuration, max(0.0, safeCurrentTime + timeDelta))
                        onSeek(newTime)
                    }
            )
        }
        .frame(height: height)
        .clipped()
        .cornerRadius(12)
    }
    
    private func formatBeatLength(_ length: Double) -> String {
        if abs(length - 0.75) < 0.05 { return "3/4" }
        if abs(length - 0.5) < 0.05 { return "1/2" }
        if abs(length - 0.25) < 0.05 { return "1/4" }
        if abs(length - 1.0) < 0.05 { return "1" }
        if abs(length - 1.5) < 0.05 { return "1½" }
        if abs(length - 2.0) < 0.05 { return "2" }
        if length.truncatingRemainder(dividingBy: 1.0) == 0 {
            return "\(Int(length))"
        }
        return String(format: "%.1f", length)
    }
    
    private func colorForBeatLength(_ length: Double) -> Color {
        if abs(length - 0.75) < 0.05 {
            // 3/4 beat: Gold / Amber
            return Color(red: 1.0, green: 0.78, blue: 0.2)
        } else if abs(length - 0.5) < 0.05 {
            // 1/2 beat: Cyan / Sky Blue
            return Color(red: 0.25, green: 0.85, blue: 1.0)
        } else if abs(length - 0.25) < 0.05 {
            // 1/4 beat: Neon Green / Mint
            return Color(red: 0.35, green: 0.95, blue: 0.6)
        } else if abs(length - 2.0) < 0.05 {
            // 2 beats (Slow): Warm Coral / Orange
            return Color(red: 1.0, green: 0.5, blue: 0.3)
        } else {
            // 1 beat: Electric Blue / Crisp White
            return Color(red: 0.85, green: 0.9, blue: 1.0)
        }
    }
}
