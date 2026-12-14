//
//  LibraryView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  SwiftData-backed music library with iCloud Drive import, dance filtering, and star ratings.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import AVFoundation

public struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Track.title) private var allTracks: [Track]
    
    private let isModal: Bool
    private let autoTriggerImport: Bool
    private let onImportFinished: (() -> Void)?
    
    // In-library audio preview player (isolated from main app queue/player)
    @State private var previewPlayer: AVAudioPlayer? = nil
    @State private var playingTrackID: UUID? = nil
    @State private var isPreviewPlaying: Bool = false
    @State private var previewProgressTimer: Timer? = nil
    @State private var previewCurrentTime: TimeInterval = 0.0
    @State private var previewDuration: TimeInterval = 0.0
    @State private var previewTrackTitle: String = ""
    @State private var previewTrackArtist: String = ""
    @State private var previewDanceType: DanceType = .other
    
    @State private var selectedCategory: DanceCategory? = nil
    @State private var selectedDanceType: DanceType? = nil
    @State private var selectedRatingFilter: Int = 0 // 0 = all
    @State private var searchText: String = ""
    @State private var showFileImporter = false
    @State private var isImporting = false
    @State private var importProgressText = ""
    @State private var showImportSummarySheet = false
    @State private var lastImportSummary: [DanceType: [String]] = [:]
    @State private var skippedDuplicatesCount: Int = 0
    @State private var skippedLowRatingCount: Int = 0
    
    // Duplicate removal feedback state
    @State private var showRemoveDuplicatesConfirmation = false
    @State private var showDuplicatesRemovedAlert = false
    @State private var removedDuplicatesCount = 0
    
    // Live animated visualizer state
    @State private var showVisualizer = false
    @State private var currentDroppingItem: DroppedItem? = nil
    @State private var recentDroppedItems: [DroppedItem] = []
    @State private var liveBucketCounts: [DanceType: Int] = [:]
    @State private var totalFilesToImport: Int = 0
    @State private var processedFilesCount: Int = 0
    @State private var isImportAnimationFinished: Bool = false
    
    public init(
        isModal: Bool = false,
        autoTriggerImport: Bool = false,
        onImportFinished: (() -> Void)? = nil
    ) {
        self.isModal = isModal
        self.autoTriggerImport = autoTriggerImport
        self.onImportFinished = onImportFinished
    }
    
    private var duplicateTracksCount: Int {
        // Checks if there are multiple imports of the same audio file registered within our internal dance lists
        var seenHashes = Set<String>()
        var seenDanceKeys = Set<String>()
        var dupCount = 0
        
        for track in allTracks {
            let normTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let normArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            // Internal dance list key: dance bucket + title + artist
            let danceKey = "\(track.danceTypeRaw.lowercased())|\(normTitle)|\(normArtist)"
            let hasValidHash = !track.fileHash.isEmpty
            
            // Duplicate detected if either identical file hash or identical song registered in this dance bucket
            if (hasValidHash && seenHashes.contains(track.fileHash)) || seenDanceKeys.contains(danceKey) {
                dupCount += 1
            } else {
                if hasValidHash {
                    seenHashes.insert(track.fileHash)
                }
                seenDanceKeys.insert(danceKey)
            }
        }
        return dupCount
    }
    
    private var filteredTracks: [Track] {
        allTracks.filter { track in
            let matchesCategory = selectedCategory == nil || track.danceType.category == selectedCategory
            let matchesDanceType = selectedDanceType == nil || track.danceType == selectedDanceType
            let matchesRating = selectedRatingFilter == 0 || track.qualityRating >= selectedRatingFilter
            let matchesSearch = searchText.isEmpty ||
                track.title.localizedCaseInsensitiveContains(searchText) ||
                track.artist.localizedCaseInsensitiveContains(searchText) ||
                track.danceType.rawValue.localizedCaseInsensitiveContains(searchText)
            
            return matchesCategory && matchesDanceType && matchesRating && matchesSearch
        }
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // Filter Bar with Categories & Dance Buckets
            filterBarView
            
            // Track List
            if filteredTracks.isEmpty {
                emptyStateView
            } else {
                List {
                    ForEach(filteredTracks) { track in
                        trackRowView(track)
                            .listRowBackground(Color(white: 0.12))
                            .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                toggleTrackPreview(track)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    modelContext.delete(track)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    track.isFavorite.toggle()
                                } label: {
                                    Label("Favorite", systemImage: track.isFavorite ? "star.slash" : "star.fill")
                                }
                                .tint(.yellow)
                            }
                            .contextMenu {
                                Menu("Change Dance Type") {
                                    Section("WDSF Standard") {
                                        ForEach([DanceType.waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep]) { d in
                                            Button(d.rawValue) {
                                                track.danceType = d
                                            }
                                        }
                                    }
                                    Section("WDSF Latin") {
                                        ForEach([DanceType.samba, .chacha, .rumba, .pasoDoble, .jive]) { d in
                                            Button(d.rawValue) {
                                                track.danceType = d
                                            }
                                        }
                                    }
                                    Section("Social & Other") {
                                        ForEach([DanceType.discofox, .salsa, .bachata, .westCoastSwing, .other]) { d in
                                            Button(d.rawValue) {
                                                track.danceType = d
                                            }
                                        }
                                    }
                                }
                                
                                Button(track.isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                                    track.isFavorite.toggle()
                                }
                                
                                Divider()
                                
                                Button(role: .destructive) {
                                    modelContext.delete(track)
                                } label: {
                                    Label("Delete Track", systemImage: "trash")
                                }
                            }
                    }
                }
                #if os(macOS)
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                #else
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                #endif
                .background { FuturisticBackground() }
            }
            
            // Sticky In-Library Mini Player Bar when previewing a track
            if !previewTrackTitle.isEmpty {
                libraryMiniPlayerBar
            }
        }
        .navigationTitle("Music Library")
        .searchable(text: $searchText, prompt: "Search tracks, artists, or dances...")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // Button to Remove Duplicates
                Button(action: {
                    showRemoveDuplicatesConfirmation = true
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.stack.badge.minus")
                        #if os(macOS)
                        Text("Remove Duplicates")
                        #endif
                    }
                }
                .disabled(duplicateTracksCount == 0)
                .help("Scan library and remove duplicate registered songs")
                
                if !lastImportSummary.isEmpty {
                    Button(action: { showImportSummarySheet = true }) {
                        Label("Import Report", systemImage: "chart.bar.doc.horizontal")
                    }
                }
                
                Button(action: { triggerFileImport() }) {
                    Label("Import Music", systemImage: "plus")
                }
            }
            if isModal {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .confirmationDialog(
            "Remove Duplicate Registrations?",
            isPresented: $showRemoveDuplicatesConfirmation,
            titleVisibility: .visible
        ) {
            Button("Deregister \(duplicateTracksCount) Duplicate(s)", role: .destructive) {
                removeDuplicates()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will scan internal dance lists and deregister repeated imports of the same song, keeping one primary entry.\n\nNote: Your audio files on disk and iCloud Drive will NOT be touched or modified.")
        }
        .alert("Duplicates Removed", isPresented: $showDuplicatesRemovedAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Successfully deregistered \(removedDuplicatesCount) duplicate entry/entries from your internal dance lists. Your original audio files remain untouched.")
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.audio, .folder],
            allowsMultipleSelection: true
        ) { result in
            handleImportResult(result)
        }
        .sheet(isPresented: $showImportSummarySheet) {
            importSummaryView
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showVisualizer) {
            importVisualizerContent
        }
        #else
        .overlay {
            if showVisualizer {
                importVisualizerContent
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        #endif
        .onChange(of: isImportAnimationFinished) { _, finished in
            guard finished, let onImportFinished else { return }
            Task { @MainActor in
                // Let the completion state register briefly, then return to
                // the bucket browser instead of showing the redundant Library.
                try? await Task.sleep(for: .seconds(1))
                onImportFinished()
            }
        }
        .task {
            if autoTriggerImport {
                try? await Task.sleep(nanoseconds: 200_000_000)
                triggerFileImport()
            }
        }
        .onDisappear {
            stopPreview()
        }
    }
    
    private var importVisualizerContent: some View {
        ImportVisualizerView(
            currentItem: currentDroppingItem,
            recentItems: recentDroppedItems,
            bucketCounts: liveBucketCounts,
            isFinished: isImportAnimationFinished,
            totalProcessed: processedFilesCount,
            totalFiles: totalFilesToImport,
            minRatingFilter: selectedRatingFilter,
            onDismiss: {
                withAnimation(.easeOut(duration: 0.3)) {
                    showVisualizer = false
                    currentDroppingItem = nil
                }
            }
        )
    }
    
    // MARK: - Subviews
    
    private var filterBarView: some View {
        VStack(spacing: 8) {
            // Category Selector — scrolls horizontally so the row never forces
            // the whole library wider than an iPhone screen.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                let isAllSelected = selectedCategory == nil && selectedDanceType == nil
                Button("All (\(allTracks.count))") {
                    selectedCategory = nil
                    selectedDanceType = nil
                }
                .font(.caption.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isAllSelected ? Color.blue : Color(white: 0.18))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isAllSelected ? Color.white.opacity(0.4) : Color.white.opacity(0.12), lineWidth: 1)
                )
                
                ForEach(DanceCategory.allCases, id: \.self) { cat in
                    let count = allTracks.filter { $0.danceType.category == cat }.count
                    let isSelected = (selectedCategory == cat && selectedDanceType == nil)
                    Button("\(cat.rawValue) (\(count))") {
                        if selectedCategory == cat {
                            selectedCategory = nil
                        } else {
                            selectedCategory = cat
                        }
                        selectedDanceType = nil
                    }
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(isSelected ? Color.blue : Color(white: 0.18))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isSelected ? Color.white.opacity(0.4) : Color.white.opacity(0.12), lineWidth: 1)
                    )
                }
                
                }
            }
            
            // Dance Buckets Scroll Bar (WDSF 10 + Social)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    let availableDances: [DanceType] = {
                        if let cat = selectedCategory {
                            return DanceType.allCases.filter { $0.category == cat }
                        } else {
                            return DanceType.wdsf10 + [.discofox, .salsa, .bachata, .other]
                        }
                    }()
                    
                    ForEach(availableDances) { dance in
                        let count = allTracks.filter { $0.danceType == dance }.count
                        let isSelected = (selectedDanceType == dance)
                        Button {
                            if selectedDanceType == dance {
                                selectedDanceType = nil
                            } else {
                                selectedDanceType = dance
                                selectedCategory = dance.category
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(dance.abbreviation)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 2)
                                    .background(dance.accentColor)
                                    .foregroundColor(.white)
                                    .cornerRadius(4)
                                
                                Text(dance.rawValue)
                                    .font(.caption.bold())
                                    .foregroundColor(.white)
                                
                                Text("(\(count))")
                                    .font(.caption2.monospacedDigit().bold())
                                    .foregroundColor(.white.opacity(0.75))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(isSelected ? dance.accentColor.opacity(0.35) : Color(white: 0.18))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isSelected ? dance.accentColor : Color.white.opacity(0.15), lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            
            // Star Rating Filter
            HStack(spacing: 8) {
                Text("Min Rating:")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.80))
                
                ForEach([0, 3, 4, 5], id: \.self) { rating in
                    let isSelected = (selectedRatingFilter == rating)
                    Button(rating == 0 ? "Any" : "\(rating)★+") {
                        selectedRatingFilter = rating
                    }
                    .font(.caption2.bold())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(isSelected ? Color.yellow : Color(white: 0.18))
                    .foregroundColor(isSelected ? .black : .white)
                    .cornerRadius(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(isSelected ? Color.yellow : Color.white.opacity(0.14), lineWidth: 1)
                    )
                }
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(white: 0.12))
    }
    
    private func trackRowView(_ track: Track) -> some View {
        let isCurrentTrack = playingTrackID == track.id
        let isPlaying = isCurrentTrack && isPreviewPlaying
        
        return HStack(spacing: 12) {
            Button(action: {
                toggleTrackPreview(track)
            }) {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(isPlaying ? .yellow : track.danceType.accentColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pause preview" : "Play preview")
            
            TrackArtworkView(data: track.artworkData, danceType: track.danceType, size: 34, isHeuristic: track.isHeuristicIdentification)
            
            DanceBadgeView(danceType: track.danceType, isCompact: true)
            
            TrackTitleCell(track: track, isCurrentTrack: isCurrentTrack, isPlaying: isPlaying)
            
            Spacer()
            
            StarRatingView(track: track, font: .caption2)
            
            Text(formatPlaybackTime(track.durationSec))
                .font(.caption2.monospacedDigit())
                .foregroundColor(.white.opacity(0.70))
                .frame(width: 40, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            Text("No Dance Tracks Found")
                .font(.title3.bold())
                .foregroundColor(.white)
            
            Text("Import your music files or folders directly from iCloud Drive or local storage.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Button(action: { triggerFileImport() }) {
                Label("Import from Files / iCloud", systemImage: "icloud.and.arrow.down")
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { FuturisticBackground() }
    }
    
    // MARK: - Import Handling
    
    private func triggerFileImport() {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .folder]
        panel.prompt = "Import Music"
        panel.message = "Select audio files or folders to import into DancePlayer"
        
        if panel.runModal() == .OK {
            handleImportResult(.success(panel.urls))
        }
        #else
        showFileImporter = true
        #endif
    }
    
    private func handleImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            isImporting = true
            importProgressText = "Scanning files..."
            
            // Initialize live bucket counts from database
            var initialCounts: [DanceType: Int] = [:]
            for d in DanceType.allCases {
                initialCounts[d] = allTracks.filter { $0.danceType == d }.count
            }
            self.liveBucketCounts = initialCounts
            self.recentDroppedItems = []
            self.isImportAnimationFinished = false
            self.processedFilesCount = 0
            self.skippedDuplicatesCount = 0
            self.skippedLowRatingCount = 0
            
            // Capture existing tracks snapshot on MainActor to avoid cross-actor SwiftData faults
            struct TrackDedupeRecord: Sendable {
                let fileHash: String
                let danceType: DanceType
                let title: String
                let artist: String
            }
            let existingTrackRecords: [TrackDedupeRecord] = allTracks.map {
                TrackDedupeRecord(
                    fileHash: $0.fileHash,
                    danceType: $0.danceType,
                    title: $0.title.trimmingCharacters(in: .whitespacesAndNewlines),
                    artist: $0.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
            
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                self.showVisualizer = true
            }
            
            let currentMinRatingFilter = selectedRatingFilter
            
            Task {
                var summary: [DanceType: [String]] = [:]
                var allAudioFiles: [URL] = []
                
                // Keep security scoped access active for all root folders until import is completely finished
                var rootScopesToRelease: [URL] = []
                for rootURL in urls {
                    if rootURL.startAccessingSecurityScopedResource() {
                        rootScopesToRelease.append(rootURL)
                    }
                    
                    var isDir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue {
                        let enumerator = FileManager.default.enumerator(
                            at: rootURL,
                            includingPropertiesForKeys: [.isRegularFileKey],
                            options: [.skipsHiddenFiles]
                        )
                        while let file = enumerator?.nextObject() as? URL {
                            if ["mp3", "m4a", "wav", "aif", "flac", "aac"].contains(file.pathExtension.lowercased()) {
                                allAudioFiles.append(file)
                            }
                        }
                    } else {
                        allAudioFiles.append(rootURL)
                    }
                }
                defer {
                    for root in rootScopesToRelease {
                        root.stopAccessingSecurityScopedResource()
                    }
                }
                
                await MainActor.run {
                    self.totalFilesToImport = allAudioFiles.count
                }
                
                var importedHashesInCurrentBatch = Set<String>()
                var importedKeysInCurrentBatch = Set<String>()
                
                for (fileIndex, fileURL) in allAudioFiles.enumerated() {
                    let filename = fileURL.lastPathComponent
                    let trackID = UUID()
                    
                    // Activate file-level security scope if available
                    let didAccessFile = fileURL.startAccessingSecurityScopedResource()
                    let bookmark = FileAccessService.shared.createBookmarkData(for: fileURL)
                    
                    // 1. Cache-First: Safely copy into app sandbox cache
                    let cachedURL: URL?
                    do {
                        cachedURL = try await AudioCacheManager.shared.getOrCacheAudioFile(from: fileURL, trackID: trackID)
                    } catch {
                        debugLog("Caching failed for \(fileURL.lastPathComponent): \(error)")
                        cachedURL = nil
                    }
                    
                    if didAccessFile {
                        fileURL.stopAccessingSecurityScopedResource()
                    }
                    
                    let workingURL = cachedURL ?? fileURL
                    let hash = AudioCacheManager.shared.computeFileHash(for: workingURL)
                    let meta = await TagExtractionService.shared.extractMetadata(from: workingURL, fallbackURL: fileURL)
                    
                    let normTitle = meta.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let normArtist = meta.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let isArtistKnown = !normArtist.isEmpty && normArtist != "unknown artist" && normArtist != "unknown"
                    let dedupeKey = isArtistKnown 
                        ? "\(meta.danceType.rawValue.lowercased())|\(normTitle)|\(normArtist)"
                        : "\(meta.danceType.rawValue.lowercased())|\(normTitle)|\(filename.lowercased())"
                    
                    // Check duplicate against existing tracks in SwiftData and tracks added in current batch
                    let matchesExistingHash = !hash.isEmpty && existingTrackRecords.contains { $0.fileHash == hash }
                    let matchesExistingMeta = !normTitle.isEmpty && existingTrackRecords.contains { existing in
                        guard existing.danceType == meta.danceType else { return false }
                        let titleMatches = existing.title.caseInsensitiveCompare(meta.title.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                        if isArtistKnown {
                            let artistMatches = existing.artist.caseInsensitiveCompare(meta.artist.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
                            return titleMatches && artistMatches
                        } else {
                            // If artist is unknown, don't falsely collide songs that have common titles unless fileHash matches
                            return titleMatches && (existing.fileHash == hash && !hash.isEmpty)
                        }
                    }
                    let matchesBatchHash = !hash.isEmpty && importedHashesInCurrentBatch.contains(hash)
                    let matchesBatchMeta = !normTitle.isEmpty && importedKeysInCurrentBatch.contains(dedupeKey)
                    
                    let isDuplicate = matchesExistingHash || matchesExistingMeta || matchesBatchHash || matchesBatchMeta
                    
                    let isBelowMinRating = currentMinRatingFilter > 0 && meta.qualityRating < currentMinRatingFilter
                    
                    let dropped = DroppedItem(
                        filename: filename,
                        title: meta.title,
                        artist: meta.artist,
                        danceType: meta.danceType,
                        detectedPrefix: meta.danceType.abbreviation,
                        bpm: meta.bpm,
                        qualityRating: meta.qualityRating,
                        isDuplicate: isDuplicate,
                        isBelowMinRating: isBelowMinRating
                    )
                    
                    if isDuplicate {
                        // Skip duplicate import to ensure database cleanliness
                        await MainActor.run {
                            self.skippedDuplicatesCount += 1
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                self.currentDroppingItem = dropped
                                self.processedFilesCount = fileIndex + 1
                            }
                        }
                        try? await Task.sleep(nanoseconds: 120_000_000)
                        continue
                    }
                    
                    if isBelowMinRating {
                        // Skip tracks that do not meet the minimum quality rating requirement
                        await MainActor.run {
                            self.skippedLowRatingCount += 1
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                self.currentDroppingItem = dropped
                                self.processedFilesCount = fileIndex + 1
                            }
                        }
                        try? await Task.sleep(nanoseconds: 120_000_000)
                        continue
                    }
                    
                    let relativePath: String?
                    if cachedURL != nil {
                        relativePath = AudioCacheManager.shared.cacheRelativePath(for: trackID, fileExtension: fileURL.pathExtension)
                    } else {
                        relativePath = nil
                    }
                    
                    // Predict Candidate Beat 1
                    let candidateBeat1 = DownbeatDetectionService.shared.detectCandidateBeat1(
                        in: workingURL,
                        danceType: meta.danceType,
                        nominalBPM: meta.bpm
                    )
                    
                    if !hash.isEmpty {
                        importedHashesInCurrentBatch.insert(hash)
                    }
                    if !dedupeKey.isEmpty {
                        importedKeysInCurrentBatch.insert(dedupeKey)
                    }
                    
                    let initialBeat1s: [Double]
                    if !meta.beat1Timestamps.isEmpty {
                        initialBeat1s = meta.beat1Timestamps
                    } else if candidateBeat1 > 0 {
                        initialBeat1s = [candidateBeat1]
                    } else {
                        initialBeat1s = []
                    }
                    let primaryBeat1 = initialBeat1s.first ?? candidateBeat1
                    
                    await MainActor.run {
                        let track = Track(
                            id: trackID,
                            title: meta.title,
                            artist: meta.artist,
                            danceType: meta.danceType,
                            bpm: meta.bpm,
                            qualityRating: meta.qualityRating,
                            rhythmRating: 0,
                            cueStartSec: 0.0,
                            targetPlaytimeSec: 90.0,
                            beat1OffsetSec: primaryBeat1,
                            tappedBeat1s: initialBeat1s,
                            bookmarkData: bookmark,
                            localCacheRelativePath: relativePath,
                            fileHash: hash,
                            durationSec: meta.durationSec
                        )
                        
                        modelContext.insert(track)
                        do {
                            try modelContext.save()
                        } catch {
                            debugLog("CRITICAL: SwiftData save failed for \(track.title): \(error)")
                        }
                        
                        if summary[meta.danceType] == nil {
                            summary[meta.danceType] = []
                        }
                        summary[meta.danceType]?.append(track.title)
                        
                        // Animate item drop into bucket
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                            self.currentDroppingItem = dropped
                            self.recentDroppedItems.insert(dropped, at: 0)
                            if self.recentDroppedItems.count > 6 {
                                self.recentDroppedItems.removeLast()
                            }
                            self.liveBucketCounts[meta.danceType, default: 0] += 1
                            self.processedFilesCount = fileIndex + 1
                        }
                    }
                    
                    // Brief delay so user perceives the dynamic sorting animation
                    try? await Task.sleep(nanoseconds: 180_000_000) // 180ms per file
                }
                
                await MainActor.run {
                    do {
                        try modelContext.save()
                    } catch {
                        debugLog("CRITICAL: SwiftData batch save failed: \(error)")
                    }
                    withAnimation(.easeInOut(duration: 0.4)) {
                        self.isImportAnimationFinished = true
                        self.currentDroppingItem = nil
                    }
                    self.lastImportSummary = summary
                    self.isImporting = false
                }
            }
            
        case .failure(let error):
            debugLog("Import failed: \(error)")
            isImporting = false
            showVisualizer = false
        }
    }
    
    // MARK: - Deduplication Action
    
    private func removeDuplicates() {
        removedDuplicatesCount = LibraryMaintenanceService.removeDuplicates(from: allTracks, in: modelContext)
        showDuplicatesRemovedAlert = true
    }
    // MARK: - Import Summary Modal
    
    private var importSummaryView: some View {
        NavigationStack {
            List {
                Section {
                    let totalImported = lastImportSummary.values.reduce(0) { $0 + $1.count }
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Total Tracks Imported")
                                .font(.headline)
                            Text("\(totalImported) song(s) classified into \(lastImportSummary.keys.count) dance bucket(s)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            if skippedDuplicatesCount > 0 {
                                HStack(spacing: 4) {
                                    Image(systemName: "shield.checkmark.fill")
                                        .foregroundColor(.green)
                                    Text("\(skippedDuplicatesCount) duplicate(s) prevented from importing")
                                        .font(.caption.bold())
                                        .foregroundColor(.orange)
                                }
                                .padding(.top, 2)
                            }
                            
                            if skippedLowRatingCount > 0 {
                                HStack(spacing: 4) {
                                    Image(systemName: "star.slash.fill")
                                        .foregroundColor(.yellow)
                                    Text("\(skippedLowRatingCount) song(s) skipped (below \(selectedRatingFilter)★ filter)")
                                        .font(.caption.bold())
                                        .foregroundColor(.yellow)
                                }
                                .padding(.top, 2)
                            }
                        }
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 36))
                            .foregroundColor(.green)
                    }
                    .padding(.vertical, 4)
                }
                
                ForEach(DanceType.wdsf10 + [.discofox, .salsa, .bachata, .westCoastSwing, .other], id: \.self) { dance in
                    if let songs = lastImportSummary[dance], !songs.isEmpty {
                        Section {
                            ForEach(songs, id: \.self) { songTitle in
                                HStack {
                                    Text(songTitle)
                                        .font(.body)
                                        .lineLimit(1)
                                    Spacer()
                                    DanceBadgeView(danceType: dance, isCompact: true)
                                }
                            }
                        } header: {
                            HStack {
                                Text(dance.rawValue)
                                    .font(.headline)
                                Spacer()
                                Text("\(songs.count) song(s)")
                                    .font(.caption.monospacedDigit())
                            }
                        }
                    }
                }
            }
            .navigationTitle("Import Summary")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        showImportSummarySheet = false
                    }
                }
            }
        }
    }
    
    // MARK: - In-Library Preview Playback (Independent of main app player queue)
    
    private func toggleTrackPreview(_ track: Track) {
        if playingTrackID == track.id {
            if isPreviewPlaying {
                previewPlayer?.pause()
                isPreviewPlaying = false
                stopPreviewTimer()
            } else {
                previewPlayer?.play()
                isPreviewPlaying = true
                startPreviewTimer()
            }
        } else {
            playTrackPreview(track)
        }
    }
    
    private func playTrackPreview(_ track: Track) {
        stopPreview()
        
        Task { @MainActor in
            // Resolve URL: cached or bookmark
            var targetURL: URL? = AudioCacheManager.shared.localCacheURL(for: track)
            
            if targetURL == nil, let bookmarkData = track.bookmarkData {
                if let resolved = FileAccessService.shared.resolveBookmark(from: bookmarkData) {
                    if let cached = try? await AudioCacheManager.shared.getOrCacheAudioFile(from: resolved.url, trackID: track.id) {
                        targetURL = cached
                        track.localCacheRelativePath = AudioCacheManager.shared.cacheRelativePath(for: track.id, fileExtension: resolved.url.pathExtension)
                    } else {
                        targetURL = resolved.url
                    }
                }
            }
            
            guard let url = targetURL else {
                debugLog("Library preview: Could not resolve URL for \(track.title)")
                return
            }
            
            guard let player = await AudioPlayerFactory.preparedPlayer(contentsOf: url) else {
                debugLog("Library preview failed to prepare audio for \(track.title)")
                return
            }
            
            if track.cueStartSec > 0 && track.cueStartSec < player.duration {
                player.currentTime = track.cueStartSec
            }
            player.play()
            
            self.previewPlayer = player
            self.playingTrackID = track.id
            self.isPreviewPlaying = true
            self.previewCurrentTime = player.currentTime
            self.previewDuration = player.duration
            self.previewTrackTitle = track.title
            self.previewTrackArtist = track.artist
            self.previewDanceType = track.danceType
            
            startPreviewTimer()
        }
    }
    
    private func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
        playingTrackID = nil
        isPreviewPlaying = false
        stopPreviewTimer()
        previewCurrentTime = 0.0
        previewDuration = 0.0
        previewTrackTitle = ""
        previewTrackArtist = ""
    }
    
    private func startPreviewTimer() {
        stopPreviewTimer()
        let timer = Timer(timeInterval: 0.25, repeats: true) { _ in
            Task { @MainActor in
                guard let player = self.previewPlayer else { return }
                if player.isPlaying {
                    self.previewCurrentTime = player.currentTime
                } else if !self.isPreviewPlaying {
                    // Paused or finished
                } else if player.currentTime >= player.duration - 0.1 || !player.isPlaying {
                    // Reached end
                    self.stopPreview()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.previewProgressTimer = timer
    }
    
    private func stopPreviewTimer() {
        previewProgressTimer?.invalidate()
        previewProgressTimer = nil
    }
    
    // MARK: - In-Library Mini Player Bar
    
    private var libraryMiniPlayerBar: some View {
        MiniPlayerBar(
            danceType: previewDanceType,
            title: previewTrackTitle,
            artist: previewTrackArtist,
            currentTime: previewCurrentTime,
            duration: previewDuration,
            isPlaying: isPreviewPlaying,
            onPlayPause: {
                if isPreviewPlaying {
                    previewPlayer?.pause()
                    isPreviewPlaying = false
                    stopPreviewTimer()
                } else {
                    previewPlayer?.play()
                    isPreviewPlaying = true
                    startPreviewTimer()
                }
            },
            onStop: { stopPreview() }
        )
    }
}

#Preview {
    LibraryView()
        .preferredColorScheme(.dark)
}
