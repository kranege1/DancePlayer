//
//  PlayerBreakAndQueueViews.swift
//  DancePlayer
//
//  Live break countdown banner, inter-track break controls, and the Up Next
//  queue strip / sheet / side column.
//

import SwiftUI

struct PlayerBreakBannerView: View {
    let isCompact: Bool
    
    @Bindable private var queue = QueueController.shared
    
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: queue.breakMode.iconName)
                    .font(.title3)
                    .foregroundColor(.yellow)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("ROUND BREAK")
                        .font(.caption2.bold())
                        .foregroundColor(.yellow)
                    
                    if let nextDance = queue.currentBreakNextDance {
                        Text("Next: \(nextDance.rawValue)")
                            .font(.headline)
                            .foregroundColor(.white)
                    } else {
                        Text("Between Tracks")
                            .font(.headline)
                            .foregroundColor(.white)
                    }
                }
                
                Spacer()
                
                Text("\(Int(queue.breakRemainingSec))s")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.yellow)
                    .monospacedDigit()
            }
            
            if isCompact {
                HStack(spacing: 6) {
                    ForEach(BreakMode.allCases) { mode in
                        breakModePillButton(for: mode, isExpanded: true)
                    }
                }
                
                HStack(spacing: 8) {
                    Button(action: { queue.addBreakTime(-5) }) {
                        Text("-5s")
                            .font(.caption.bold())
                            .frame(minWidth: 38, idealHeight: 28)
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: { queue.addBreakTime(10) }) {
                        Text("+10s")
                            .font(.caption.bold())
                            .frame(minWidth: 42, idealHeight: 28)
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: { queue.isBreakPaused.toggle() }) {
                        Image(systemName: queue.isBreakPaused ? "play.fill" : "pause.fill")
                            .font(.caption.bold())
                            .frame(width: 32, height: 28)
                    }
                    .buttonStyle(.bordered)
                    
                    Spacer()
                    
                    Button(action: { queue.skipBreak() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("Start Now")
                                .font(.caption.bold())
                        }
                        .foregroundColor(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.yellow)
                        )
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(BreakMode.allCases) { mode in
                            breakModePillButton(for: mode, isExpanded: false)
                        }
                    }
                    
                    Spacer()
                    
                    Button(action: { queue.addBreakTime(-5) }) {
                        Text("-5s")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    
                    Button(action: { queue.addBreakTime(10) }) {
                        Text("+10s")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    
                    Button(action: { queue.isBreakPaused.toggle() }) {
                        Image(systemName: queue.isBreakPaused ? "play.fill" : "pause.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    
                    Button(action: { queue.skipBreak() }) {
                        Label("Start Now", systemImage: "forward.fill")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.yellow)
                    .foregroundColor(.black)
                    .controlSize(.small)
                }
            }
        }
        .padding(14)
        .background(Color.yellow.opacity(0.18))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.yellow.opacity(0.4), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private func breakModePillButton(for mode: BreakMode, isExpanded: Bool) -> some View {
        let isSelected = (queue.breakMode == mode)
        Button(action: {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                queue.breakMode = mode
                if mode == .applause {
                    ApplausePlayerService.shared.startFadeIn(duration: 1.5)
                } else {
                    ApplausePlayerService.shared.stopImmediate()
                }
            }
        }) {
            HStack(spacing: 4) {
                Image(systemName: mode.iconName)
                    .font(.caption2)
                Text(mode.displayName)
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? .black : .white.opacity(0.9))
            .padding(.horizontal, isExpanded ? 0 : 8)
            .padding(.vertical, isExpanded ? 7 : 5)
            .frame(maxWidth: isExpanded ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.yellow : Color.black.opacity(0.25))
            )
        }
        .buttonStyle(.plain)
    }
}

struct PlayerNextBreakCard: View {
    let isCompact: Bool
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var queue = QueueController.shared
    @Bindable private var settingsStore = SettingsStore.shared
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        let crossfadeEnabled = settingsStore.settings.crossfadeEnabled
        
        VStack(spacing: isCompact ? 8 : 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text("Next break")
                        .playerModuleHeader(fontScale: fontScale)
                        .opacity(crossfadeEnabled ? 0.6 : 1)
                    
                    Spacer(minLength: 8)
                    
                    breakModeSelector
                        .disabled(crossfadeEnabled)
                        .opacity(crossfadeEnabled ? 0.4 : 1)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next break")
                        .playerModuleHeader(fontScale: fontScale)
                        .opacity(crossfadeEnabled ? 0.6 : 1)
                    
                    breakModeSelector
                        .disabled(crossfadeEnabled)
                        .opacity(crossfadeEnabled ? 0.4 : 1)
                }
            }
            
            HStack(spacing: 8) {
                Slider(value: $queue.breakDurationSec, in: 0...60, step: 5)
                    .tint(accent)
                    .controlSize(.mini)
                    .accessibilityLabel("Break duration")
                    .accessibilityValue("\(Int(queue.breakDurationSec)) seconds")
                
                Text("\(Int(queue.breakDurationSec))s")
                    .font(playerFont(12, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(crossfadeEnabled ? .secondary : .white)
                    .frame(minWidth: 26, alignment: .trailing)
                    .help("Break duration")
            }
            .disabled(crossfadeEnabled)
            .opacity(crossfadeEnabled ? 0.4 : 1)
            
            ViewThatFits(in: .horizontal) {
                HStack(spacing: isCompact ? 16 : 20) {
                    breakOptionToggle(
                        title: "Crossfade 5 s",
                        systemImage: "arrow.left.arrow.right",
                        isOn: $settingsStore.settings.crossfadeEnabled,
                        help: "Hand over to the next song with a 5 s crossfade instead of a break"
                    )
                    
                    breakOptionToggle(
                        title: "Announcements",
                        systemImage: "megaphone",
                        isOn: $queue.announcementsEnabled,
                        help: "Speak the next dance before it starts",
                        isEnabled: !crossfadeEnabled
                    )
                    
                    Spacer(minLength: 0)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    breakOptionToggle(
                        title: "Crossfade 5 s",
                        systemImage: "arrow.left.arrow.right",
                        isOn: $settingsStore.settings.crossfadeEnabled,
                        help: "Hand over to the next song with a 5 s crossfade instead of a break"
                    )
                    
                    breakOptionToggle(
                        title: "Announcements",
                        systemImage: "megaphone",
                        isOn: $queue.announcementsEnabled,
                        help: "Speak the next dance before it starts",
                        isEnabled: !crossfadeEnabled
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, isCompact ? 10 : 12)
        .padding(.vertical, isCompact ? 10 : 11)
        .playerDetailBubble(cornerRadius: 14)
    }
    
    private var breakModeSelector: some View {
        GlassSegmentedPicker(
            selection: $queue.breakMode,
            options: Array(BreakMode.allCases),
            tint: accent
        ) { mode, isSelected in
            HStack(spacing: 4) {
                Image(systemName: mode.iconName)
                    .font(.system(size: 11, weight: .semibold))
                
                if !isCompact {
                    Text(mode.shortName)
                        .font(playerFont(11, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.65))
            .accessibilityLabel(mode.displayName)
        }
        .fixedSize()
    }
    
    private func breakOptionToggle(
        title: String,
        systemImage: String,
        isOn: Binding<Bool>,
        help: String,
        isEnabled: Bool = true
    ) -> some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: systemImage)
                .font(playerFont(11.5))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
                .fixedSize()
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(accent)
        .fixedSize()
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .help(help)
    }
}

struct PlayerUpNextStrip: View {
    let fontScale: CGFloat
    let onTap: () -> Void
    
    @Bindable private var queue = QueueController.shared
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        let entries = queue.activePlaylist?.sortedEntries ?? []
        let nextTrackEntry = entries.enumerated().first { index, entry in
            index > queue.currentIndex && entry.entryType == .track
        }?.element
        
        Button(action: onTap) {
            HStack(spacing: 10) {
                Image(systemName: "list.bullet")
                    .font(playerFont(12, weight: .semibold))
                    .foregroundColor(.secondary)
                
                if let nextTrack = nextTrackEntry?.track {
                    Text("Next")
                        .font(playerFont(12))
                        .foregroundColor(.secondary)
                    
                    DanceBadgeView(danceType: nextTrack.danceType, isCompact: true)
                    
                    MarqueeText(
                        text: nextTrack.title,
                        font: playerFont(13, weight: .medium),
                        color: .white
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 18)
                    .clipped()
                    .id(nextTrack.title)
                } else if entries.isEmpty {
                    Text("Queue empty • Tap to view")
                        .font(playerFont(12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                } else {
                    Text("End of queue • Tap to view all \(entries.count)")
                        .font(playerFont(12))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                
                Spacer(minLength: 6)
                
                if !entries.isEmpty {
                    Text("\(max(1, queue.currentIndex + 1))/\(entries.count)")
                        .font(playerFont(11).monospacedDigit())
                        .foregroundColor(.secondary)
                }
                
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .playerDetailBubble(cornerRadius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open queue")
    }
}

/// Compact single-line summary of the inter-track break settings, mirroring
/// PlayerUpNextStrip. Tapping opens the full break controls in a popover.
struct PlayerBreakStrip: View {
    let isCompact: Bool
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var queue = QueueController.shared
    @Bindable private var settingsStore = SettingsStore.shared
    @State private var showBreakPopover = false
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        let crossfadeEnabled = settingsStore.settings.crossfadeEnabled
        let announcementsEnabled = queue.announcementsEnabled && !crossfadeEnabled
        
        Button {
            showBreakPopover.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: queue.breakMode.iconName)
                    .font(playerFont(12, weight: .semibold))
                    .foregroundColor(crossfadeEnabled ? .secondary : accent)
                
                Text("Break")
                    .font(playerFont(12))
                    .foregroundColor(.secondary)
                
                Text(crossfadeEnabled ? "Crossfade 5 s" : "\(Int(queue.breakDurationSec))s")
                    .font(playerFont(13, weight: .medium).monospacedDigit())
                    .foregroundColor(.white)
                
                Spacer(minLength: 6)
                
                HStack(spacing: 10) {
                    Image(systemName: queue.breakMode.iconName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(crossfadeEnabled ? .white.opacity(0.25) : accent)
                        .help(queue.breakMode.displayName)
                    
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(crossfadeEnabled ? accent : .white.opacity(0.25))
                        .help("Crossfade 5 s")
                    
                    Image(systemName: "megaphone")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(announcementsEnabled ? accent : .white.opacity(0.25))
                        .help("Announcements")
                }
                
                Image(systemName: "chevron.up")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .playerDetailBubble(cornerRadius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Configure break mode, duration, crossfade & announcements")
        .popover(isPresented: $showBreakPopover) {
            PlayerNextBreakCard(isCompact: isCompact, fontScale: fontScale, accent: accent)
                .frame(minWidth: 280, maxWidth: 340)
                .padding(10)
                .background(FuturisticBackground(accent: accent))
                .presentationCompactAdaptation(.popover)
        }
    }
}

struct PlayerQueueListContent: View {
    let fontScale: CGFloat
    let accent: Color
    
    @Bindable private var queue = QueueController.shared
    @Bindable private var settingsStore = SettingsStore.shared
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        let entries = queue.activePlaylist?.sortedEntries ?? []
        
        if entries.isEmpty {
            Text("Nothing queued. Pick a playlist above or add songs from Dance Buckets.")
                .font(playerFont(12))
                .foregroundColor(.secondary)
                .padding(.vertical, 8)
        } else {
            VStack(spacing: 2) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    queueRow(index: index, entry: entry)
                }
            }
        }
    }
    
    private func queueRow(index: Int, entry: PlaylistEntry) -> some View {
        let isCurrent = queue.currentIndex == index
        let settings = settingsStore.settings
        
        return HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(playerFont(10))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .frame(width: 22, alignment: .leading)
            
            if entry.entryType == .track, let track = entry.track {
                DanceBadgeView(danceType: track.danceType, isCompact: true)
                
                Text(track.title)
                    .font(playerFont(13, weight: isCurrent ? .semibold : .regular))
                    .foregroundColor(isCurrent ? accent : .white)
                    .lineLimit(1)
                
                Spacer()
                
                let effectivePlaytime = settings.targetPlaytimeSec > 0
                    ? settings.targetPlaytimeSec
                    : track.targetPlaytimeSec
                Text(formatPlaybackTime(effectivePlaytime))
                    .font(playerFont(10))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            } else {
                Label("Break (\(Int(entry.breakDurationSec))s)", systemImage: entry.breakMode.iconName)
                    .font(playerFont(11))
                    .foregroundColor(.secondary)
                Spacer()
            }
            
            if isCurrent {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.caption2)
                    .foregroundColor(accent)
            }
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture {
            queue.playEntry(at: index)
        }
    }
}

struct PlayerUpNextSheet: View {
    let isCompact: Bool
    let fontScale: CGFloat
    let accent: Color
    
    @Environment(\.dismiss) private var dismiss
    @Bindable private var queue = QueueController.shared
    
    var body: some View {
        let entries = queue.activePlaylist?.sortedEntries ?? []
        
        NavigationStack {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(queue.activePlaylist?.name ?? "Queue")
                                .playerModuleHeader(fontScale: fontScale)
                            Spacer()
                            Text("\(entries.count) \(entries.count == 1 ? "entry" : "entries")")
                                .font(.system(size: 12 * fontScale).monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        
                        PlayerQueueListContent(fontScale: fontScale, accent: accent)
                    }
                    .padding(14)
                    .playerDetailBubble()
                }
                .padding(16)
            }
            .background(FuturisticBackground(accent: accent))
            .navigationTitle("Up Next")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
