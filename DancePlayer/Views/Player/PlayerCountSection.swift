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
    
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text("Count").playerModuleHeader(fontScale: fontScale)
                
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
                beatsPerBar: queue.currentEntry?.track?.danceType.beatsPerBar ?? 4,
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
                    Button {
                        queue.currentEntry?.track?.removeLastBeat1()
                    } label: {
                        Label("Undo Beat 1 (\(beatCount))", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                
                Text("Tip: Tap any peak in the radar strip to set Beat 1 directly.")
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
        let snappedTap: TimeInterval
        if let localURL = AudioCacheManager.shared.localCacheURL(for: track) {
            snappedTap = TransientSnappingEngine.shared.snapToNearestTransient(in: localURL, tapTime: rawTime)
        } else {
            snappedTap = rawTime
        }
        track.addTappedBeat1(snappedTap)
    }
    
    private func shiftPhaseForward() {
        guard let track = queue.currentEntry?.track else { return }
        track.beat1OffsetSec = DownbeatDetectionService.shared.shiftPhase(
            currentBeat1: track.beat1OffsetSec,
            beatShift: 1,
            bpm: track.bpm
        )
    }
    
    private func shiftPhaseBack() {
        guard let track = queue.currentEntry?.track else { return }
        track.beat1OffsetSec = DownbeatDetectionService.shared.shiftPhase(
            currentBeat1: track.beat1OffsetSec,
            beatShift: -1,
            bpm: track.bpm
        )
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
    
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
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
                    
                    // 1. Beat grid lines (Beat 1 emphasized)
                    if bpm > 20.0 && duration > 0.0 {
                        let beatSec = 60.0 / bpm
                        let startBeatNum = Int(floor((startTime - beat1OffsetSec) / beatSec)) - 1
                        let endBeatNum = Int(ceil((endTime - beat1OffsetSec) / beatSec)) + 1
                        
                        for n in startBeatNum...endBeatNum {
                            let t = beat1OffsetSec + Double(n) * beatSec
                            guard t >= 0.0 && t <= duration else { continue }
                            let x = midX + CGFloat(t - safeTime) * pointsPerSec
                            guard x >= 0 && x <= size.width else { continue }
                            
                            let beatIndex = ((n % beatsPerBar) + beatsPerBar) % beatsPerBar
                            let isBeat1 = (beatIndex == 0)
                            
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: isBeat1 ? 2 : 10))
                            path.addLine(to: CGPoint(x: x, y: isBeat1 ? size.height - 2 : size.height - 10))
                            context.stroke(
                                path,
                                with: .color(isBeat1 ? accentColor.opacity(0.9) : Color.white.opacity(0.14)),
                                lineWidth: isBeat1 ? 1.75 : 1.0
                            )
                        }
                    }
                    
                    // 2. Peak-focused transients (quiet floor suppressed so hits pop)
                    if !peaks.isEmpty {
                        let startIdx = max(0, Int(floor(startTime * samplesPerSecond)))
                        let endIdx = min(peaks.count - 1, Int(ceil(endTime * samplesPerSecond)))
                        if startIdx <= endIdx {
                            for idx in startIdx...endIdx {
                                let raw = max(0.0, Double(peaks[idx]))
                                let focused = pow(raw, 2.3)
                                guard focused > 0.06 else { continue }
                                
                                let t = Double(idx) / samplesPerSecond
                                let x = midX + CGFloat(t - safeTime) * pointsPerSec
                                guard x >= 2 && x <= size.width - 2 else { continue }
                                
                                let barH = max(4.0, CGFloat(focused) * (size.height - 10))
                                let rect = CGRect(
                                    x: x - 1.0,
                                    y: midY - barH / 2.0,
                                    width: 2.0,
                                    height: barH
                                )
                                let isStrong = focused > 0.45
                                context.fill(
                                    Path(roundedRect: rect, cornerRadius: 1.0),
                                    with: .color(isStrong ? accentColor.opacity(0.9) : Color.white.opacity(0.45))
                                )
                            }
                        }
                    }
                    
                    // 3. Center playhead
                    var head = Path()
                    head.move(to: CGPoint(x: midX, y: 0))
                    head.addLine(to: CGPoint(x: midX, y: size.height))
                    context.stroke(head, with: .color(Color.white.opacity(0.55)), lineWidth: 1.25)
                }
                
                if peaks.isEmpty {
                    Text("No peaks loaded")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        guard duration > 0 else { return }
                        let deltaX = value.location.x - midX
                        let rawTime = min(duration, max(0.0, safeTime + Double(deltaX / pointsPerSec)))
                        onTapBeat1(rawTime)
                    }
            )
        }
        .frame(height: 52)
        .help("Tap any peak to set Beat 1 immediately")
        .accessibilityLabel("Beat radar — tap a peak to set Beat 1")
    }
}
