//
//  SettingsStore.swift
//  DancePlayer
//
//  Single shared, persisted source of truth for PlayerSettings.
//  Every change is saved to UserDefaults (JSON) and survives relaunches.
//

import Foundation
import Observation

@MainActor
@Observable
public final class SettingsStore {
    public static let shared = SettingsStore()

    private static let defaultsKey = "DancePlayer.PlayerSettings.v1"
    private static let announcementsOffMigrationKey = "DancePlayer.migratedAnnouncementsOff.v1"

    public var settings: PlayerSettings {
        didSet { save() }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let decoded = try? JSONDecoder().decode(PlayerSettings.self, from: data) {
            settings = decoded
        } else {
            settings = PlayerSettings()
        }
        
        // Announcements used to default to on. Turn them off once for existing
        // installations, while still honouring a later manual opt-in.
        if !UserDefaults.standard.bool(forKey: Self.announcementsOffMigrationKey) {
            if settings.announcementEnabled {
                settings.announcementEnabled = false
            }
            UserDefaults.standard.set(true, forKey: Self.announcementsOffMigrationKey)
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}
