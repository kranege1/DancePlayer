//
//  PlayerCountSection.swift
//  DancePlayer
//
//  Compact rhythmic counting card: accented click mode switch, Beat Pills,
//  a minimal peak-focused Beat Radar to tap Beat 1 directly, and one overflow
//  popover for volume, mix and phase nudging.
//

import SwiftUI

struct PlayerCountSection: View {
    let peaks: [Float]
    let currentTime: TimeInterval
    let isDancerCountAvailable: Bool
    let isCompact: Bool
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    @Bindable private var counter = RhythmicCountingService.shared
    @Bindable private var settingsStore = SettingsStore.shared
    
    @State private var showOptionsPopover = false
    @State private var isAutoDetecting = false
    
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text("Count").playerModuleHeader(fontScale: fontScale)
                
                if let track = queue.currentEntry?.track, track.mpm > 0 {
                    Text(String(format: "%.1f MPM", track.mpm))
                        .font(.system(size: 11 * fontScale, design: .rounded).monospacedDigit())
                        .foregroundColor(.secondary)
                }
                
                if !isDancerCountAvailable {
                    Text("Standard & Latin only")
                        .font(.system(size: 11 * fontScale))
                        .foregroundColor(.secondary)
                }
                
                Spacer(minLength: 8)
                
                countModeSelector
                
                Button {
                    showOptionsPopover.toggle()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: isCompact ? 34 : 30, height: isCompact ? 32 : 28)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlowButtonStyle(tint: accent, isActive: showOptionsPopover))
                .help("Click volume, music ducking & downbeat alignment")
                .accessibilityLabel("Count options")
                .popover(isPresented: $showOptionsPopover) {
                    countOptionsPopover
                        .presentationCompactAdaptation(.popover)
                }
            }
            
            BeatPillView(
                tokens: counter.tokens,
                beatLengths: counter.beatLengths,
                activeIndex: counter.activeTokenIndex,
                focusIndices: counter.focusIndices,
                accentColor: accent,
                isLarge: !isCompact
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            
            BeatRadarView(
                peaks: peaks,
                currentTime: currentTime,
                duration: engine.duration,
                accentColor: accent,
                beat1OffsetSec: queue.currentEntry?.track?.beat1Anchor(near: currentTime) ?? 0.0,
                bpm: queue.currentEntry?.track?.bpm ?? 0.0,
                beatsPerBar: (queue.currentEntry?.track?.danceType ?? .other).countingPhraseBeats,
                onTapBeat1: { rawTime in
                    setBeat1(at: rawTime)
                }
            )
        }
        .padding(12)
        .playerDetailBubble()
        .opacity(isDancerCountAvailable ? 1.0 : 0.45)
        .disabled(!isDancerCountAvailable)
    }
    
    private var countModeSelector: some View {
        GlassSegmentedPicker(
            selection: $settingsStore.settings.audioCountMode,
            options: Array(AudioCountMode.allCases),
            tint: accent,
            isOptionDisabled: { _ in !isDancerCountAvailable }
        ) { mode, isSelected in
            HStack(spacing: 4) {
                Image(systemName: mode.iconName)
                    .font(.system(size: 12, weight: .semibold))
                if !isCompact {
                    Text(mode.displayName)
                        .font(.system(size: 11 * fontScale, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.6))
            .accessibilityLabel(mode.displayName)
        }
        .fixedSize()
        .opacity(isDancerCountAvailable ? 1 : 0.5)
        .help(isDancerCountAvailable ? "Click metronome" : "Standard & Latin only")
    }
    
    private var countOptionsPopover: some View {
        let beatCount = queue.currentEntry?.track?.tappedBeat1s.count ?? 0
        let duckPct = Int(settingsStore.settings.countVoiceBalance * 100)
        
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Click volume")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(settingsStore.settings.audioCountVolume * 100))%")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white)
                }
                Slider(value: $settingsStore.settings.audioCountVolume, in: 0.05...1.0, step: 0.05)
                    .tint(accent)
                    .onChange(of: settingsStore.settings.audioCountVolume) { _, newVol in
                        engine.volume = Float(newVol)
                    }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Lower music for click")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(duckPct)%")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Slider(value: $settingsStore.settings.countVoiceBalance, in: 0.0...1.0, step: 0.02)
                    .tint(accent)
                    .onChange(of: settingsStore.settings.countVoiceBalance) { _, newBal in
                        engine.musicVolumeMultiplier = PlayerSettings.musicMixGain(for: newBal)
                    }
            }
            
            Divider()
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Downbeat alignment")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                
                HStack(spacing: 8) {
                    Button(action: shiftPhaseBack) {
                        Label("−1 Beat", systemImage: "backward.frame")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: shiftPhaseForward) {
                        Label("+1 Beat", systemImage: "forward.frame")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                
                if beatCount > 0 {
                    HStack(spacing: 8) {
                        Button {
                            queue.currentEntry?.track?.removeLastBeat1()
                        } label: {
                            Label("Undo (\(beatCount))", systemImage: "arrow.uturn.backward")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        
                        if beatCount > 1 {
                            Button(role: .destructive) {
                                queue.currentEntry?.track?.tappedBeat1s.removeAll()
                            } label: {
                                Label("Clear", systemImage: "trash")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                
                Button {
                    autoDetectBeat1()
                } label: {
                    Label(isAutoDetecting ? "Analyzing…" : "Auto-Detect Beat 1", systemImage: "wand.and.stars")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isAutoDetecting || queue.currentEntry?.track == nil)
                
                Text("Tip: Click anywhere on the radar strip to set Beat 1 at the center line.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .frame(width: 260)
        .preferredColorScheme(.dark)
    }
    
    // MARK: - Actions
    
    private func setBeat1(at rawTime: TimeInterval) {
        guard let track = queue.currentEntry?.track else { return }
        track.registerBeat1Click(at: rawTime)
    }
    
    private func shiftPhaseForward() {
        queue.currentEntry?.track?.shiftBeat1Phase(by: 1)
    }
    
    private func shiftPhaseBack() {
        queue.currentEntry?.track?.shiftBeat1Phase(by: -1)
    }
    
    private func autoDetectBeat1() {
        guard let track = queue.currentEntry?.track, track.bpm > 20.0 else { return }
        var audioURL: URL? = AudioCacheManager.shared.localCacheURL(for: track)
        if audioURL == nil, let bookmark = track.bookmarkData {
            audioURL = FileAccessService.shared.resolveBookmark(from: bookmark)?.url
        }
        guard let url = audioURL else { return }
        
        isAutoDetecting = true
        let danceType = track.danceType
        let nominalBPM = track.bpm
        Task.detached(priority: .userInitiated) {
            let estimate = DownbeatDetectionService.shared.detectBeatGrid(
                in: url,
                danceType: danceType,
                nominalBPM: nominalBPM
            )
            await MainActor.run {
                isAutoDetecting = false
                if let estimate {
                    track.bpm = estimate.refinedBPM
                    track.setBeat1Phase(at: estimate.beat1OffsetSec)
                }
            }
        }
    }
}

// MARK: - Peak-Focused Beat Radar

/// Compact ±2s strip highlighting sound transients and the Beat 1 grid.
/// Tapping any peak sets Beat 1 at that moment immediately.
private struct BeatRadarView: View {
    let peaks: [Float]
    let currentTime: TimeInterval
    let duration: TimeInterval
    let accentColor: Color
    let beat1OffsetSec: TimeInterval
    let bpm: Double
    let beatsPerBar: Int
    let onTapBeat1: (TimeInterval) -> Void
    
    private let windowSeconds: Double = 4.0
    private let samplesPerSecond: Double = 25.0
    
    /// Fixed per-track reference scale (95th percentile of peaks) so peak heights
    /// never jump or breathe while scrolling across the screen.
    private var fixedPeakScale: Double {
        guard !peaks.isEmpty else { return 1.0 }
        let sorted = peaks.sorted()
        let p95 = Double(sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))])
        return max(0.20, p95)
    }
    
    var body: some View {
        let scale = fixedPeakScale
        GeometryReader { geometry in
            let width = geometry.size.width
            let midX = width / 2.0
            let pointsPerSec = width / CGFloat(windowSeconds)
            let safeTime = max(0.0, currentTime)
            let startTime = safeTime - windowSeconds / 2.0
            let endTime = safeTime + windowSeconds / 2.0
            
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.28))
                
                Canvas { context, size in
                    let midY = size.height / 2.0
                    let beat1LineColor = Color(red: 1.0, green: 0.36, blue: 0.36)
                    
                    // 1. Colored beat regions across the grid (1 = green, 2 = yellow, 3 = cyan, ...)
                    // plus Beat 1 lines so every beat & measure is clearly visible.
                    if bpm > 20.0 && duration > 0.0 {
                        let beatSec = 60.0 / bpm
                        let startBeatNum = Int(floor((startTime - beat1OffsetSec) / beatSec)) - 1
                        let endBeatNum = Int(ceil((endTime - beat1OffsetSec) / beatSec)) + 1
                        
                        for n in startBeatNum...endBeatNum {
                            let beatStart = beat1OffsetSec + Double(n) * beatSec
                            let beatEnd = beatStart + beatSec
                            guard beatEnd >= 0.0 && beatStart <= duration else { continue }
                            
                            let beatIndex = ((n % beatsPerBar) + beatsPerBar) % beatsPerBar
                            let beatNumber = beatIndex + 1
                            let color = colorForBeatNumber(beatNumber)
                            
                            let x1 = max(0.0, midX + CGFloat(beatStart - safeTime) * pointsPerSec)
                            let x2 = min(size.width, midX + CGFloat(beatEnd - safeTime) * pointsPerSec)
                            if x2 > x1 {
                                let rect = CGRect(x: x1, y: 0, width: x2 - x1, height: size.height)
                                context.fill(
                                    Path(rect),
                                    with: .color(color.opacity(beatIndex == 0 ? 0.22 : 0.11))
                                )
                            }
                            
                            let lineX = midX + CGFloat(beatStart - safeTime) * pointsPerSec
                            guard lineX >= 0 && lineX <= size.width else { continue }
                            
                            if beatIndex == 0 {
                                var path = Path()
                                path.move(to: CGPoint(x: lineX, y: 2))
                                path.addLine(to: CGPoint(x: lineX, y: size.height - 2))
                                context.stroke(path, with: .color(beat1LineColor), lineWidth: 1.75)
                            }
                            
                            let numText = Text("\(beatNumber)")
                                .font(.system(size: 9, weight: beatIndex == 0 ? .bold : .medium, design: .rounded))
                                .foregroundColor(.white.opacity(beatIndex == 0 ? 0.90 : 0.45))
                            context.draw(
                                numText,
                                at: CGPoint(x: lineX + 7, y: 7),
                                anchor: .center
                            )
                        }
                    }
                    
                    // 2. Uniform, stable waveform peaks (never change height while scrolling)
                    if !peaks.isEmpty {
                        let startIdx = max(0, Int(floor(startTime * samplesPerSecond)))
                        let endIdx = min(peaks.count - 1, Int(ceil(endTime * samplesPerSecond)))
                        if startIdx <= endIdx {
                            for idx in startIdx...endIdx {
                                let raw = max(0.0, Double(peaks[idx]))
                                let norm = min(1.0, raw / scale)
                                let shaped = pow(norm, 1.3)
                                guard shaped > 0.08 else { continue }
                                
                                let t = Double(idx) / samplesPerSecond
                                let x = midX + CGFloat(t - safeTime) * pointsPerSec
                                guard x >= 2 && x <= size.width - 2 else { continue }
                                
                                let barH = max(4.0, CGFloat(shaped) * (size.height - 8))
                                let rect = CGRect(
                                    x: x - 1.25,
                                    y: midY - barH / 2.0,
                                    width: 2.5,
                                    height: barH
                                )
                                context.fill(
                                    Path(roundedRect: rect, cornerRadius: 1.25),
                                    with: .color(Color.white.opacity(0.45))
                                )
                            }
                        }
                    }
                    
                    // 3. Center zero-line (current playback position)
                    var head = Path()
                    head.move(to: CGPoint(x: midX, y: 0))
                    head.addLine(to: CGPoint(x: midX, y: size.height))
                    context.stroke(head, with: .color(Color.white.opacity(0.65)), lineWidth: 1.5)
                }
                
                if peaks.isEmpty {
                    Text("No peaks loaded")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { _ in
                        guard duration > 0 else { return }
                        // Always anchor Beat 1 to the center zero-line regardless of click x.
                        onTapBeat1(safeTime)
                    }
            )
            .overlay(alignment: .bottomTrailing) {
                Text("Click → Beat 1 at center")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .allowsHitTesting(false)
            }
        }
        .frame(height: 52)
        .help("Click anywhere on the strip to set Beat 1 at the center line")
        .accessibilityLabel("Beat radar — click to set Beat 1 at the center line")
    }
    
    private func colorForBeatNumber(_ beat: Int) -> Color {
        switch beat {
        case 1: return Color(red: 0.18, green: 0.80, blue: 0.42) // Green
        case 2: return Color(red: 0.98, green: 0.80, blue: 0.18) // Yellow
        case 3: return Color(red: 0.15, green: 0.78, blue: 0.95) // Cyan
        case 4: return Color(red: 0.68, green: 0.42, blue: 0.98) // Violet
        case 5: return Color(red: 0.98, green: 0.52, blue: 0.18) // Orange
        case 6: return Color(red: 0.95, green: 0.30, blue: 0.65) // Magenta
        default: return Color.white.opacity(0.35)
        }
    }
}
