//
//  SettingsView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Calm, grouped Setup & Studio Settings aligned with the redesigned Player.
//

import SwiftUI
import SwiftData

public struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var allTracks: [Track]
    
    @Bindable private var store = SettingsStore.shared
    @Bindable private var recognition = SongIdentificationService.shared
    @Binding var settings: PlayerSettings
    private let showsDoneButton: Bool
    private let onDismiss: (() -> Void)?
    
    @State private var showClearAllSongsConfirmation = false
    @State private var showClearSuccessAlert = false
    @State private var clearedCount = 0
    @State private var showMPMAuditSheet = false
    @State private var showLibraryImportDirectly = false
    @State private var showRecognitionConfirmation = false
    @State private var showRecentlyIdentified = false
    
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
    
    public init(
        settings: Binding<PlayerSettings>? = nil,
        showsDoneButton: Bool = false,
        onDismiss: (() -> Void)? = nil
    ) {
        if let settings = settings {
            self._settings = settings
        } else {
            self._settings = Binding(
                get: { SettingsStore.shared.settings },
                set: { SettingsStore.shared.settings = $0 }
            )
        }
        self.showsDoneButton = showsDoneButton
        self.onDismiss = onDismiss
    }
    
    public var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: isCompact ? 20 : 24) {
                libraryAndToolsSection
                
                tournamentAndBreaksSection
                
                countingSection
            }
            .padding(.horizontal, isCompact ? 16 : 28)
            .padding(.vertical, isCompact ? 16 : 24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color(white: 0.08).ignoresSafeArea())
        .sheet(isPresented: $showMPMAuditSheet) {
            MPMTempoAuditSheet(tracks: allTracks)
        }
        .sheet(isPresented: $showLibraryImportDirectly) {
            NavigationStack {
                LibraryView(
                    isModal: true,
                    autoTriggerImport: true,
                    onImportFinished: { showLibraryImportDirectly = false }
                )
            }
            #if os(macOS)
            .frame(minWidth: 700, minHeight: 550)
            #endif
        }
        .navigationTitle("Setup")
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if let onDismiss {
                            onDismiss()
                        } else {
                            dismiss()
                        }
                    }
                    .keyboardShortcut(.cancelAction)
                }
            }
        }
        .confirmationDialog(
            "Remove All Registered Songs?",
            isPresented: $showClearAllSongsConfirmation,
            titleVisibility: .visible
        ) {
            Button("Remove All \(allTracks.count) Songs", role: .destructive) {
                clearAllSongs()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Clears all song registrations from the app's internal lists. Your original audio files on disk and iCloud Drive stay untouched.")
        }
        .alert("Songs Removed", isPresented: $showClearSuccessAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Removed \(clearedCount) song(s) from the internal database. Original files remain safe on disk.")
        }
    }
    
    // MARK: - 1. Library & Tools
    
    private var libraryAndToolsSection: some View {
        let unidentified = allTracks.filter { $0.identifiedAt == nil }.count
        let identifiedCount = allTracks.count - unidentified
        
        return settingsGroup("Library & Tools") {
            // Music Catalog & Import
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Music Catalog")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("\(allTracks.count) \(allTracks.count == 1 ? "track" : "tracks") registered across all dance buckets")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer(minLength: 8)
                
                Button {
                    showLibraryImportDirectly = true
                } label: {
                    Label(isCompact ? "Import" : "Import Files", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
            }
            
            sectionDivider
            
            // Song Recognition
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Song Recognition")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)
                        Text("Matches unidentified tracks via Shazam & Deezer for title, artist and cover.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer(minLength: 8)
                    
                    if recognition.isRunning {
                        Button(role: .cancel) {
                            recognition.cancel()
                        } label: {
                            Text("Cancel")
                                .font(.subheadline.weight(.medium))
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button {
                            showRecognitionConfirmation = true
                        } label: {
                            Text(unidentified == 0 ? "Up to date" : "Identify (\(unidentified))")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .disabled(unidentified == 0)
                    }
                }
                
                if recognition.isRunning {
                    ProgressView(
                        value: Double(recognition.completed),
                        total: Double(max(1, recognition.total))
                    )
                    .tint(.accentColor)
                    
                    HStack(spacing: 8) {
                        Text("\(recognition.completed) of \(recognition.total)")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(recognition.currentTrackTitle ?? "")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                
                if recognition.completed > 0 {
                    HStack(spacing: 14) {
                        recognitionCountBadge(recognition.identifiedCount, label: "identified", icon: "checkmark.circle.fill", color: .green)
                        recognitionCountBadge(recognition.notFoundCount, label: "no match", icon: "questionmark.circle.fill", color: .orange)
                        recognitionCountBadge(recognition.failedCount, label: "failed", icon: "exclamationmark.triangle.fill", color: .red)
                        Spacer(minLength: 0)
                    }
                    
                    if !recognition.recentResults.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(recognition.recentResults.prefix(5))) { result in
                                recognitionResultRow(result)
                            }
                        }
                    }
                }
                
                if let error = recognition.lastError {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                
                if identifiedCount > 0 {
                    DisclosureGroup("Recently identified (\(identifiedCount))", isExpanded: $showRecentlyIdentified) {
                        recentlyIdentifiedList
                            .padding(.top, 6)
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            .confirmationDialog(
                "Identify songs with Shazam?",
                isPresented: $showRecognitionConfirmation,
                titleVisibility: .visible
            ) {
                Button("Identify \(unidentified) songs") {
                    recognition.start(tracks: allTracks, context: modelContext)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Matched tracks update their title, artist and cover artwork. Already identified songs are skipped.")
            }
            
            sectionDivider
            
            // MPM Tempo Check
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MPM Tempo Audit")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Checks for missing or swapped MPM/BPM values and syncs MP3 tags.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer(minLength: 8)
                
                Button {
                    showMPMAuditSheet = true
                } label: {
                    Text("Check MPM")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                .disabled(allTracks.isEmpty)
            }
            
            sectionDivider
            
            // Reset Library
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Clear Library")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Removes song entries from DancePlayer; original audio files stay safe on disk.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer(minLength: 8)
                
                Button(role: .destructive) {
                    showClearAllSongsConfirmation = true
                } label: {
                    Text("Remove All")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .disabled(allTracks.isEmpty)
            }
        }
    }
    
    // MARK: - 2. Tournament & Breaks
    
    private var tournamentAndBreaksSection: some View {
        settingsGroup("Tournament & Breaks") {
            Toggle(isOn: $store.settings.wdsfTimedMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Timed Competition Mode")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Fades out tracks automatically at the regulation playtime.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .toggleStyle(.switch)
            .onChange(of: store.settings.wdsfTimedMode) { _, newVal in
                AudioEngineService.shared.wdsfTimedMode = newVal
            }
            
            if store.settings.wdsfTimedMode {
                sectionDivider
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Target Playtime")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                        Spacer()
                        Text("\(Int(store.settings.targetPlaytimeSec)) s")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $store.settings.targetPlaytimeSec, in: 45...180, step: 5)
                        .onChange(of: store.settings.targetPlaytimeSec) { _, newVal in
                            AudioEngineService.shared.targetPlaytimeSec = newVal
                        }
                }
                
                sectionDivider
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Fade-Out Duration")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                        Spacer()
                        Text("\(Int(store.settings.fadeDurationSec)) s")
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    Slider(value: $store.settings.fadeDurationSec, in: 2...10, step: 1)
                        .onChange(of: store.settings.fadeDurationSec) { _, newVal in
                            AudioEngineService.shared.fadeDurationSec = newVal
                        }
                }
            }
            
            sectionDivider
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Default Heat Break")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(Int(store.settings.breakDurationSec)) s")
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Slider(value: $store.settings.breakDurationSec, in: 5...60, step: 5)
            }
            
            sectionDivider
            
            Toggle(isOn: $store.settings.announcementEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Spoken Dance Announcements")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Announces the next dance before playback starts.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .toggleStyle(.switch)
        }
    }
    
    // MARK: - 3. Counting
    
    private var countingSection: some View {
        settingsGroup("Counting") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Default Audio Mode")
                    .font(.body.weight(.semibold))
                    .foregroundColor(.white)
                
                Picker("Counting Mode", selection: $store.settings.audioCountMode) {
                    ForEach(AudioCountMode.allCases) { mode in
                        if isCompact {
                            Image(systemName: mode.iconName)
                                .accessibilityLabel(mode.displayName)
                                .tag(mode)
                        } else {
                            Label(mode.displayName, systemImage: mode.iconName)
                                .tag(mode)
                        }
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                
                Text("Mixer balance, volume and tap latency can be adjusted directly in the Player's Count panel.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            sectionDivider
            
            Toggle(isOn: $store.settings.hapticFeedbackEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haptic Beat Vibration")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Vibrates on rhythmic count beats and downbeats (iPhone).")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .toggleStyle(.switch)
        }
    }
    
    // MARK: - Helpers
    
    private func settingsGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)
            
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(white: 0.125))
            )
        }
    }
    
    private var sectionDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
    }
    
    private func recognitionCountBadge(_ count: Int, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.caption2)
            Text("\(count)")
                .font(.caption2.monospacedDigit().bold())
            Text(label)
                .font(.caption2)
        }
        .foregroundColor(color)
    }
    
    private func recognitionStatusColor(_ kind: RecognitionResult.Kind) -> Color {
        switch kind {
        case .identified: return .green
        case .notFound: return .orange
        case .failed: return .red
        }
    }
    
    private func recognitionStatusIcon(_ kind: RecognitionResult.Kind) -> String {
        switch kind {
        case .identified: return "checkmark.circle.fill"
        case .notFound: return "questionmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }
    
    private func recognitionResultRow(_ result: RecognitionResult) -> some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                TrackArtworkView(data: result.artworkData, danceType: result.danceType, size: 32, isHeuristic: result.isHeuristic)
                
                Image(systemName: recognitionStatusIcon(result.kind))
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .padding(2)
                    .background(Circle().fill(recognitionStatusColor(result.kind)))
                    .offset(x: 2, y: 2)
            }
            
            VStack(alignment: .leading, spacing: 1) {
                Text(result.originalTitle)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                
                if result.kind == .identified, let matched = result.matchedTitle {
                    Text("→ \(matched)\(result.matchedArtist.map { " · \($0)" } ?? "")")
                        .font(.caption2)
                        .foregroundColor(.green.opacity(0.9))
                        .lineLimit(1)
                } else if let detail = result.detail {
                    Text(detail)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
            
            Spacer(minLength: 0)
        }
    }
    
    private var recentlyIdentifiedList: some View {
        let identified = allTracks
            .filter { $0.identifiedAt != nil }
            .sorted { ($0.identifiedAt ?? .distantPast) > ($1.identifiedAt ?? .distantPast) }
        
        return VStack(alignment: .leading, spacing: 8) {
            Text("? = matched from title metadata (Deezer), not by audio")
                .font(.caption2)
                .foregroundColor(.secondary)
            
            ForEach(Array(identified.prefix(5))) { track in
                HStack(spacing: 10) {
                    TrackArtworkView(data: track.artworkData, danceType: track.danceType, size: 32, isHeuristic: track.isHeuristicIdentification)
                    
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(.caption.weight(.medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        
                        Text(track.artist)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer(minLength: 0)
                }
            }
        }
    }
    
    private func clearAllSongs() {
        let count = allTracks.count
        
        AudioEngineService.shared.stop()
        QueueController.shared.clearQueue()
        RhythmicCountingService.shared.reset()
        
        for track in allTracks {
            modelContext.delete(track)
        }
        try? modelContext.save()
        self.clearedCount = count
        self.showClearSuccessAlert = true
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: [Track.self, Playlist.self], inMemory: true)
        .frame(width: 820, height: 900)
        .preferredColorScheme(.dark)
}
