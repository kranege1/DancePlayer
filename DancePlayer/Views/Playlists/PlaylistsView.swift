//
//  PlaylistsView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  WDSF competition finals generator, custom playlists, and tournament queue inspector.
//

import SwiftUI
import SwiftData

public struct PlaylistsView: View {
    @Environment(\.modelContext) private var modelContext
    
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
    @Query private var allPlaylists: [Playlist]
    @Query private var allTracks: [Track]
    
    @Bindable private var queue = QueueController.shared
    
    // Final Generator State
    
    // Rename Playlist State
    @State private var playlistToRename: Playlist?
    @State private var renameText: String = ""
    @State private var isShowingRenameAlert: Bool = false
    
    // Delete Confirmation State
    @State private var playlistToDelete: Playlist?
    @State private var isShowingDeleteConfirmation: Bool = false
    
    // Add Song State
    @State private var playlistForAddingSong: Playlist? = nil
    
    // Create Custom Playlist State
    @State private var isShowingNewPlaylistAlert: Bool = false
    @State private var newPlaylistName: String = ""
    
    // Competition final generator
    @State private var isShowingFinalGenerator: Bool = false
    
    // Multi-Heat Song Selection Dialog State
    
    public init() {}
    
    public var body: some View {
        List {
            savedPlaylistsSection
        }
        #if os(macOS)
        // No alternating bands: with only a few playlists the empty area below the
        // rows otherwise reads as a stack of placeholder rows.
        .listStyle(.inset)
        #else
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(white: 0.08))
        #endif
        .navigationTitle("Playlists")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: { isShowingFinalGenerator = true }) {
                    Label("Final", systemImage: "sparkles")
                }
                .help("Generate a competition final from your rated songs")
                
                Button(action: {
                    newPlaylistName = ""
                    isShowingNewPlaylistAlert = true
                }) {
                    Label("New Playlist", systemImage: "plus")
                }
                .help("Create a new playlist")
            }
        }
        .sheet(isPresented: $isShowingFinalGenerator) {
            GenerateFinalSheet()
        }
        .alert("Rename Playlist", isPresented: $isShowingRenameAlert) {
            TextField("Playlist Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let playlist = playlistToRename, !renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    playlist.name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
        .alert("Create New Playlist", isPresented: $isShowingNewPlaylistAlert) {
            TextField("Playlist Name (e.g. My Practice Playlist)", text: $newPlaylistName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                let name = trimmed.isEmpty ? "New Playlist" : trimmed
                let createdPlaylist = Playlist(
                    name: name,
                    isCompetitionFinal: false,
                    defaultBreakDurationSec: 15.0,
                    defaultBreakMode: .countdown
                )
                modelContext.insert(createdPlaylist)
                // Automatically open add song sheet for the newly created playlist
                playlistForAddingSong = createdPlaylist
            }
        }
        .sheet(item: $playlistForAddingSong) { playlist in
            AddSongToPlaylistSheet(
                playlist: playlist,
                allTracks: allTracks,
                onSongAdded: { track in
                    playlist.addTrack(track)
                    if queue.activePlaylist?.id == playlist.id {
                        // Keep current queue synchronized if active
                        queue.loadPlaylist(playlist, autoPlay: false)
                    }
                }
            )
        }
        .confirmationDialog(
            "Delete \"\(playlistToDelete?.name ?? "Playlist")\"?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Playlist", role: .destructive) {
                if let playlist = playlistToDelete {
                    deletePlaylist(playlist)
                }
            }
            Button("Cancel", role: .cancel) {
                playlistToDelete = nil
            }
        } message: {
            Text("Are you sure you want to delete this playlist? This action cannot be undone.\n\nNote: Original music files remain safe in your library.")
        }
    }

    // MARK: - Saved Playlists
    
    /// Extracted from the list body: inlined, this file exceeded the
    /// Swift type-checker's expression limit.
    private var savedPlaylistsSection: some View {
        Section {
            if allPlaylists.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No saved playlists.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Button(action: {
                        newPlaylistName = ""
                        isShowingNewPlaylistAlert = true
                    }) {
                        Label("Create New Playlist", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
            } else {
                ForEach(allPlaylists) { playlist in
                    DisclosureGroup {
                        // Inspect songs inside the playlist with sequencing and add song capability
                        let sortedEntries = playlist.sortedEntries
                        if sortedEntries.isEmpty {
                            HStack {
                                Text("No songs in this playlist.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button(action: {
                                    playlistForAddingSong = playlist
                                }) {
                                    Label("Add Song", systemImage: "plus")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                            }
                            .padding(.vertical, 4)
                        } else {
                            ForEach(Array(sortedEntries.enumerated()), id: \.element.id) { index, entry in
                                playlistEntryRow(
                                    playlist: playlist,
                                    index: index,
                                    totalCount: sortedEntries.count,
                                    entry: entry
                                )
                            }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            playlistHeader(playlist)
                            Spacer(minLength: 8)
                            playlistActions(playlist)
                        }
                        .padding(.vertical, 4)
                    }
                    .contextMenu {
                        Button {
                            playlistForAddingSong = playlist
                        } label: {
                            Label("Add Song...", systemImage: "plus.circle")
                        }
                        
                        Divider()
                        
                        Button {
                            queue.loadPlaylist(playlist, autoPlay: false)
                        } label: {
                            Label("Load into Queue", systemImage: "text.line.first.and.arrowtriangle.forward")
                        }
                        
                        Button {
                            queue.loadPlaylist(playlist, autoPlay: true)
                        } label: {
                            Label("Play Now", systemImage: "play.fill")
                        }
                        
                        Button {
                            playlistToRename = playlist
                            renameText = playlist.name
                            isShowingRenameAlert = true
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        
                        Divider()
                        
                        Button(role: .destructive) {
                            requestDeletePlaylist(playlist)
                        } label: {
                            Label("Delete Playlist", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            requestDeletePlaylist(playlist)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }
    
    private func requestDeletePlaylist(_ playlist: Playlist) {
        playlistToDelete = playlist
        isShowingDeleteConfirmation = true
    }
    
    private func deletePlaylist(_ playlist: Playlist) {
        if queue.activePlaylist?.id == playlist.id {
            queue.clearQueue()
        }
        modelContext.delete(playlist)
        try? modelContext.save()
        playlistToDelete = nil
    }
    
    @ViewBuilder
    private func playlistEntryRow(
        playlist: Playlist,
        index: Int,
        totalCount: Int,
        entry: PlaylistEntry
    ) -> some View {
        HStack(spacing: 8) {
            // Sequence Position Number
            Text("\(index + 1)")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 22, alignment: .leading)
            
            // Move in sequence (Up / Down)
            VStack(spacing: 1) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        playlist.moveEntry(at: index, direction: -1)
                        if queue.activePlaylist?.id == playlist.id {
                            queue.loadPlaylist(playlist, autoPlay: false)
                        }
                    }
                }) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(index > 0 ? .primary : .secondary.opacity(0.3))
                }
                .buttonStyle(.plain)
                .disabled(index == 0)
                .help("Move song up in sequence")
                
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        playlist.moveEntry(at: index, direction: 1)
                        if queue.activePlaylist?.id == playlist.id {
                            queue.loadPlaylist(playlist, autoPlay: false)
                        }
                    }
                }) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(index < totalCount - 1 ? .primary : .secondary.opacity(0.3))
                }
                .buttonStyle(.plain)
                .disabled(index >= totalCount - 1)
                .help("Move song down in sequence")
            }
            .frame(width: 18)
            
            if let track = entry.track {
                DanceBadgeView(danceType: track.danceType, isCompact: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if track.mpm > 0 {
                    Text("\(Int(round(track.mpm))) MPM")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Text(formatPlaybackTime(track.targetPlaytimeSec))
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            } else {
                Text("Break (\(Int(entry.breakDurationSec))s)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding(.vertical, 3)
        .contextMenu {
            Button(role: .destructive) {
                withAnimation(.easeInOut(duration: 0.15)) {
                    playlist.removeEntry(entry)
                    if queue.activePlaylist?.id == playlist.id {
                        queue.loadPlaylist(playlist, autoPlay: false)
                    }
                }
            } label: {
                Label("Delete Song from Playlist", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                withAnimation(.easeInOut(duration: 0.15)) {
                    playlist.removeEntry(entry)
                    if queue.activePlaylist?.id == playlist.id {
                        queue.loadPlaylist(playlist, autoPlay: false)
                    }
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    // MARK: - Playlist Row Building Blocks
    
    private func playlistHeader(_ playlist: Playlist) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if let badge = playlist.finalsBadgeAssetName {
                Image(badge)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
            } else {
                Image(systemName: "music.note.list")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(playlist.categoryAccent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(playlist.categoryAccent.opacity(0.16)))
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.headline)
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                let songCount = playlist.entries.filter { $0.entryType == .track }.count
                Text("\(songCount) \(songCount == 1 ? "song" : "songs")")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private func playlistActions(_ playlist: Playlist) -> some View {
        HStack(spacing: 10) {
            Button(action: {
                queue.loadPlaylist(playlist, autoPlay: true)
            }) {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(playlist.categoryAccent)
            }
            .buttonStyle(.plain)
            .help("Play playlist")
            .accessibilityLabel("Play \(playlist.name)")
            
            Menu {
                Button {
                    playlistForAddingSong = playlist
                } label: {
                    Label("Add Song...", systemImage: "plus.circle")
                }
                
                Button {
                    queue.loadPlaylist(playlist, autoPlay: false)
                } label: {
                    Label("Load into Queue", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                
                Button {
                    playlistToRename = playlist
                    renameText = playlist.name
                    isShowingRenameAlert = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                
                Divider()
                
                Button(role: .destructive) {
                    requestDeletePlaylist(playlist)
                } label: {
                    Label("Delete Playlist", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Playlist actions")
            .accessibilityLabel("More actions for \(playlist.name)")
        }
    }
}

#Preview {
    PlaylistsView()
        .modelContainer(PreviewPlaylists.container)
        .preferredColorScheme(.dark)
}

@MainActor
private enum PreviewPlaylists {
    static let container: ModelContainer = {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(
            for: Track.self, Playlist.self, PlaylistEntry.self,
            configurations: configuration
        )
        let context = container.mainContext
        
        let waltz = Track(title: "Slow Waltz Demo", artist: "Demo", danceType: .waltz)
        let samba = Track(title: "Samba Demo", artist: "Demo", danceType: .samba)
        let salsa = Track(title: "Salsa Demo", artist: "Demo", danceType: .salsa)
        [waltz, samba, salsa].forEach(context.insert)
        
        context.insert(Playlist(
            name: "Standard Final",
            isCompetitionFinal: true,
            entries: [PlaylistEntry(orderIndex: 0, track: waltz)]
        ))
        context.insert(Playlist(
            name: "Latin Final",
            isCompetitionFinal: true,
            entries: [PlaylistEntry(orderIndex: 0, track: samba)]
        ))
        context.insert(Playlist(
            name: "Social Mix",
            entries: [PlaylistEntry(orderIndex: 0, track: salsa)]
        ))
        
        return container
    }()
}
