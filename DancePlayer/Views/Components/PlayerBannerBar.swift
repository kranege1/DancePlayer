//
//  PlayerBannerBar.swift
//  DancePlayer
//
//  The compact now-playing banner used at the bottom of every section. It is
//  shared by the Player screen and the global ContentView inset so track info,
//  rating and transport stay reachable in every menu.
//

import SwiftUI

struct PlayerBannerBar: View {
    let isCompact: Bool
    var fontScale: CGFloat = 1.0
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    @State private var bannerProgressWidth: CGFloat = 1
    
    private func playerFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * fontScale, weight: weight)
    }
    
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: isCompact ? 10 : 12) {
                if let track = queue.currentEntry?.track {
                    TrackArtworkView(
                        data: track.artworkData,
                        danceType: track.danceType,
                        size: isCompact ? 44 : 50,
                        isHeuristic: track.isHeuristicIdentification
                    )
                } else {
                    TrackArtworkView(
                        data: nil,
                        danceType: engine.currentTrackDanceType,
                        size: isCompact ? 44 : 50
                    )
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    MarqueeText(
                        text: engine.currentTrackTitle.isEmpty ? "No Track Playing" : engine.currentTrackTitle,
                        font: playerFont(isCompact ? 15 : 16, weight: .semibold),
                        color: .white
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: isCompact ? 18 : 20)
                    .clipped()
                    .id(engine.currentTrackTitle)
                    
                    MarqueeText(
                        text: bannerSubtitle,
                        font: playerFont(isCompact ? 11 : 12),
                        color: .secondary
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: isCompact ? 14 : 16)
                    .clipped()
                    .id(bannerSubtitle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Rating is library upkeep, not playback: it lives in the
                // context menu (long-press / right-click) instead of taking
                // space from the title in the banner.
                .contentShape(Rectangle())
                .contextMenu { ratingMenu }
                
                transportButtons(playSize: isCompact ? 34 : 40, sideSize: isCompact ? 24 : 28)
                    .fixedSize()
            }
            
            bannerProgressBar
        }
    }
    
    private var bannerSubtitle: String {
        var parts: [String] = []
        if !engine.currentTrackArtist.isEmpty {
            parts.append(engine.currentTrackArtist)
        }
        if let track = queue.currentEntry?.track {
            if track.mpm > 0 {
                parts.append("\(Int(round(track.mpm))) MPM")
            }
            if track.qualityRating > 0 {
                parts.append("★ \(track.qualityRating)")
            }
        }
        return parts.isEmpty ? "Select a track from the library" : parts.joined(separator: " • ")
    }
    
    /// Rating choices for the current track, offered via the context menu.
    /// Uses an inline `Picker` so macOS and iOS render the native menu checkmark.
    @ViewBuilder
    private var ratingMenu: some View {
        if let track = queue.currentEntry?.track {
            Picker("Rating", selection: Binding(
                get: { track.qualityRating },
                set: { track.updateRating($0) }
            )) {
                ForEach((1...5).reversed(), id: \.self) { stars in
                    Text(String(repeating: "★", count: stars))
                        .tag(stars)
                }
                Text("No Rating")
                    .tag(0)
            }
            .pickerStyle(.inline)
        }
    }
    
    /// Thin Apple-Music-style progress line pinned to the bottom of the banner.
    private var bannerProgressBar: some View {
        GeometryReader { geometry in
            let fraction = engine.duration > 0
                ? min(1.0, max(0.0, engine.currentTime / engine.duration))
                : 0.0
            
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.15))
                
                Capsule()
                    .fill(engine.currentTrackDanceType.accentColor)
                    .frame(width: geometry.size.width * fraction)
            }
            .onAppear { bannerProgressWidth = max(1, geometry.size.width) }
            .onChange(of: geometry.size.width) { _, newValue in
                bannerProgressWidth = max(1, newValue)
            }
        }
        .frame(height: 3)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard engine.duration > 0 else { return }
                    let pct = min(1.0, max(0.0, value.location.x / bannerProgressWidth))
                    engine.seek(to: pct * engine.duration)
                }
        )
        .accessibilityLabel("Playback progress")
    }
    
    private func transportButtons(playSize: CGFloat, sideSize: CGFloat) -> some View {
        HStack(spacing: isCompact ? 12 : 20) {
            Button(action: { queue.previous() }) {
                Image(systemName: "backward.fill")
                    .font(.system(size: sideSize * 0.55))
                    .frame(width: sideSize, height: sideSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.white)
            .accessibilityLabel("Previous track")
            
            Button(action: { queue.togglePlayPause() }) {
                Image(systemName: engine.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: playSize))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")
            
            Button(action: { queue.next() }) {
                Image(systemName: "forward.fill")
                    .font(.system(size: sideSize * 0.55))
                    .frame(width: sideSize, height: sideSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(.white)
            .accessibilityLabel("Next track")
        }
    }
}
