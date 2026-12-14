//
//  ContentView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Adaptive Multiplatform Navigation conforming to Apple Human Interface Guidelines.
//

import SwiftUI
import SwiftData

public enum NavigationSection: String, CaseIterable, Identifiable {
    case player = "Player"
    case buckets = "Dance Buckets"
    case playlists = "Playlists"
    case setup = "Setup"
    
    public var id: String { rawValue }
    
    public var iconName: String {
        switch self {
        case .player: return "play.circle.fill"
        case .buckets: return "tray.2.fill"
        case .playlists: return "music.note.list"
        case .setup: return "gearshape.fill"
        }
    }
}

struct ContentView: View {
    @Bindable private var settingsStore = SettingsStore.shared
    @Bindable private var queue = QueueController.shared
    @Bindable private var audioService = AudioEngineService.shared
    @Query private var allTracks: [Track]
    @Query private var allPlaylists: [Playlist]
    
    @State private var selectedSection: NavigationSection? = .player
    
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private var isCompact: Bool {
        UIDevice.current.userInterfaceIdiom == .phone || horizontalSizeClass == .compact
    }
    #else
    private var isCompact: Bool { false }
    #endif
    
    /// Now-playing bar shown on every section except Player, which owns its
    /// richer bar with the module toggles above it.
    @ViewBuilder
    private var globalPlayerBanner: some View {
        if !audioService.currentTrackTitle.isEmpty {
            PlayerBannerBar(isCompact: isCompact)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, isCompact ? 14 : 20)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .padding(.horizontal, isCompact ? 10 : 16)
                .padding(.bottom, isCompact ? 4 : 8)
        }
    }
    
    var body: some View {
        mainNavigationView
            .task {
                // Restore last session track or playlist on launch
                QueueController.shared.restoreLastSession(allTracks: allTracks, allPlaylists: allPlaylists)
            }
    }
    
    @ViewBuilder
    private var mainNavigationView: some View {
        #if os(macOS)
        NavigationSplitView {
            sidebarView
        } detail: {
            detailView(for: selectedSection ?? .player)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if (selectedSection ?? .player) != .player {
                        globalPlayerBanner
                    }
                }
                .id(selectedSection ?? .player)
                .frame(minWidth: 650, minHeight: 550)
        }
        .frame(minWidth: 880, minHeight: 600)
        #else
        TabView(selection: Binding(
            get: { selectedSection ?? .player },
            set: { selectedSection = $0 }
        )) {
            NavigationStack {
                PlayerView()
            }
            .tabItem {
                Label("Player", systemImage: "play.circle.fill")
            }
            .badge(queue.totalTracksCount)
            .tag(NavigationSection.player)
            
            NavigationStack {
                DanceBucketsView()
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        globalPlayerBanner
                    }
            }
            .tabItem {
                Label("Buckets", systemImage: "tray.2.fill")
            }
            .tag(NavigationSection.buckets)
            
            NavigationStack {
                PlaylistsView()
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        globalPlayerBanner
                    }
            }
            .tabItem {
                Label("Playlists", systemImage: "music.note.list")
            }
            .tag(NavigationSection.playlists)
            
            NavigationStack {
                SettingsView(settings: $settingsStore.settings, showsDoneButton: false)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        globalPlayerBanner
                    }
            }
            .tabItem {
                Label("Setup", systemImage: "gearshape.fill")
            }
            .tag(NavigationSection.setup)
        }
        #endif
    }
    
    // MARK: - macOS / iPadOS Sidebar
    
    #if os(macOS)
    private var sidebarView: some View {
        List(selection: $selectedSection) {
            Section("Dance Player") {
                ForEach(NavigationSection.allCases) { section in
                    Button(action: {
                        selectedSection = section
                    }) {
                        HStack {
                            Label(section.rawValue, systemImage: section.iconName)
                                .foregroundColor(.primary)
                            
                            Spacer()
                            
                            if section == .player && queue.totalTracksCount > 0 {
                                Text("\(queue.totalTracksCount)")
                                    .font(.caption2.bold().monospacedDigit())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.blue))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tag(section)
                }
            }
        }
        .navigationTitle("DancePlayer")
        .frame(minWidth: 200)
    }
    #endif
    
    @ViewBuilder
    private func detailView(for section: NavigationSection) -> some View {
        switch section {
        case .player:
            PlayerView()
        case .buckets:
            DanceBucketsView()
        case .playlists:
            PlaylistsView()
        case .setup:
            SettingsView(settings: $settingsStore.settings, showsDoneButton: false)
        }
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
        .modelContainer(for: [Track.self, Playlist.self, PlaylistEntry.self], inMemory: true)
}
