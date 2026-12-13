//
//  AddSongToPlaylistSheet.swift
//  DancePlayer
//
//  Two-step picker sheet to add a track to a playlist:
//  Step 1: Pick Dance Type (with WDSF abbreviation like SA, CC, RB, etc.)
//  Step 2: Pick from available tracks in that dance bucket
//

import SwiftUI
import SwiftData
import AVFoundation

public struct AddSongToPlaylistSheet: View {
    let playlist: Playlist
    let allTracks: [Track]
    let onSongAdded: (Track) -> Void
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedDanceType: DanceType? = nil
    @State private var searchText: String = ""
    
    @State private var previewPlayer: AVAudioPlayer? = nil
    @State private var previewingTrackID: UUID? = nil
    
    public init(
        playlist: Playlist,
        allTracks: [Track],
        onSongAdded: @escaping (Track) -> Void
    ) {
        self.playlist = playlist
        self.allTracks = allTracks
        self.onSongAdded = onSongAdded
    }
    
    private func resolveURL(for track: Track) -> URL? {
        if let cached = AudioCacheManager.shared.localCacheURL(for: track) {
            return cached
        }
        if let bookmarkData = track.bookmarkData,
           let resolved = FileAccessService.shared.resolveBookmark(from: bookmarkData) {
            return resolved.url
        }
        return nil
    }
    
    private func togglePreview(for track: Track) {
        if previewingTrackID == track.id {
            // Already previewing this track: pause/stop
            previewPlayer?.stop()
            previewPlayer = nil
            previewingTrackID = nil
        } else {
            // Stop previous
            previewPlayer?.stop()
            previewPlayer = nil
            previewingTrackID = nil
            
            guard let url = resolveURL(for: track) else { return }
            
            Task { @MainActor in
                guard let player = await AudioPlayerFactory.preparedPlayer(contentsOf: url) else {
                    debugLog("Failed to prepare preview for \(track.title)")
                    return
                }
                player.currentTime = max(0, track.cueStartSec)
                player.volume = 1.0
                player.play()
                self.previewPlayer = player
                self.previewingTrackID = track.id
            }
        }
    }
    
    private var availableTracksForSelectedDance: [Track] {
        guard let dance = selectedDanceType else { return [] }
        return allTracks
            .filter { $0.danceType == dance }
            .filter { track in
                searchText.isEmpty ||
                track.title.localizedCaseInsensitiveContains(searchText) ||
                track.artist.localizedCaseInsensitiveContains(searchText)
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    
    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let dance = selectedDanceType {
                    // Step 2: Song selection within chosen dance
                    trackSelectionView(for: dance)
                } else {
                    // Step 1: Dance type picker
                    danceTypeSelectionView
                }
            }
            .navigationTitle(selectedDanceType == nil ? "Add Song • Choose Dance" : "Select \(selectedDanceType?.rawValue ?? "")")
            #if os(macOS)
            .frame(minWidth: 540, idealWidth: 620, minHeight: 460, idealHeight: 560)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        previewPlayer?.stop()
                        previewPlayer = nil
                        previewingTrackID = nil
                        dismiss()
                    }
                }
            }
            .onDisappear {
                previewPlayer?.stop()
                previewPlayer = nil
                previewingTrackID = nil
            }
        }
    }
    
    // MARK: - Step 1: Dance Picker
    
    private var danceTypeSelectionView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Select the dance style to add to \"\(playlist.name)\":")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
                    .padding(.top, 12)
                
                danceSection(
                    title: "WDSF Latin",
                    dances: [.samba, .chacha, .rumba, .pasoDoble, .jive]
                )
                
                danceSection(
                    title: "WDSF Standard",
                    dances: [.waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep]
                )
                
                danceSection(
                    title: "Social & Other",
                    dances: [.discofox, .salsa, .bachata, .westCoastSwing, .other]
                )
            }
            .padding(.bottom, 20)
        }
    }
    
    private func danceSection(title: String, dances: [DanceType]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.bold())
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(dances) { dance in
                    let count = allTracks.filter { $0.danceType == dance }.count
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedDanceType = dance
                        }
                    }) {
                        HStack(spacing: 8) {
                            Text(dance.abbreviation)
                                .font(.caption.bold())
                                .foregroundColor(.white)
                                .frame(width: 32, height: 26)
                                .background(dance.accentColor)
                                .cornerRadius(6)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(dance.rawValue)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                
                                Text("\(count) \(count == 1 ? "track" : "tracks")")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }
    
    // MARK: - Step 2: Song Picker
    
    private func trackSelectionView(for dance: DanceType) -> some View {
        VStack(spacing: 0) {
            // Header with back button & dance badge
            HStack(spacing: 10) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        selectedDanceType = nil
                        searchText = ""
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Dances")
                    }
                    .font(.subheadline.bold())
                    .foregroundColor(.yellow)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                DanceBadgeView(danceType: dance, isCompact: false)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.04))
            
            // Search Bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Search \(dance.rawValue) songs...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color.white.opacity(0.08))
            .cornerRadius(8)
            .padding(.horizontal)
            .padding(.vertical, 8)
            
            // Track Results
            let tracks = availableTracksForSelectedDance
            if tracks.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "music.note")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text("No \(dance.rawValue) tracks found in library")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("Import audio tracks in the Music Library to add them here.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            } else {
                List {
                    ForEach(tracks) { track in
                        let isPreviewing = (previewingTrackID == track.id)
                        HStack(spacing: 12) {
                            // Play/Pause preview button
                            Button(action: {
                                togglePreview(for: track)
                            }) {
                                Image(systemName: isPreviewing ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(isPreviewing ? .yellow : .primary.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                            .help(isPreviewing ? "Pause preview" : "Play preview")
                            
                            DanceBadgeView(danceType: track.danceType, isCompact: true)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.headline)
                                    .foregroundColor(isPreviewing ? .yellow : .primary)
                                    .lineLimit(1)
                                if !track.artist.isEmpty {
                                    Text(track.artist)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            
                            Spacer()
                            
                            if track.mpm > 0 {
                                Text("\(Int(round(track.mpm))) MPM")
                                    .font(.caption.monospacedDigit())
                                    .foregroundColor(.secondary)
                            }
                            
                            if track.qualityRating > 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: "star.fill")
                                        .font(.caption2)
                                        .foregroundColor(.yellow)
                                    Text("\(track.qualityRating)")
                                        .font(.caption2.bold())
                                        .foregroundColor(.yellow)
                                }
                            }
                            
                            Button(action: {
                                previewPlayer?.stop()
                                previewPlayer = nil
                                previewingTrackID = nil
                                onSongAdded(track)
                                dismiss()
                            }) {
                                Label("Add", systemImage: "plus.circle.fill")
                                    .font(.subheadline.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.yellow)
                            .foregroundColor(.black)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                }
                #if os(macOS)
                .listStyle(.inset(alternatesRowBackgrounds: true))
                #else
                .listStyle(.plain)
                #endif
            }
        }
    }
}
