//
//  MyApp.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  SwiftData ModelContainer configuration and multiplatform lifecycle.
//

import SwiftUI
import SwiftData

@main
struct MyApp: App {
    let container: ModelContainer
    
    init() {
        let schema = Schema([Track.self, Playlist.self, PlaylistEntry.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            debugLog("ModelContainer failed (\(error)). Backing up incompatible store and creating a fresh one.")
            // Move (not delete) the incompatible store files aside so data is never lost
            let storeURL = config.url
            let fm = FileManager.default
            let stamp = Int(Date().timeIntervalSince1970)
            for suffix in ["", "-shm", "-wal"] {
                let src = URL(fileURLWithPath: storeURL.path + suffix)
                guard fm.fileExists(atPath: src.path) else { continue }
                let dst = URL(fileURLWithPath: storeURL.path + suffix + ".bak-\(stamp)")
                try? fm.moveItem(at: src, to: dst)
            }
            do {
                container = try ModelContainer(for: schema, configurations: [config])
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .task {
                    await LibraryCacheRepairService.repairMissingCaches(in: container.mainContext)
                }
        }
        .modelContainer(container)
        #if os(macOS)
        .commands {
            SidebarCommands()
            CommandMenu("Playback") {
                Button("Play / Pause") {
                    AudioEngineService.shared.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [])
                
                Button("Next Dance / Item") {
                    QueueController.shared.next()
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
                
                Button("Previous Dance / Item") {
                    QueueController.shared.previous()
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])
                
                Divider()
                
                Button("Speed +1%") {
                    AudioEngineService.shared.setSpeed(percentage: AudioEngineService.shared.playbackSpeedPct + 1.0)
                }
                .keyboardShortcut(.upArrow, modifiers: [.command])
                
                Button("Speed -1%") {
                    AudioEngineService.shared.setSpeed(percentage: AudioEngineService.shared.playbackSpeedPct - 1.0)
                }
                .keyboardShortcut(.downArrow, modifiers: [.command])
                
                Button("Reset Speed (0%)") {
                    AudioEngineService.shared.setSpeed(percentage: 0.0)
                }
                .keyboardShortcut("0", modifiers: [.command])
            }
        }
        #endif
    }
}
