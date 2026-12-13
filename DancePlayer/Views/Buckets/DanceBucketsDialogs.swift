//
//  DanceBucketsDialogs.swift
//  DancePlayer
//
//  Dialog, alert and sheet chain for DanceBucketsView.
//
//  Why this lives in its own file: DanceBucketsView.swift sits at the SwiftUI
//  type-checker's expression limit. Xcode's design-time preview instrumentation
//  multiplies the cost of every modifier applied to a view body, and a chain of
//  ~20 dialogs/sheets/alerts pushed that file over the limit ("unable to
//  type-check this expression in reasonable time"). View bodies in *other* files
//  are not instrumented, so the chain is cheap here.
//

import SwiftUI
import SwiftData

struct DanceBucketsDialogs: ViewModifier {
    // Duplicate cleanup
    @Binding var showRemoveDuplicatesConfirmation: Bool
    let duplicateTracksCount: Int
    let removeDuplicates: () -> Void
    
    @Binding var showDuplicatesRemovedAlert: Bool
    let removedDuplicatesCount: Int
    
    // Remove all registered songs
    @Binding var showClearAllSongsConfirmation: Bool
    let allTracksCount: Int
    let removeAllSongs: () -> Void
    
    @Binding var showClearSuccessAlert: Bool
    let clearedSongsCount: Int
    
    // Single song removal
    @Binding var showSingleDeleteConfirmation: Bool
    @Binding var trackToDelete: Track?
    let deleteSingleTrack: (Track) -> Void
    
    // Batch removal
    @Binding var showBatchDeleteConfirmation: Bool
    let selectedTracksCount: Int
    let deleteSelectedTracks: () -> Void
    
    // Playlist creation
    @Binding var showCreatePlaylistAlert: Bool
    @Binding var newPlaylistName: String
    let hasSelection: Bool
    let createPlaylist: (String) -> Void
    
    // Sheets
    @Binding var showLibrarySheet: Bool
    @Binding var showGenerateFinalSheet: Bool
    @Binding var showPlaylistPickerSheet: Bool
    let tracksToAdd: [Track]
    let allPlaylists: [Playlist]
    let addToPlaylist: (Playlist) -> Void
    
    // Success feedback
    @Binding var showActionSuccessAlert: Bool
    let playlistActionSuccessMessage: String
    
    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Remove Duplicate Registrations?",
                isPresented: $showRemoveDuplicatesConfirmation,
                titleVisibility: .visible
            ) {
                Button("Remove \(duplicateTracksCount) Duplicate(s)", role: .destructive) {
                    removeDuplicates()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will scan internal dance lists and remove repeated registrations of the same song, keeping one primary entry.\n\nNote: Audio files on disk or iCloud Drive will NOT be deleted or touched.")
            }
            .alert("Duplicates Removed", isPresented: $showDuplicatesRemovedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Successfully removed \(removedDuplicatesCount) duplicate registration(s) from your internal dance lists. Original files remain untouched.")
            }
            .confirmationDialog(
                "Remove All Registered Songs?",
                isPresented: $showClearAllSongsConfirmation,
                titleVisibility: .visible
            ) {
                Button("Remove All \(allTracksCount) Songs", role: .destructive) {
                    removeAllSongs()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will clear all song registrations from your dance buckets.\n\nNote: Original files on disk or iCloud Drive will NOT be deleted.")
            }
            .alert("All Songs Removed", isPresented: $showClearSuccessAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Successfully removed \(clearedSongsCount) song(s) from internal dance lists. Your original files remain safe on disk.")
            }
            .confirmationDialog(
                "Remove Song from DancePlayer?",
                isPresented: $showSingleDeleteConfirmation,
                titleVisibility: .visible
            ) {
                if let track = trackToDelete {
                    Button("Remove '\(track.title)'", role: .destructive) {
                        deleteSingleTrack(track)
                    }
                }
                Button("Cancel", role: .cancel) {
                    trackToDelete = nil
                }
            } message: {
                if let track = trackToDelete {
                    Text("Are you sure you want to remove '\(track.title)' from DancePlayer's internal library?\n\nSafety Guarantee: Your original audio file in iCloud Drive or local disk will NOT be deleted or modified.")
                } else {
                    Text("Remove this song from the app's internal library?\n\nSafety Guarantee: Your original audio file will NOT be deleted.")
                }
            }
            .confirmationDialog(
                "Remove \(selectedTracksCount) Selected Song(s)?",
                isPresented: $showBatchDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Remove \(selectedTracksCount) Song(s)", role: .destructive) {
                    deleteSelectedTracks()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This will remove the \(selectedTracksCount) selected song(s) from DancePlayer's internal buckets and playlists.\n\nSafety Guarantee: Your original audio files in iCloud Drive or local disk will NOT be deleted or modified.")
            }
            .alert("Create New Playlist", isPresented: $showCreatePlaylistAlert) {
                TextField("Playlist Name (e.g. My Training Mix)", text: $newPlaylistName)
                Button("Cancel", role: .cancel) {
                    newPlaylistName = ""
                }
                Button(hasSelection ? "Create with \(selectedTracksCount) Songs" : "Create") {
                    createPlaylist(newPlaylistName)
                }
            } message: {
                Text(hasSelection ? "Enter a name for the new playlist. The \(selectedTracksCount) selected song(s) will be added automatically." : "Enter a name for the new playlist.")
            }
            .sheet(isPresented: $showGenerateFinalSheet) {
                GenerateFinalSheet()
            }
            .sheet(isPresented: $showLibrarySheet) {
                LibraryView(
                    isModal: true,
                    autoTriggerImport: true,
                    onImportFinished: { showLibrarySheet = false }
                )
                #if os(macOS)
                .frame(minWidth: 720, idealWidth: 860, minHeight: 560, idealHeight: 700)
                #endif
            }
            .sheet(isPresented: $showPlaylistPickerSheet) {
                AddToPlaylistSheet(
                    tracksToAdd: tracksToAdd,
                    allPlaylists: allPlaylists,
                    onSelectPlaylist: { playlist in
                        addToPlaylist(playlist)
                    },
                    onCreateNew: {
                        newPlaylistName = ""
                        showCreatePlaylistAlert = true
                    }
                )
            }
            .alert("Playlist Updated", isPresented: $showActionSuccessAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(playlistActionSuccessMessage)
            }
    }
}
