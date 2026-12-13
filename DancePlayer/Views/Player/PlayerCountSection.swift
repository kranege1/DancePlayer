//
//  PlayerCountSection.swift
//  DancePlayer
//
//  Rhythmic beat counting panel with audio mode switcher, mixer/calibration
//  popovers and Tap Beat 1.
//

import SwiftUI

struct PlayerCountSection: View {
    let isDancerCountAvailable: Bool
    let isCompact: Bool
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    @Bindable private var counter = RhythmicCountingService.shared
    @Bindable private var settingsStore = SettingsStore.shared
    
    @State private var showCountMixer = false
    @State private var showBeatCalibration = false
    
    var body: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("Count").playerModuleHeader(fontScale: fontScale)
                    
                    if !isDancerCountAvailable {
                        Text("Standard & Latin only")
                            .font(.system(size: 11 * fontScale))
                            .foregroundColor(.secondary)
                    }
                    
                    countModeSelector
                    Spacer(minLength: 8)
                    countToolButtons
                }
                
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
                    }
                    
                    countToolButtons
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
            .padding(.vertical, 6)
        }
        .padding(12)
        .playerDetailBubble()
        .opacity(isDancerCountAvailable ? 1.0 : 0.45)
        .disabled(!isDancerCountAvailable)
    }
    
    private var countModeSelector: some View {
        HStack(spacing: 2) {
            ForEach(AudioCountMode.allCases) { mode in
                let isSelected = (settingsStore.settings.audioCountMode == mode) && isDancerCountAvailable
                Button(action: {
                    guard isDancerCountAvailable else { return }
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                        settingsStore.settings.audioCountMode = mode
                    }
                }) {
                    Image(systemName: mode.iconName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(isSelected ? .white : .white.opacity(0.55))
                        .frame(width: isCompact ? 36 : 32, height: isCompact ? 28 : 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? accent : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isDancerCountAvailable)
                .help(isDancerCountAvailable ? mode.displayName : "Standard & Latin only")
                .accessibilityLabel(mode.displayName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.28))
        )
    }
    
    private func countToolButton(
        systemName: String,
        help: String,
        isActive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(isActive ? accent : .white.opacity(0.75))
                .frame(width: isCompact ? 36 : 30, height: isCompact ? 32 : 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isActive ? accent.opacity(0.18) : Color.white.opacity(0.06))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
    
    @ViewBuilder
    private var countToolButtons: some View {
        let beatCount = queue.currentEntry?.track?.tappedBeat1s.count ?? 0
        
        HStack(spacing: 6) {
            countToolButton(
                systemName: "slider.horizontal.3",
                help: "Counting mixer, volume & latency",
                isActive: showCountMixer
            ) {
                showCountMixer.toggle()
            }
            .popover(isPresented: $showCountMixer) {
                countMixerPopover
                    .presentationCompactAdaptation(.popover)
            }
            
            countToolButton(
                systemName: "metronome",
                help: "Shift downbeat phase or undo tapped Beat 1",
                isActive: showBeatCalibration
            ) {
                showBeatCalibration.toggle()
            }
            .popover(isPresented: $showBeatCalibration) {
                beatCalibrationPopover
                    .presentationCompactAdaptation(.popover)
            }
            
            if isCompact {
                Spacer(minLength: 8)
            }
            
            Button(action: tapBeat1) {
                Label(beatCount > 1 ? "Beat 1 (\(beatCount))" : "Tap Beat 1", systemImage: "scope")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: isCompact ? 32 : 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(accent)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Tap on beat 1 to snap downbeat and calculate precise tempo from multiple points")
        }
    }
    
    private var countMixerPopover: some View {
        let bal = settingsStore.settings.countVoiceBalance
        let songPct = Int((1.0 - bal) * 100)
        let voicePct = Int(bal * 100)
        
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Mixer")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Music \(songPct)% • Voice \(voicePct)%")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .font(.caption2)
                        .foregroundColor(bal <= 0.5 ? accent : .secondary)
                    
                    Slider(value: $settingsStore.settings.countVoiceBalance, in: 0.0...1.0, step: 0.02)
                        .tint(accent)
                        .onChange(of: settingsStore.settings.countVoiceBalance) { _, newBal in
                            engine.musicVolumeMultiplier = PlayerSettings.musicMixGain(for: newBal)
                        }
                    
                    Image(systemName: "waveform.and.mic")
                        .font(.caption2)
                        .foregroundColor(bal >= 0.5 ? accent : .secondary)
                }
            }
            
            Divider()
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Master volume")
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
                    Text("Tap latency")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(settingsStore.settings.tapLatencyMs)) ms")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.white)
                }
                Slider(value: $settingsStore.settings.tapLatencyMs, in: 0...150, step: 5)
                    .tint(accent)
            }
        }
        .padding(14)
        .frame(width: 260)
        .preferredColorScheme(.dark)
    }
    
    private var beatCalibrationPopover: some View {
        let beatCount = queue.currentEntry?.track?.tappedBeat1s.count ?? 0
        
        return VStack(alignment: .leading, spacing: 12) {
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
                Divider()
                
                Button {
                    queue.currentEntry?.track?.removeLastBeat1()
                } label: {
                    Label("Undo last Beat 1 (\(beatCount))", systemImage: "arrow.uturn.backward")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(width: 230)
        .preferredColorScheme(.dark)
    }
    
    // MARK: - Actions
    
    private func tapBeat1() {
        guard let track = queue.currentEntry?.track else { return }
        
        let rawTap = engine.currentTime
        let snappedTap: TimeInterval
        if let localURL = AudioCacheManager.shared.localCacheURL(for: track) {
            snappedTap = TransientSnappingEngine.shared.snapToNearestTransient(in: localURL, tapTime: rawTap)
        } else {
            snappedTap = rawTap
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
