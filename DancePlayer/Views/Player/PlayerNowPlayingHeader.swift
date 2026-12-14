//
//  PlayerNowPlayingHeader.swift
//  DancePlayer
//
//  Playlist switcher menu, now-playing hero (artwork, title, rating) and
//  bottom transport bar for the Player tab.
//

import SwiftUI

struct PlayerPlaylistHeaderView: View {
    let playlists: [Playlist]
    let fontScale: CGFloat
    
    @Bindable private var queue = QueueController.shared
    
    var body: some View {
        let playlist = queue.activePlaylist
        let trackCount = playlist?.entries.filter { $0.entryType == .track }.count ?? 0
        
        HStack(spacing: 8) {
            Menu {
                if playlists.isEmpty {
                    Text("No playlists or finals created yet")
                } else {
                    Picker("Active Playlist", selection: Binding(
                        get: { queue.activePlaylist?.id },
                        set: { newID in
                            guard let newID,
                                  let target = playlists.first(where: { $0.id == newID }) else { return }
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                queue.loadPlaylist(target, autoPlay: false)
                            }
                        }
                    )) {
                        let finals = playlists.filter { $0.isCompetitionFinal }
                        let standardPlaylists = playlists.filter { !$0.isCompetitionFinal }
                        
                        if !finals.isEmpty {
                            Section("Competition Finals") {
                                ForEach(finals) { item in
                                    playlistPickerRow(item).tag(Optional(item.id))
                                }
                            }
                        }
                        
                        if !standardPlaylists.isEmpty {
                            Section("Playlists") {
                                ForEach(standardPlaylists) { item in
                                    playlistPickerRow(item).tag(Optional(item.id))
                                }
                            }
                        }
                    }
                    .pickerStyle(.inline)
                }
            } label: {
                HStack(spacing: 6) {
                    playlistHeaderIcon(playlist, size: 22)
                    
                    Text(playlist?.name ?? "Select Playlist")
                        .font(.system(size: 13 * fontScale, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                    
                    if playlist != nil {
                        Text("• \(trackCount)")
                            .font(.system(size: 12 * fontScale).monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.06))
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Switch playlist or competition final")
            
            Spacer(minLength: 0)
        }
    }
    
    private func playlistPickerRow(_ item: Playlist) -> some View {
        let count = item.entries.filter { $0.entryType == .track }.count
        return Text("\(item.name) (\(count))")
    }
    
    @ViewBuilder
    private func playlistHeaderIcon(_ playlist: Playlist?, size: CGFloat) -> some View {
        if let badge = playlist?.finalsBadgeAssetName {
            Image(badge)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            let accent = playlist?.categoryAccent ?? .yellow
            
            Image(systemName: "music.note.list")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundColor(accent)
                .frame(width: size, height: size)
                .background(Circle().fill(accent.opacity(0.16)))
                .opacity(playlist == nil ? 0.5 : 1)
        }
    }
}

struct PlayerNowPlayingHeroView: View {
    let isCompact: Bool
    let fontScale: CGFloat
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    
    var body: some View {
        let track = queue.currentEntry?.track
        let artSize: CGFloat = isCompact ? 60 : 72
        
        HStack(spacing: isCompact ? 12 : 16) {
            if let track {
                TrackArtworkView(
                    data: track.artworkData,
                    danceType: track.danceType,
                    size: artSize,
                    isHeuristic: track.isHeuristicIdentification
                )
            } else {
                TrackArtworkView(
                    data: nil,
                    danceType: engine.currentTrackDanceType,
                    size: artSize
                )
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(engine.currentTrackTitle.isEmpty ? "No Track Playing" : engine.currentTrackTitle)
                    .font(.system(size: (isCompact ? 18 : 22) * fontScale, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(2)
                
                Text(subtitle)
                    .font(.system(size: (isCompact ? 12 : 13) * fontScale))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu { ratingMenu }
    }
    
    private var subtitle: String {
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
}

struct PlayerTransportBar: View {
    let isCompact: Bool
    var accent: Color = .white
    
    @Bindable private var engine = AudioEngineService.shared
    @Bindable private var queue = QueueController.shared
    
    private func skipButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
    
    var body: some View {
        HStack(spacing: isCompact ? 22 : 30) {
            skipButton("backward.fill", label: "Previous track") { queue.previous() }
            
            Button(action: { queue.togglePlayPause() }) {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 66, height: 66)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: [])
            .glassEffect(.regular.tint(accent.opacity(0.75)).interactive(), in: .circle)
            .shadow(color: accent.opacity(engine.isPlaying ? 0.65 : 0.35), radius: engine.isPlaying ? 18 : 10)
            .animation(.easeInOut(duration: 0.4), value: engine.isPlaying)
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")
            
            skipButton("forward.fill", label: "Next track") { queue.next() }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, isCompact ? 2 : 10)
    }
}
