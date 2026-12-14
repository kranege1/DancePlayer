//
//  DanceBucketsView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Dedicated browser to inspect and scroll through imported songs organized by dance buckets.
//  Conforms to Apple Human Interface Guidelines with clear lists, prominent registration counts, and duplicate removal.
//

import SwiftUI
import SwiftData

/// Bucket browser: category → dance → tracks, plus the entry point for generating
/// a competition final. Dialogs live in `DanceBucketsDialogs.swift`, the generator
/// form in `FinalGeneratorForm.swift`, shared rows in `TrackRowComponents.swift`.
public struct DanceBucketsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Track.title) private var allTracks: [Track]
    @Query(sort: \Playlist.name) private var allPlaylists: [Playlist]
    
    @State private var audioService = AudioEngineService.shared
    @State private var queueController = QueueController.shared
    
    @State private var searchText: String = ""
    @State private var expandedDances: Set<DanceType> = []
    @State private var didInitializeExpandedState: Bool = false
    
    // Duplicate Removal State
    @State private var showRemoveDuplicatesConfirmation = false
    @State private var showDuplicatesRemovedAlert = false
    @State private var removedDuplicatesCount = 0
    
    // Clear All Songs State
    @State private var showClearAllSongsConfirmation = false
    @State private var showClearSuccessAlert = false
    @State private var clearedSongsCount = 0
    
    // Selection & Deletion State
    @State private var isSelectionMode: Bool = false
    @State private var selectedTrackIDs: Set<UUID> = []
    @State private var trackToDelete: Track? = nil
    @State private var showSingleDeleteConfirmation = false
    @State private var showBatchDeleteConfirmation = false
    
    // Playlist Creation & Addition State
    @State private var showCreatePlaylistAlert: Bool = false
    @State private var newPlaylistName: String = ""
    @State private var showPlaylistPickerSheet: Bool = false
    @State private var playlistActionSuccessMessage: String = ""
    @State private var showActionSuccessAlert: Bool = false
    
    // Library sheet (import & maintenance) opened from the toolbar
    @State private var showLibrarySheet: Bool = false
    @State private var showGenerateFinalSheet: Bool = false
    
    public init(initialSearchText: String = "") {
        _searchText = State(initialValue: initialSearchText)
    }
    
    private let standardDances: [DanceType] = [.waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep]
    private let latinDances: [DanceType] = [.samba, .chacha, .rumba, .pasoDoble, .jive]
    private let socialDances: [DanceType] = [.discofox, .salsa, .bachata, .westCoastSwing, .other]
    
    private var duplicateTracksCount: Int {
        var seenHashes = Set<String>()
        var seenDanceKeys = Set<String>()
        var dupCount = 0
        
        for track in allTracks {
            let normTitle = track.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let normArtist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let danceKey = "\(track.danceTypeRaw.lowercased())|\(normTitle)|\(normArtist)"
            let hasValidHash = !track.fileHash.isEmpty
            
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
    
    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// Flat search matches across every bucket: title, artist, dance name or
    /// abbreviation. Search results are deliberately not grouped by bucket.
    private var searchResults: [Track] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        
        return allTracks.filter { track in
            track.title.localizedCaseInsensitiveContains(query) ||
            track.artist.localizedCaseInsensitiveContains(query) ||
            track.danceType.rawValue.localizedCaseInsensitiveContains(query) ||
            track.danceType.abbreviation.localizedCaseInsensitiveContains(query) ||
            track.danceType.category.rawValue.localizedCaseInsensitiveContains(query)
        }
    }
    
    private func tracks(for dance: DanceType) -> [Track] {
        allTracks.filter { track in
            let matchesDance = track.danceType == dance
            let matchesSearch = searchText.isEmpty ||
                track.title.localizedCaseInsensitiveContains(searchText) ||
                track.artist.localizedCaseInsensitiveContains(searchText)
            return matchesDance && matchesSearch
        }
    }
    
    public var body: some View {
        bucketList
            .background { FuturisticBackground(accent: audioService.currentTrackDanceType.accentColor) }
        .navigationTitle("Dance Buckets")
        .searchable(text: $searchText, prompt: "Search within dance buckets...")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // Multi-Select Toggle / Delete Selected Controls
                if isSelectionMode {
                    Button(action: {
                        if selectedTrackIDs.count == allTracks.count {
                            selectedTrackIDs.removeAll()
                        } else {
                            selectedTrackIDs = Set(allTracks.map { $0.id })
                        }
                    }) {
                        Text(selectedTrackIDs.count == allTracks.count ? "Deselect All" : "Select All")
                            .font(.subheadline)
                    }
                    
                    // Add to Playlist (Create New or Add to Existing)
                    Menu {
                        Button(action: {
                            newPlaylistName = ""
                            showCreatePlaylistAlert = true
                        }) {
                            Label(
                                selectedTrackIDs.isEmpty ? "Create New Playlist..." : "Create New Playlist (\(selectedTrackIDs.count))...",
                                systemImage: "plus.rectangle.on.folder"
                            )
                        }
                        
                        Divider()
                        
                        if allPlaylists.isEmpty {
                            Text("No existing playlists")
                        } else {
                            Section("Add to Existing Playlist") {
                                ForEach(allPlaylists) { playlist in
                                    Button(action: {
                                        addSelectedTracks(to: playlist)
                                    }) {
                                        if let badge = playlist.finalsBadgeAssetName {
                                            Label {
                                                Text("\(playlist.name) (\(playlist.entries.count))")
                                            } icon: {
                                                Image(badge)
                                                    .resizable()
                                                    .scaledToFit()
                                                    .frame(width: 22, height: 22)
                                            }
                                        } else {
                                            Label("\(playlist.name) (\(playlist.entries.count))", systemImage: "music.note.list")
                                        }
                                    }
                                }
                            }
                            
                            Divider()
                            
                            Button(action: {
                                showPlaylistPickerSheet = true
                            }) {
                                Label("Browse All Playlists...", systemImage: "rectangle.stack")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "music.note.list")
                            Text("Add to Playlist (\(selectedTrackIDs.count))")
                        }
                    }
                    .disabled(selectedTrackIDs.isEmpty)
                    .help("Create a new playlist or add selected songs to an existing playlist")
                    
                    Button(role: .destructive, action: {
                        showBatchDeleteConfirmation = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "trash.fill")
                            Text("Delete (\(selectedTrackIDs.count))")
                        }
                    }
                    .disabled(selectedTrackIDs.isEmpty)
                    
                    Button("Done") {
                        isSelectionMode = false
                        selectedTrackIDs.removeAll()
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    // Import is the primary action: it opens the Library sheet,
                    // which owns file import, the visualizer and the import report.
                    Button(action: {
                        showLibrarySheet = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.down")
                            #if os(macOS)
                            Text("Import")
                            #endif
                        }
                    }
                    .help("Import music files or folders from iCloud Drive or local storage")
                    .accessibilityLabel("Import music")
                    
                    Button(action: {
                        isSelectionMode = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "checklist")
                            Text("Select")
                        }
                    }
                    .help("Select multiple songs to delete from DancePlayer")
                    
                    // Secondary maintenance lives in one labelled menu instead of
                    // four unlabelled icons that read as sort/refresh actions.
                    Menu {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                collapseAllDances()
                            }
                        }) {
                            Label("Collapse All Dances", systemImage: "arrow.up.and.line.horizontal.and.arrow.down")
                        }
                        
                        Button(action: {
                            try? modelContext.save()
                            collapseAllDances()
                        }) {
                            Label("Refresh Counts", systemImage: "arrow.clockwise")
                        }
                        
                        Divider()
                        
                        Button(action: {
                            showRemoveDuplicatesConfirmation = true
                        }) {
                            Label(
                                duplicateTracksCount == 0
                                    ? "Remove Duplicates"
                                    : "Remove \(duplicateTracksCount) Duplicate(s)",
                                systemImage: "rectangle.stack.badge.minus"
                            )
                        }
                        .disabled(duplicateTracksCount == 0)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .help("View and maintenance options")
                    .accessibilityLabel("View and maintenance options")
                }
            }
        }
        .modifier(DanceBucketsDialogs(
            showRemoveDuplicatesConfirmation: $showRemoveDuplicatesConfirmation,
            duplicateTracksCount: duplicateTracksCount,
            removeDuplicates: removeDuplicates,
            showDuplicatesRemovedAlert: $showDuplicatesRemovedAlert,
            removedDuplicatesCount: removedDuplicatesCount,
            showClearAllSongsConfirmation: $showClearAllSongsConfirmation,
            allTracksCount: allTracks.count,
            removeAllSongs: removeAllSongs,
            showClearSuccessAlert: $showClearSuccessAlert,
            clearedSongsCount: clearedSongsCount,
            showSingleDeleteConfirmation: $showSingleDeleteConfirmation,
            trackToDelete: $trackToDelete,
            deleteSingleTrack: deleteSingleTrack,
            showBatchDeleteConfirmation: $showBatchDeleteConfirmation,
            selectedTracksCount: selectedTrackIDs.count,
            deleteSelectedTracks: deleteSelectedTracks,
            showCreatePlaylistAlert: $showCreatePlaylistAlert,
            newPlaylistName: $newPlaylistName,
            hasSelection: !selectedTrackIDs.isEmpty,
            createPlaylist: { name in createPlaylistWithSelectedTracks(name: name) },
            showLibrarySheet: $showLibrarySheet,
            showGenerateFinalSheet: $showGenerateFinalSheet,
            showPlaylistPickerSheet: $showPlaylistPickerSheet,
            tracksToAdd: allTracks.filter { selectedTrackIDs.contains($0.id) },
            allPlaylists: allPlaylists,
            addToPlaylist: { playlist in addSelectedTracks(to: playlist) },
            showActionSuccessAlert: $showActionSuccessAlert,
            playlistActionSuccessMessage: playlistActionSuccessMessage
        ))
        .onAppear {
            collapseAllDances()
        }
    }
    
    // MARK: - Bucket List
    
    /// Category sections in display order. Driving the list from data keeps the
    /// view body small enough for the SwiftUI type-checker and preview compiler.
    private struct BucketSection: Identifiable {
        let title: String
        let subtitle: String
        let systemImage: String
        let dances: [DanceType]
        
        var id: String { title }
    }
    
    private var bucketSections: [BucketSection] {
        [
            BucketSection(
                title: "WDSF Standard",
                subtitle: "5 International Standard Dances",
                systemImage: "music.note",
                dances: standardDances
            ),
            BucketSection(
                title: "WDSF Latin",
                subtitle: "5 International Latin American Dances",
                systemImage: "flame.fill",
                dances: latinDances
            ),
            BucketSection(
                title: "Social & Other",
                subtitle: "Discofox, Salsa, Bachata, West Coast Swing & Others",
                systemImage: "person.2.fill",
                dances: socialDances
            )
        ]
    }
    
    private var bucketList: some View {
        List {
            if isSearching {
                if searchResults.isEmpty {
                    ContentUnavailableView(
                        "No songs found",
                        systemImage: "magnifyingglass",
                        description: Text("Nothing matches \(searchText).")
                    )
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(searchResults) { track in
                        trackRowInList(
                            track: track,
                            dance: track.danceType,
                            showsDanceType: true,
                            showsTargetPlaytime: false,
                            showsMPM: false
                        )
                    }
                }
            } else {
                ForEach(bucketRows) { row in
                    switch row {
                    case .category(let section):
                        categoryHeaderRow(section)
                    case .dance(let dance):
                        danceHeaderRow(dance)
                    case .track(let track, let dance):
                        trackRowInList(track: track, dance: dance)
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
        .refreshable {
            try? modelContext.save()
            collapseAllDances()
        }
    }
    
    private func collapseAllDances() {
        didInitializeExpandedState = true
        expandedDances = []
    }
    
    private func dances(for category: DanceCategory) -> [DanceType] {
        switch category {
        case .standard: return standardDances
        case .latin: return latinDances
        case .social: return socialDances
        }
    }
    
    private func isCategoryExpanded(_ category: DanceCategory) -> Bool {
        let categoryDances = dances(for: category)
        return categoryDances.contains { expandedDances.contains($0) }
    }
    
    private func toggleCategory(_ category: DanceCategory) {
        let categoryDances = dances(for: category)
        let anyExpanded = categoryDances.contains { expandedDances.contains($0) }
        withAnimation(.easeInOut(duration: 0.2)) {
            if anyExpanded {
                // Collapse all dances in this category
                for dance in categoryDances {
                    expandedDances.remove(dance)
                }
            } else {
                // Expand all dances in this category
                for dance in categoryDances {
                    expandedDances.insert(dance)
                }
            }
        }
    }
    
    // MARK: - Overview Banner
    
    private var statsOverviewBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with Total Registered Count
            VStack(alignment: .leading, spacing: 2) {
                Text("Registered Songs Overview")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.70))
                    .textCase(.uppercase)
                
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(allTracks.count)")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("total registered")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.70))
                }
            }
            
            // Standard / Latin / Social sub-totals. Empty categories are
            // omitted, matching the filtered bucket list below.
            HStack(spacing: 8) {
                ForEach(DanceCategory.allCases, id: \.self) { category in
                    let count = allTracks.filter { $0.danceType.category == category }.count
                    if count > 0 {
                        categoryPill(category: category, count: count)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.12))
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color.white.opacity(0.08)),
            alignment: .bottom
        )
    }
    
    private func categoryPill(category: DanceCategory, count: Int) -> some View {
        let expanded = isCategoryExpanded(category)
        let color = category.accentColor
        return Button(action: {
            toggleCategory(category)
        }) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(count)")
                        .font(.headline.monospacedDigit().bold())
                        .foregroundColor(color)
                    Text(category.rawValue)
                        .font(.caption2.bold())
                        .foregroundColor(.white.opacity(0.80))
                        .lineLimit(1)
                }
                
                Spacer(minLength: 4)
                
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(expanded ? color : .white.opacity(0.60))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(color.opacity(expanded ? 0.22 : 0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(color.opacity(expanded ? 0.60 : 0.25), lineWidth: 1)
            )
            .cornerRadius(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(expanded ? "Collapse" : "Expand") all \(category.rawValue) dances")
    }
    
    // MARK: - Flat Row Model
    
    /// One row of the bucket browser. The list is deliberately flat: on macOS
    /// SwiftUI backs `Section` + `DisclosureGroup` with an NSOutlineView whose
    /// group-row cache crashes during layout (TableViewListCore_Mac2.swift:5538).
    /// Explicit rows keep the same structure without that code path.
    private enum BucketRow: Identifiable {
        case category(BucketSection)
        case dance(DanceType)
        case track(Track, DanceType)
        
        var id: String {
            switch self {
            case .category(let section):
                return "category-\(section.title)"
            case .dance(let dance):
                return "dance-\(dance.rawValue)"
            case .track(let track, _):
                return "track-\(track.id.uuidString)"
            }
        }
    }
    
    private var bucketRows: [BucketRow] {
        var rows: [BucketRow] = []
        for section in bucketSections {
            // Empty dance buckets would add noise without any playable content.
            let populatedDances = section.dances.filter { !tracks(for: $0).isEmpty }
            guard !populatedDances.isEmpty else { continue }
            
            let populatedSection = BucketSection(
                title: section.title,
                subtitle: section.subtitle,
                systemImage: section.systemImage,
                dances: populatedDances
            )
            rows.append(.category(populatedSection))
            for dance in populatedDances {
                rows.append(.dance(dance))
                guard expandedDances.contains(dance) else { continue }
                rows.append(contentsOf: tracks(for: dance).map { BucketRow.track($0, dance) })
            }
        }
        return rows
    }
    
    // MARK: - Category Header Row
    
    private func categoryHeaderRow(_ section: BucketSection) -> some View {
        let count = section.dances.reduce(0) { sum, dance in
            sum + allTracks.filter { $0.danceType == dance }.count
        }
        
        return HStack(spacing: 8) {
            Image(systemName: section.systemImage)
                .foregroundColor(.yellow)
            
            Text(section.title)
                .font(.headline)
                .foregroundColor(.white)
            
            Spacer()
            
            Text("\(count) song\(count == 1 ? "" : "s")")
                .font(.caption.monospacedDigit().bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.12))
                .foregroundColor(.white)
                .cornerRadius(6)
        }
        .padding(.vertical, 4)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .listRowBackground(Color(white: 0.14))
    }
    
    // MARK: - Dance Header Row
    
    private func danceHeaderRow(_ dance: DanceType) -> some View {
        let isExpanded = expandedDances.contains(dance)
        
        return HStack(spacing: 12) {
            danceAbbreviationBadge(dance: dance)
            danceTitleAndMeta(dance: dance)
            Spacer()
            danceHeaderAccessories(dance: dance)
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .font(.caption2.bold())
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                if isExpanded {
                    expandedDances.remove(dance)
                } else {
                    expandedDances.insert(dance)
                }
            }
        }
    }
    
    private func danceHeaderAccessories(dance: DanceType) -> some View {
        let bucketTracks = tracks(for: dance)
        let count = bucketTracks.count
        
        return HStack(spacing: 12) {
            if count > 0 {
                playBucketButton(dance: dance, bucketTracks: bucketTracks)
            }
            registeredCountBadge(dance: dance, count: count)
        }
    }
    
    private func danceAbbreviationBadge(dance: DanceType) -> some View {
        Text(dance.abbreviation)
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(dance.accentColor)
            .foregroundColor(.white)
            .cornerRadius(6)
    }
    
    private func danceTitleAndMeta(dance: DanceType) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(dance.rawValue)
                    .font(.headline.bold())
                    .foregroundColor(.white)
                
                Text("•")
                    .foregroundColor(.secondary)
                
                Text("\(dance.regulationMPMRange.lowerBound)–\(dance.regulationMPMRange.upperBound) MPM")
                    .font(.caption2.monospacedDigit().bold())
                    .foregroundColor(.secondary)
            }
            
            Text("\(dance.beatsPerBar) beats/bar")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
    
    private func playBucketButton(dance: DanceType, bucketTracks: [Track]) -> some View {
        Button(action: {
            playDanceBucket(dance, tracks: bucketTracks)
        }) {
            Image(systemName: "play.circle.fill")
                .font(.title3)
                .foregroundColor(dance.accentColor)
        }
        .buttonStyle(.plain)
        .help("Play all \(bucketTracks.count) \(dance.rawValue) songs")
        .accessibilityLabel("Play all \(dance.rawValue)")
    }
    
    private func registeredCountBadge(dance: DanceType, count: Int) -> some View {
        Text("\(count)")
            .font(.subheadline.monospacedDigit())
            .foregroundColor(count > 0 ? .white.opacity(0.75) : .secondary.opacity(0.5))
    }
    
    // MARK: - Track Row in List
    
    private func trackRowInList(
        track: Track,
        dance: DanceType,
        showsDanceType: Bool = false,
        showsTargetPlaytime: Bool = true,
        showsMPM: Bool = true
    ) -> some View {
        let isCurrentTrack = audioService.currentTrackTitle == track.title
        let isPlaying = isCurrentTrack && audioService.isPlaying
        
        return HStack(spacing: 12) {
            trackSelectionToggle(track: track)
            trackPlayButton(track: track, dance: dance)
            TrackTitleCell(
                track: track,
                isCurrentTrack: isCurrentTrack,
                isPlaying: isPlaying,
                showsTargetPlaytime: showsTargetPlaytime,
                showsDanceType: showsDanceType,
                showsMPM: showsMPM
            )
            Spacer()
            StarRatingView(track: track)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if isSelectionMode {
                toggleTrackSelection(track.id)
            } else {
                playTrack(track)
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                requestDelete(track)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            trackRowContextMenu(track: track)
        }
    }
    
    @ViewBuilder
    private func trackSelectionToggle(track: Track) -> some View {
        if isSelectionMode {
            let isSelected = selectedTrackIDs.contains(track.id)
            Button(action: {
                toggleTrackSelection(track.id)
            }) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isSelected ? .blue : .white.opacity(0.40))
            }
            .buttonStyle(.plain)
        }
    }
    
    private func trackPlayButton(track: Track, dance: DanceType) -> some View {
        let isCurrentTrack = audioService.currentTrackTitle == track.title
        let isPlaying = isCurrentTrack && audioService.isPlaying
        
        return Button(action: {
            if isSelectionMode {
                toggleTrackSelection(track.id)
            } else if isCurrentTrack {
                queueController.togglePlayPause()
            } else {
                playTrack(track)
            }
        }) {
            Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                .font(.title2)
                .foregroundColor(isPlaying ? .yellow : dance.accentColor)
        }
        .buttonStyle(.plain)
    }
    
    private func trackDeleteButton(track: Track) -> some View {
        Button(role: .destructive) {
            requestDelete(track)
        } label: {
            Image(systemName: "trash")
                .font(.caption)
                .foregroundColor(.white.opacity(0.35))
                .padding(6)
                .background(Color.white.opacity(0.06))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Remove this song from DancePlayer (Source file on disk/iCloud remains safe)")
    }
    
    private func requestDelete(_ track: Track) {
        trackToDelete = track
        showSingleDeleteConfirmation = true
    }
    
    @ViewBuilder
    private func trackRowContextMenu(track: Track) -> some View {
        Menu {
            addToPlaylistMenuItems(track: track)
        } label: {
            Label("Add to Playlist...", systemImage: "folder.badge.plus")
        }
        
        Divider()
        
        Button(role: .destructive) {
            requestDelete(track)
        } label: {
            Label("Remove '\(track.title)'", systemImage: "trash")
        }
        
        Button {
            isSelectionMode = true
            selectedTrackIDs.insert(track.id)
        } label: {
            Label("Select Songs...", systemImage: "checkmark.circle")
        }
    }
    
    @ViewBuilder
    private func addToPlaylistMenuItems(track: Track) -> some View {
        Button {
            selectTargets(for: track)
            newPlaylistName = ""
            showCreatePlaylistAlert = true
        } label: {
            Label("Create New Playlist...", systemImage: "plus.rectangle.on.folder")
        }
        
        if !allPlaylists.isEmpty {
            Divider()
            
            ForEach(allPlaylists) { playlist in
                Button {
                    selectTargets(for: track)
                    addSelectedTracks(to: playlist)
                } label: {
                    if let badge = playlist.finalsBadgeAssetName {
                        Label {
                            Text("\(playlist.name) (\(playlist.entries.count))")
                        } icon: {
                            Image(badge)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 22, height: 22)
                        }
                    } else {
                        Label("\(playlist.name) (\(playlist.entries.count))", systemImage: "music.note.list")
                    }
                }
            }
            
            Divider()
            
            Button {
                selectTargets(for: track)
                showPlaylistPickerSheet = true
            } label: {
                Label("Browse All Playlists...", systemImage: "rectangle.stack")
            }
        }
    }
    
    /// Selecting a context-menu action targets the whole selection when the row is
    /// part of it, otherwise just this row.
    private func selectTargets(for track: Track) {
        if isSelectionMode && selectedTrackIDs.contains(track.id) {
            return
        }
        selectedTrackIDs = [track.id]
    }
    
    private func toggleTrackSelection(_ id: UUID) {
        if selectedTrackIDs.contains(id) {
            selectedTrackIDs.remove(id)
        } else {
            selectedTrackIDs.insert(id)
        }
    }
    
    private func playDanceBucket(_ dance: DanceType, tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        let entries = tracks.enumerated().map { index, track in
            PlaylistEntry(orderIndex: index, track: track)
        }
        let playlist = Playlist(name: "\(dance.rawValue) Collection", entries: entries)
        QueueController.shared.loadPlaylist(playlist, autoPlay: true)
    }
    
    // MARK: - Deduplication Action
    
    private func removeDuplicates() {
        removedDuplicatesCount = LibraryMaintenanceService.removeDuplicates(from: allTracks, in: modelContext)
        showDuplicatesRemovedAlert = true
    }
    // MARK: - Remove Selected / Single Songs
    
    private func deleteSingleTrack(_ track: Track) {
        if audioService.currentTrackTitle == track.title {
            audioService.stop()
        }
        modelContext.delete(track)
        try? modelContext.save()
        selectedTrackIDs.remove(track.id)
        trackToDelete = nil
    }
    
    private func deleteSelectedTracks() {
        let tracksToDelete = allTracks.filter { selectedTrackIDs.contains($0.id) }
        for track in tracksToDelete {
            if audioService.currentTrackTitle == track.title {
                audioService.stop()
            }
            modelContext.delete(track)
        }
        try? modelContext.save()
        selectedTrackIDs.removeAll()
        isSelectionMode = false
    }
    
    // MARK: - Playlist Operations
    
    private func addSelectedTracks(to playlist: Playlist) {
        let tracksToAdd = allTracks.filter { selectedTrackIDs.contains($0.id) }
        guard !tracksToAdd.isEmpty else { return }
        
        for track in tracksToAdd {
            playlist.addTrack(track)
        }
        
        if queueController.activePlaylist?.id == playlist.id {
            queueController.loadPlaylist(playlist, autoPlay: false)
        }
        
        try? modelContext.save()
        
        playlistActionSuccessMessage = "Successfully added \(tracksToAdd.count) song(s) to \"\(playlist.name)\"."
        showActionSuccessAlert = true
        
        selectedTrackIDs.removeAll()
        isSelectionMode = false
    }
    
    private func createPlaylistWithSelectedTracks(name: String) {
        let tracksToAdd = allTracks.filter { selectedTrackIDs.contains($0.id) }
        guard !tracksToAdd.isEmpty else { return }
        
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "New Playlist" : trimmed
        
        let newPlaylist = Playlist(
            name: finalName,
            isCompetitionFinal: false,
            defaultBreakDurationSec: 15.0,
            defaultBreakMode: .countdown
        )
        
        for track in tracksToAdd {
            newPlaylist.addTrack(track)
        }
        
        modelContext.insert(newPlaylist)
        try? modelContext.save()
        
        playlistActionSuccessMessage = "Successfully created playlist \"\(finalName)\" with \(tracksToAdd.count) song(s)."
        showActionSuccessAlert = true
        
        selectedTrackIDs.removeAll()
        isSelectionMode = false
        newPlaylistName = ""
    }
    
    // MARK: - Remove All Songs
    
    private func removeAllSongs() {
        let count = allTracks.count
        for track in allTracks {
            modelContext.delete(track)
        }
        try? modelContext.save()
        self.clearedSongsCount = count
        self.showClearSuccessAlert = true
    }
    
    private func playTrack(_ track: Track) {
        QueueController.shared.playSingleTrack(track)
    }
    
}

// MARK: - Add To Playlist Sheet

public struct AddToPlaylistSheet: View {
    @Environment(\.dismiss) private var dismiss
    let tracksToAdd: [Track]
    let allPlaylists: [Playlist]
    let onSelectPlaylist: (Playlist) -> Void
    let onCreateNew: () -> Void
    
    @State private var searchText: String = ""
    
    private var filteredPlaylists: [Playlist] {
        if searchText.isEmpty {
            return allPlaylists
        }
        return allPlaylists.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }
    
    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(action: {
                        dismiss()
                        onCreateNew()
                    }) {
                        HStack(spacing: 12) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                                .foregroundColor(.yellow)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Create New Playlist")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Create a new playlist with \(tracksToAdd.count) selected songs")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.bold())
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                
                Section("Existing Playlists (\(allPlaylists.count))") {
                    if filteredPlaylists.isEmpty {
                        Text(allPlaylists.isEmpty ? "No playlists created yet. Tap above to create one!" : "No playlists matching \"\(searchText)\"")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(filteredPlaylists) { playlist in
                            Button(action: {
                                onSelectPlaylist(playlist)
                                dismiss()
                            }) {
                                HStack(spacing: 12) {
                                    if let badge = playlist.finalsBadgeAssetName {
                                        Image(badge)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 40, height: 40)
                                            .clipShape(Circle())
                                    } else {
                                        Image(systemName: "music.note.list")
                                            .font(.title3)
                                            .foregroundColor(playlist.categoryAccent)
                                            .frame(width: 28)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(playlist.name)
                                            .font(.body.bold())
                                            .foregroundColor(.white)
                                        Text("\(playlist.entries.count) songs")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    
                                    Spacer()
                                    
                                    Image(systemName: "plus.circle")
                                        .font(.title3)
                                        .foregroundColor(.accentColor)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search playlists...")
            .navigationTitle("Add \(tracksToAdd.count) Song(s)")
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
        .frame(minWidth: 420, idealWidth: 480, minHeight: 380, idealHeight: 480)
        #endif
    }
}

#Preview {
    NavigationStack {
        DanceBucketsView()
            .preferredColorScheme(.dark)
            .modelContainer(for: [Track.self, Playlist.self, PlaylistEntry.self], inMemory: true)
    }
}


#if DEBUG
/// Preview host with a few in-memory tracks so the flat search result layout
/// can be inspected without a real library.
private struct BucketSearchPreviewHost: View {
    let container: ModelContainer
    
    init() throws {
        let container = try ModelContainer(
            for: Track.self, Playlist.self, PlaylistEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        for (title, artist, dance) in [
            ("Hakuna Matata", "Unknown Artist", DanceType.samba),
            ("La Cumparsita", "Orquesta Tipica", DanceType.tango),
            ("Bésame Mucho", "Rumba Ensemble", DanceType.rumba),
            ("Sing, Sing, Sing", "Benny Goodman", DanceType.quickstep)
        ] {
            context.insert(Track(
                title: title,
                artist: artist,
                danceType: dance,
                bpm: Double(dance.regulationBPMRange.lowerBound + dance.regulationBPMRange.upperBound) / 2.0,
                fileHash: title,
                durationSec: 180
            ))
        }
        try context.save()
        self.container = container
    }
    
    var body: some View {
        NavigationStack {
            DanceBucketsView(initialSearchText: "Latin")
                .modelContainer(container)
                .preferredColorScheme(.dark)
        }
    }
}
#endif

#if DEBUG
#Preview("Search Results") {
    if let host = try? BucketSearchPreviewHost() {
        host
    }
}
#endif
