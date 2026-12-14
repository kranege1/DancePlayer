//
//  PlayerView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Focused training & playback stage coordinating the header, timeline,
//  compact rhythmic counting + beat radar, and Up Next queue.
//

import SwiftUI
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
    @State private var viewportSize: CGSize = .zero
    
    private var isWideTwoColumn: Bool {
        !isCompact && viewportSize.width >= 900
    }
    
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
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlayerTransportBar(isCompact: isCompact, accent: accent)
        }
        .background { FuturisticBackground(accent: accent) }
        .navigationTitle(isCompact ? "" : "Player")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: queue.currentEntry?.track?.id) {
            counter.reset(for: queue.currentEntry?.track)
            await loadWaveformForCurrentTrack()
        }
        .onAppear {
            engine.syncSettings(
                wdsfTimedMode: settings.wdsfTimedMode,
                targetPlaytimeSec: settings.targetPlaytimeSec,
                fadeDurationSec: settings.fadeDurationSec
            )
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
                
                PlayerCountSection(
                    peaks: waveformPeaks,
                    currentTime: isScrubbing ? scrubTime : engine.currentTime,
                    isDancerCountAvailable: isDancerCountAvailable,
                    isCompact: isCompact,
                    fontScale: fontScale,
                    accent: accent
                )
                
                if !isWideTwoColumn {
                    PlayerUpNextStrip(fontScale: fontScale) {
                        showUpNextSheet = true
                    }
                    
                    PlayerBreakStrip(
                        isCompact: isCompact,
                        fontScale: fontScale,
                        accent: accent
                    )
                }
            }
            .padding(.horizontal, isWideTwoColumn ? 0 : (isCompact ? 14 : 24))
            .padding(.top, isWideTwoColumn ? 0 : (isCompact ? 6 : 18))
            .padding(.bottom, isCompact ? 16 : 20)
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
    
    // MARK: - Peak Extraction for Beat Radar
    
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
        
        if track.tappedBeat1s.isEmpty && track.beat1OffsetSec == 0.0 && track.bpm > 20.0 {
            Task.detached(priority: .utility) { [track, url] in
                if let estimate = DownbeatDetectionService.shared.detectBeatGrid(
                    in: url,
                    danceType: track.danceType,
                    nominalBPM: track.bpm
                ) {
                    await MainActor.run {
                        if track.tappedBeat1s.isEmpty && track.beat1OffsetSec == 0.0 {
                            track.beat1OffsetSec = estimate.beat1OffsetSec
                            track.bpm = estimate.refinedBPM
                        }
                    }
                }
            }
        }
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
