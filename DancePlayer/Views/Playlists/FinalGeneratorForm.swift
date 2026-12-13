//
//  FinalGeneratorForm.swift
//  DancePlayer
//
//  Builds a competition final from the library. A final is nothing more than an
//  ordered sequence of songs: breaks, announcements and pacing are player
//  settings, so this form only asks what actually shapes the content.
//
//  Used in two places: inline in "Playlists & Finals" and as a sheet opened from
//  the bucket browser, so both hosts share one implementation.
//

import SwiftUI
import SwiftData

struct FinalGeneratorForm: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Track.title) private var allTracks: [Track]
    
    @State private var playlistNameInput: String = ""
    @State private var selectedDiscipline: CompetitionFinalsGenerator.Discipline = .latin
    @State private var heatsCount: Int = 1
    @State private var minRating: Int = 0
    @State private var isShowingMultiHeatConfirmation = false
    @State private var generationErrorMessage: String?
    
    /// Called after the playlist was created and loaded into the queue.
    var onGenerated: ((Playlist) -> Void)?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Playlist Name (e.g. Adult Latin Final)", text: $playlistNameInput)
                .textFieldStyle(.roundedBorder)
            
            Picker("Discipline", selection: $selectedDiscipline) {
                Text("Latin Final (5 Dances)").tag(CompetitionFinalsGenerator.Discipline.latin)
                Text("Standard Final (5 Dances)").tag(CompetitionFinalsGenerator.Discipline.standard)
            }
            .pickerStyle(.segmented)
            
            HStack(spacing: 20) {
                Stepper("Heats: \(heatsCount)", value: $heatsCount, in: 1...5)
                    .font(.subheadline)
                
                Picker("Min Rating", selection: $minRating) {
                    Text("Any").tag(0)
                    Text("3★+").tag(3)
                    Text("4★+").tag(4)
                    Text("5★").tag(5)
                }
                .pickerStyle(.menu)
            }
            
            Button(action: onGenerateFinalClicked) {
                Label("Generate Final", systemImage: "sparkles")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.yellow)
            .foregroundColor(.black)
        }
        .padding(.vertical, 8)
        .confirmationDialog(
            "Song Selection for \(heatsCount) Heats",
            isPresented: $isShowingMultiHeatConfirmation,
            titleVisibility: .visible
        ) {
            Button("Same Song for All Heats") {
                generateAndQueueFinal(sameSongForAllHeats: true)
            }
            Button("Pick Random Songs per Heat") {
                generateAndQueueFinal(sameSongForAllHeats: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Would you like each heat in a dance to use the same song, or should a different random song be picked for every heat?")
        }
        .alert(
            "Cannot Create Final",
            isPresented: Binding(
                get: { generationErrorMessage != nil },
                set: { if !$0 { generationErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(generationErrorMessage ?? "")
        }
    }
    
    private func onGenerateFinalClicked() {
        if heatsCount > 1 {
            isShowingMultiHeatConfirmation = true
        } else {
            generateAndQueueFinal(sameSongForAllHeats: true)
        }
    }
    
    private func generateAndQueueFinal(sameSongForAllHeats: Bool) {
        do {
            let finalPlaylist = try CompetitionFinalsGenerator.shared.generateFinal(
                name: playlistNameInput.isEmpty ? nil : playlistNameInput,
                discipline: selectedDiscipline,
                availableTracks: allTracks,
                minRating: minRating,
                heatsCount: heatsCount,
                sameSongForAllHeats: sameSongForAllHeats
            )
            
            modelContext.insert(finalPlaylist)
            // Load into the queue without starting playback: the player decides pacing.
            QueueController.shared.loadPlaylist(finalPlaylist, autoPlay: false)
            playlistNameInput = ""
            onGenerated?(finalPlaylist)
        } catch {
            generationErrorMessage = error.localizedDescription
        }
    }
}

/// Sheet host so the bucket browser can create a final without leaving the library.
struct GenerateFinalSheet: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                FinalGeneratorForm { _ in
                    dismiss()
                }
                .padding()
            }
            .navigationTitle("Generate Final")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 300)
        #endif
    }
}
