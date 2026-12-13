//
//  PlayerView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Focused training & playback stage coordinating the header, timeline,
//  count/waveform visualiser, and Up Next queue.
//

import SwiftUI
import Combine
import SwiftData

public struct PlayerView: View {
    @Query(sort: \Playlist.name) private var allPlaylists: [Playlist]
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    @Bindable private var counter = RhythmicCountingService.shared
    @Bindable private var settingsStore = SettingsStore.shared
    private var settings: PlayerSettings { settingsStore.settings }
    
    @State private var isScrubbing = false
    @State private var scrubTime: TimeInterval = 0.0
    
    @State private var waveformPeaks: [Float] = []
    @State private var loadedWaveformTrackID: UUID? = nil
    
    @State private var showUpNextSheet: Bool = false
    
    private enum PlayerStageMode: String, CaseIterable, Identifiable {
        case count = "Count"
        case waveform = "Waveform"
        var id: String { rawValue }
    }
    
    @State private var stageMode: PlayerStageMode = .count
    
    private var isWideTwoColumn: Bool {
        !isCompact && viewportSize.width >= 900
    }
    
    @State private var viewportSize: CGSize = .zero
    @State private var contentHeight: CGFloat = 0
    @State private var waveformHeight: CGFloat = 64
    
    private let waveformBaseHeight: CGFloat = 64
    private let waveformMaxHeight: CGFloat = 220
    
    private var currentDanceType: DanceType {
        queue.currentEntry?.track?.danceType ?? engine.currentTrackDanceType
    }
    
    private var isDancerCountAvailable: Bool {
        currentDanceType.isDancerCountSupported
    }
    
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var isCompact: Bool {
        if UIDevice.current.userInterfaceIdiom == .phone {
            return true
        }
        return horizontalSizeClass == .compact
    }
    #else
    private var isCompact: Bool { false }
    #endif
    
    private var fontScale: CGFloat {
        guard !isCompact, viewportSize.width > 0 else { return 1.0 }
        return min(1.2, max(1.0, min(viewportSize.width / 640, viewportSize.height / 500)))
    }
    
    private var accent: Color {
        engine.currentTrackDanceType.accentColor
    }
    
    private func updateWaveformHeight() {
        guard stageMode == .waveform,
              contentHeight > 0,
              viewportSize.height > 0 else { return }
        
        let nonWaveformHeight = contentHeight - waveformHeight
        let available = viewportSize.height - nonWaveformHeight - 12
        let target = available >= waveformBaseHeight
            ? min(waveformMaxHeight, available)
            : waveformBaseHeight
        
        guard abs(target - waveformHeight) > 0.5 else { return }
        waveformHeight = target
    }
    
    public init() {}
    
    public var body: some View {
        Group {
            if isWideTwoColumn {
                let sideWidth = min(320, max(280, viewportSize.width * 0.34))
                HStack(alignment: .top, spacing: 20) {
                    stageScrollView
                        .frame(minWidth: 0, maxWidth: .infinity)
                        .clipped()
                    
                    sideQueueColumn
                        .frame(width: sideWidth)
                        .clipped()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
            } else {
                stageScrollView
            }
        }
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { size in
            viewportSize = size
            updateWaveformHeight()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlayerTransportBar(isCompact: isCompact)
        }
        .background(Color(white: 0.08))
        .navigationTitle(isCompact ? "" : "Player")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onReceive(Timer.publish(every: 0.016, on: .main, in: .common).autoconnect()) { _ in
            if engine.isPlaying {
                counter.update(
                    currentTime: engine.currentTime,
                    track: queue.currentEntry?.track,
                    settings: settings
                )
            }
        }
        .task(id: queue.currentEntry?.track?.id) {
            counter.reset(for: queue.currentEntry?.track)
            await loadWaveformForCurrentTrack()
        }
        .onAppear {
            if !isDancerCountAvailable {
                stageMode = .waveform
            }
            engine.syncSettings(
                wdsfTimedMode: settings.wdsfTimedMode,
                targetPlaytimeSec: settings.targetPlaytimeSec,
                fadeDurationSec: settings.fadeDurationSec
            )
        }
        .onChange(of: isDancerCountAvailable) { _, available in
            if !available {
                stageMode = .waveform
            }
        }
        .onChange(of: settings.wdsfTimedMode) { _, newVal in
            engine.wdsfTimedMode = newVal
        }
        .onChange(of: settings.targetPlaytimeSec) { _, newVal in
            engine.targetPlaytimeSec = newVal
        }
        .onChange(of: settings.fadeDurationSec) { _, newVal in
            engine.fadeDurationSec = newVal
        }
        .sheet(isPresented: $showUpNextSheet) {
            PlayerUpNextSheet(isCompact: isCompact, fontScale: fontScale, accent: accent)
                #if os(iOS)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                #else
                .frame(minWidth: 440, idealWidth: 500, minHeight: 460, idealHeight: 600)
                #endif
        }
    }
    
    // MARK: - Stage & Two-Column Layout
    
    private var stageScrollView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: isCompact ? 14 : 18) {
                if queue.isBreakActive {
                    PlayerBreakBannerView(isCompact: isCompact)
                }
                
                PlayerPlaylistHeaderView(playlists: allPlaylists, fontScale: fontScale)
                
                PlayerNowPlayingHeroView(isCompact: isCompact, fontScale: fontScale)
                
                PlayerTimelineView(
                    isScrubbing: $isScrubbing,
                    scrubTime: $scrubTime,
                    fontScale: fontScale,
                    accent: accent
                )
                
                stageVisualiserSection
                
                if !isWideTwoColumn {
                    PlayerUpNextStrip(fontScale: fontScale) {
                        showUpNextSheet = true
                    }
                }
            }
            .padding(.horizontal, isWideTwoColumn ? 0 : (isCompact ? 14 : 24))
            .padding(.top, isWideTwoColumn ? 0 : (isCompact ? 6 : 18))
            .padding(.bottom, isCompact ? 16 : 20)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                contentHeight = height
                updateWaveformHeight()
            }
        }
    }
    
    private var sideQueueColumn: some View {
        let entries = queue.activePlaylist?.sortedEntries ?? []
        
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Up next").playerModuleHeader(fontScale: fontScale)
                        Spacer()
                        Text("\(entries.count)")
                            .font(.system(size: 12 * fontScale).monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    
                    PlayerQueueListContent(fontScale: fontScale, accent: accent)
                }
                .padding(12)
                .playerDetailBubble()
                
                PlayerNextBreakCard(isCompact: isCompact, fontScale: fontScale, accent: accent)
            }
            .padding(.bottom, 20)
        }
    }
    
    private var stageVisualiserSection: some View {
        VStack(spacing: 10) {
            Picker("Stage View", selection: $stageMode) {
                Text("Count").tag(PlayerStageMode.count)
                Text("Waveform").tag(PlayerStageMode.waveform)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(!isDancerCountAvailable)
            
            if stageMode == .count && isDancerCountAvailable {
                PlayerCountSection(
                    isDancerCountAvailable: isDancerCountAvailable,
                    isCompact: isCompact,
                    fontScale: fontScale,
                    accent: accent
                )
                .transition(.opacity)
            } else {
                waveformSectionView
                    .transition(.opacity)
            }
        }
    }
    
    private var waveformSectionView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Waveform").playerModuleHeader(fontScale: fontScale)
                Spacer()
            }
            
            ScrollingWaveformView(
                peaks: waveformPeaks,
                currentTime: isScrubbing ? scrubTime : engine.currentTime,
                duration: engine.duration,
                accentColor: accent,
                beat1OffsetSec: queue.currentEntry?.track?.beat1Anchor(near: isScrubbing ? scrubTime : engine.currentTime) ?? 0.0,
                userBeat1Timestamps: queue.currentEntry?.track?.tappedBeat1s ?? [],
                bpm: queue.currentEntry?.track?.bpm ?? 0.0,
                beatsPerBar: queue.currentEntry?.track?.danceType.beatsPerBar ?? 4,
                tokens: counter.tokens,
                beatLengths: counter.beatLengths,
                onSeek: { targetTime in
                    engine.seek(to: targetTime)
                },
                height: waveformHeight
            )
        }
        .padding(12)
        .playerDetailBubble()
    }
    
    // MARK: - Waveform Loading
    
    @MainActor
    private func loadWaveformForCurrentTrack() async {
        guard let track = queue.currentEntry?.track else {
            waveformPeaks = []
            loadedWaveformTrackID = nil
            return
        }
        
        if loadedWaveformTrackID == track.id && !waveformPeaks.isEmpty {
            return
        }
        
        var audioURL: URL? = AudioCacheManager.shared.localCacheURL(for: track)
        if audioURL == nil, let bookmarkData = track.bookmarkData {
            if let resolved = FileAccessService.shared.resolveBookmark(from: bookmarkData) {
                audioURL = resolved.url
            }
        }
        
        guard let url = audioURL else {
            waveformPeaks = []
            return
        }
        
        let peaks = await WaveformExtractor.shared.getWaveformPeaks(for: track.id, fileURL: url)
        self.waveformPeaks = peaks
        self.loadedWaveformTrackID = track.id
        
        if track.beat1OffsetSec == 0.0 && track.bpm > 20.0 {
            Task.detached(priority: .utility) { [track, url] in
                let detected = DownbeatDetectionService.shared.detectCandidateBeat1(
                    in: url,
                    danceType: track.danceType,
                    nominalBPM: track.bpm
                )
                if detected > 0.0 {
                    await MainActor.run {
                        if track.beat1OffsetSec == 0.0 {
                            track.beat1OffsetSec = detected
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Shared Player Chrome

private struct PlayerDetailBubbleModifier: ViewModifier {
    let cornerRadius: CGFloat
    
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(white: 0.125))
            )
    }
}

extension View {
    func playerDetailBubble(cornerRadius: CGFloat = 14) -> some View {
        modifier(PlayerDetailBubbleModifier(cornerRadius: cornerRadius))
    }
    
    func playerModuleHeader(fontScale: CGFloat = 1.0) -> some View {
        self
            .font(.system(size: 13 * fontScale, weight: .semibold))
            .foregroundColor(.secondary)
            .lineLimit(1)
    }
}

#Preview {
    PlayerView()
        .preferredColorScheme(.dark)
}

#Preview("Wide") {
    PlayerView()
        .frame(width: 960, height: 650)
        .preferredColorScheme(.dark)
}
