//
//  PlayerTimelineView.swift
//  DancePlayer
//
//  Playback scrubber, timed-window end grip, timing readouts and speed control.
//

import SwiftUI

struct PlayerTimelineView: View {
    @Binding var isScrubbing: Bool
    @Binding var scrubTime: TimeInterval
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    @Bindable private var settingsStore = SettingsStore.shared
    
    private enum ScrubDragMode { case scrub, playtimeEnd }
    @State private var scrubDragMode: ScrubDragMode? = nil
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let totalDuration = max(1.0, engine.duration)
                let effectiveTime = isScrubbing ? scrubTime : engine.currentTime
                let progress = min(1.0, max(0.0, effectiveTime / totalDuration))
                
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(white: 0.2))
                        .frame(height: 8)
                    
                    if engine.wdsfTimedMode {
                        let cueStartPct = engine.cueStartSec / totalDuration
                        let targetEndSec = min(engine.duration, engine.cueStartSec + engine.targetPlaytimeSec)
                        let cueEndPct = targetEndSec / totalDuration
                        let windowWidth = max(0.0, (cueEndPct - cueStartPct) * width)
                        
                        Capsule()
                            .fill(Color.yellow.opacity(0.25))
                            .frame(width: windowWidth, height: 8)
                            .offset(x: cueStartPct * width)
                    }
                    
                    Capsule()
                        .fill(LinearGradient(colors: [accent.opacity(0.65), accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * progress, height: 8)
                        .shadow(color: accent.opacity(0.7), radius: 6)
                    
                    if engine.wdsfTimedMode && engine.duration > 0 {
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(Color.yellow)
                            .frame(width: 7, height: 18)
                            .overlay(
                                RoundedRectangle(cornerRadius: 2.5)
                                    .stroke(Color.black.opacity(0.35), lineWidth: 1)
                            )
                            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                            .offset(x: playtimeEndX(forWidth: width, totalDuration: totalDuration) - 7)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    
                    if engine.duration > 0 {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .overlay(
                                Circle().stroke(accent, lineWidth: 2)
                            )
                            .shadow(color: accent.opacity(0.9), radius: 7)
                            .offset(x: playheadX(forWidth: width, totalDuration: totalDuration) - 7)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    
                    if let tappedBeat1s = queue.currentEntry?.track?.tappedBeat1s {
                        ForEach(tappedBeat1s, id: \.self) { beat1Time in
                            let beat1Pct = max(0.0, min(1.0, beat1Time / totalDuration))
                            let xPos = max(1.0, min(width - 1.0, beat1Pct * width))
                            
                            Rectangle()
                                .fill(Color.white.opacity(0.7))
                                .frame(width: 2, height: 12)
                                .position(x: xPos, y: geometry.size.height / 2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if scrubDragMode == nil {
                                let playhead = playheadX(forWidth: width, totalDuration: totalDuration)
                                let windowEnd = playtimeEndX(forWidth: width, totalDuration: totalDuration)
                                
                                if abs(value.startLocation.x - playhead) <= 16 {
                                    scrubDragMode = .scrub
                                } else if engine.wdsfTimedMode && abs(value.startLocation.x - windowEnd) <= 22 {
                                    scrubDragMode = .playtimeEnd
                                } else {
                                    scrubDragMode = .scrub
                                }
                            }
                            
                            if scrubDragMode == .playtimeEnd {
                                setPlaytimeEnd(atX: value.location.x, width: width)
                            } else {
                                isScrubbing = true
                                let pct = max(0.0, min(1.0, value.location.x / width))
                                scrubTime = pct * totalDuration
                            }
                        }
                        .onEnded { value in
                            if scrubDragMode == .playtimeEnd {
                                setPlaytimeEnd(atX: value.location.x, width: width)
                            } else {
                                let pct = max(0.0, min(1.0, value.location.x / width))
                                engine.seek(to: pct * totalDuration)
                                isScrubbing = false
                            }
                            scrubDragMode = nil
                        }
                )
            }
            .frame(height: 32)
            
            HStack(spacing: 6) {
                progressStatCell(
                    title: "Playtime",
                    value: formatPlaybackTime(engine.performedPlaytimeSec),
                    tint: .white,
                    valueHelp: "Sum of all played parts of this dance; cue starts, seeks and pauses are not counted"
                )
                
                progressStatCell(
                    title: "Song length",
                    value: formatPlaybackTime(engine.duration),
                    tint: .white.opacity(0.85),
                    valueHelp: engine.wdsfTimedMode
                        ? "Full length of the song. The dancers play at most \(formatPlaybackTime(engine.targetPlaytimeSec)) per run"
                        : "Full length of the song",
                    alignment: .center
                )
                
                let chosenEndTime = engine.cueStartSec + engine.targetPlaytimeSec
                progressStatCell(
                    title: "End time",
                    value: formatPlaybackTime(chosenEndTime),
                    tint: chosenEndTime > engine.duration + 0.5 && engine.duration > 0 ? .orange : .yellow,
                    valueHelp: chosenEndTime > engine.duration + 0.5 && engine.duration > 0
                        ? "Chosen end is beyond the song; playback stops at the song end"
                        : "Chosen end position in the song",
                    showsExtendButton: engine.wdsfTimedMode,
                    alignment: .trailing
                )
            }
            
            tempoControl
                .padding(.top, 2)
        }
        .padding(12)
        .playerDetailBubble()
    }
    
    private func progressStatCell(
        title: String,
        value: String,
        tint: Color,
        valueHelp: String,
        showsExtendButton: Bool = false,
        alignment: HorizontalAlignment = .leading
    ) -> some View {
        HStack(spacing: 6) {
            if alignment != .leading { Spacer(minLength: 0) }
            
            VStack(alignment: alignment, spacing: 1) {
                Text(title)
                    .font(playerFont(11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                Text(value)
                    .font(playerFont(15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            
            if alignment != .trailing { Spacer(minLength: 0) }
            
            if showsExtendButton {
                Button(action: {
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.6)) {
                        engine.addPlaytime(seconds: 5)
                        settingsStore.settings.targetPlaytimeSec = engine.targetPlaytimeSec
                    }
                }) {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.yellow)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.yellow.opacity(0.15)))
                        .overlay(Circle().stroke(Color.yellow.opacity(0.4), lineWidth: 0.75))
                }
                .buttonStyle(.plain)
                .help("Add 5 seconds to the chosen end time")
                .accessibilityLabel("Add five seconds")
            }
        }
        .frame(maxWidth: .infinity)
        .help(valueHelp)
    }
    
    private var tempoControl: some View {
        let adjustedMPM = (queue.currentEntry?.track?.mpm ?? 0) * (1.0 + (engine.playbackSpeedPct / 100.0))
        
        return HStack(spacing: 6) {
            Image(systemName: "gauge.with.needle")
                .font(playerFont(11, weight: .semibold))
                .foregroundColor(.secondary)
            
            Text("Speed")
                .font(playerFont(11))
                .foregroundColor(.secondary)
            
            Slider(
                value: Binding(
                    get: { engine.playbackSpeedPct },
                    set: { engine.setSpeed(percentage: $0) }
                ),
                in: -30.0...30.0,
                step: 1.0
            )
            .tint(accent)
            .controlSize(.small)
            .frame(minWidth: 70)
            
            Text(String(format: "%.1f", adjustedMPM))
                .font(playerFont(11, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(.white)
                .frame(minWidth: 34, alignment: .trailing)
            
            Text("\(engine.playbackSpeedPct >= 0 ? "+" : "")\(Int(engine.playbackSpeedPct))%")
                .font(playerFont(11))
                .monospacedDigit()
                .foregroundColor(engine.playbackSpeedPct == 0 ? .secondary : accent)
                .frame(minWidth: 32, alignment: .trailing)
        }
    }
    
    private func playtimeEndX(forWidth width: CGFloat, totalDuration: Double) -> CGFloat {
        guard width > 0, totalDuration > 0, engine.duration > 0 else { return -1000 }
        let end = min(engine.duration, engine.cueStartSec + engine.targetPlaytimeSec)
        let raw = CGFloat(end / totalDuration) * width
        return min(width, max(7, raw))
    }
    
    private func playheadX(forWidth width: CGFloat, totalDuration: Double) -> CGFloat {
        guard width > 0, totalDuration > 0 else { return 0 }
        let time = isScrubbing ? scrubTime : engine.currentTime
        let clamped = min(totalDuration, max(0, time))
        return min(width - 7, max(7, CGFloat(clamped / totalDuration) * width))
    }
    
    private func setPlaytimeEnd(atX x: CGFloat, width: CGFloat) {
        guard width > 0, engine.duration > 0 else { return }
        let endTime = max(0.0, min(engine.duration, Double(x / width) * engine.duration))
        let requested = endTime - engine.cueStartSec
        let upperBound = max(10.0, min(300.0, engine.duration - engine.cueStartSec))
        let clamped = min(upperBound, max(10.0, requested)).rounded()
        
        if abs(engine.targetPlaytimeSec - clamped) > 0.05 {
            engine.targetPlaytimeSec = clamped
        }
        if abs(settingsStore.settings.targetPlaytimeSec - clamped) > 0.05 {
            settingsStore.settings.targetPlaytimeSec = clamped
        }
    }
}
