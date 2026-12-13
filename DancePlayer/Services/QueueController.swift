//
//  QueueController.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Orchestrates playlist execution, track-to-break transitions, countdowns, and announcements.
//

import SwiftUI
import Combine
import AudioToolbox

@Observable
public final class QueueController: @unchecked Sendable {
    public static let shared = QueueController()
    
    public var activePlaylist: Playlist?
    public var currentIndex: Int = 0
    public var isBreakActive: Bool = false
    public var breakRemainingSec: TimeInterval = 0.0
    public var activeBreakItem: BreakItem?
    
    // Runtime Break Configuration
    public var breakDurationSec: TimeInterval = 15.0
    public var breakMode: BreakMode = .countdown
    public var announcementsEnabled: Bool = false
    public var isBreakPaused: Bool = false
    public var currentBreakNextDance: DanceType? = nil
    
    private var breakTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    /// Set when a track finishes while crossfade is enabled; the next track is
    /// loaded and then ramped in from silence.
    private var pendingCrossfade = false
    
    // Persistence Keys
    private let lastTrackIDKey = "QueueController.lastTrackID"
    private let lastPlaylistIDKey = "QueueController.lastPlaylistID"
    private let lastIndexKey = "QueueController.lastIndex"
    
    public init() {
        // Avoid allocating the applause player in the middle of a fade-out.
        ApplausePlayerService.shared.prewarm()
        
        NotificationCenter.default.publisher(for: .trackWillFadeOut)
            .sink { [weak self] note in
                Task { @MainActor in
                    guard let self = self else { return }
                    // When previous song starts closing, play applause burst: fade in concurrently with music fade, hold, then fade out
                    if self.breakMode == .applause && self.breakDurationSec > 0 {
                        let fadeSec = (note.userInfo?["duration"] as? Double) ?? 5.0
                        ApplausePlayerService.shared.playSongClosingApplause(fadeInDuration: fadeSec, holdDuration: 2.0, fadeOutDuration: 4.0)
                    }
                }
            }
            .store(in: &cancellables)
            
        NotificationCenter.default.publisher(for: .wdsfTrackDidFinish)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.handleTrackCompletion()
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .trackDidReachEnd)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.handleTrackCompletion()
                }
            }
            .store(in: &cancellables)
    }
    
    public func savePlaybackState() {
        if let playlist = activePlaylist {
            UserDefaults.standard.set(playlist.id.uuidString, forKey: lastPlaylistIDKey)
            UserDefaults.standard.set(currentIndex, forKey: lastIndexKey)
        } else {
            UserDefaults.standard.removeObject(forKey: lastPlaylistIDKey)
        }
        
        if let track = currentTrack {
            UserDefaults.standard.set(track.id.uuidString, forKey: lastTrackIDKey)
        } else {
            UserDefaults.standard.removeObject(forKey: lastTrackIDKey)
        }
    }
    
    /// Restores the last active track or playlist on app launch
    public func restoreLastSession(allTracks: [Track], allPlaylists: [Playlist]) {
        // Only restore if nothing is currently loaded/playing
        guard activePlaylist == nil, currentTrack == nil else { return }
        
        let defaults = UserDefaults.standard
        
        // A completely empty library cannot own a valid saved queue. Clear any
        // stale playlist/track IDs before touching their detached models.
        guard !allTracks.isEmpty else {
            defaults.removeObject(forKey: lastPlaylistIDKey)
            defaults.removeObject(forKey: lastIndexKey)
            defaults.removeObject(forKey: lastTrackIDKey)
            self.activePlaylist = nil
            self.currentIndex = 0
            return
        }
        
        // 1. Try restoring playlist
        if let playlistIDString = defaults.string(forKey: lastPlaylistIDKey),
           let playlistUUID = UUID(uuidString: playlistIDString),
           let savedPlaylist = allPlaylists.first(where: { $0.id == playlistUUID }) {
            // Never restore a playlist whose entries point at deleted tracks:
            // SwiftData models from a removed/deleted record would be detached
            // and crash on first property access in the player.
            let tracksByID = Dictionary(uniqueKeysWithValues: allTracks.map { ($0.id, $0) })
            let entries = savedPlaylist.sortedEntries
            let hasMissingTrack = entries.contains { entry in
                guard entry.entryType == .track else { return false }
                guard let id = entry.track?.id else { return true }
                return tracksByID[id] == nil
            }
            
            guard !hasMissingTrack else {
                defaults.removeObject(forKey: lastPlaylistIDKey)
                defaults.removeObject(forKey: lastIndexKey)
                self.activePlaylist = nil
                self.currentIndex = 0
                return
            }
            
            let savedIndex = defaults.integer(forKey: lastIndexKey)
            let clampedIndex = max(0, min(savedIndex, max(0, entries.count - 1)))
            
            self.activePlaylist = savedPlaylist
            self.currentIndex = clampedIndex
            
            if let entry = currentEntry,
               let id = entry.track?.id,
               let track = tracksByID[id] {
                AudioEngineService.shared.currentTrackTitle = track.title
                AudioEngineService.shared.currentTrackArtist = track.artist
                AudioEngineService.shared.currentTrackDanceType = track.danceType
                Task { @MainActor in
                    await prepareTrackWithoutAutoplay(track)
                }
            }
            return
        }
        
        // 2. Try restoring single track
        if let trackIDString = defaults.string(forKey: lastTrackIDKey),
           let trackUUID = UUID(uuidString: trackIDString),
           let savedTrack = allTracks.first(where: { $0.id == trackUUID }) {
            let playlist = Playlist(name: savedTrack.title, entries: [
                PlaylistEntry(orderIndex: 0, track: savedTrack)
            ])
            self.activePlaylist = playlist
            self.currentIndex = 0
            AudioEngineService.shared.currentTrackTitle = savedTrack.title
            AudioEngineService.shared.currentTrackArtist = savedTrack.artist
            AudioEngineService.shared.currentTrackDanceType = savedTrack.danceType
            Task { @MainActor in
                await prepareTrackWithoutAutoplay(savedTrack)
            }
        }
    }
    
    @MainActor
    private func prepareTrackWithoutAutoplay(_ track: Track) async {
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
        
        if let url = targetURL {
            let settings = SettingsStore.shared.settings
            AudioEngineService.shared.wdsfTimedMode = settings.wdsfTimedMode
            let playtime = settings.targetPlaytimeSec > 0 ? settings.targetPlaytimeSec : track.targetPlaytimeSec
            try? AudioEngineService.shared.loadTrack(from: url, cueStart: track.cueStartSec, targetPlaytime: playtime)
        }
    }
    
    public var currentEntry: PlaylistEntry? {
        guard let entries = activePlaylist?.sortedEntries, currentIndex >= 0, currentIndex < entries.count else {
            return nil
        }
        return entries[currentIndex]
    }
    
    public var currentTrack: Track? {
        currentEntry?.track
    }
    
    /// Total number of song tracks in the currently active queue/playlist
    public var totalTracksCount: Int {
        activePlaylist?.entries.filter { $0.entryType == .track }.count ?? 0
    }
    
    /// Number of song tracks from current position to the end
    public var remainingTracksCount: Int {
        guard let entries = activePlaylist?.sortedEntries, !entries.isEmpty else { return 0 }
        let validIndex = max(0, min(currentIndex, entries.count))
        return entries[validIndex...].filter { $0.entryType == .track }.count
    }
    
    public func playSingleTrack(_ track: Track) {
        stopBreak()
        let playlist = Playlist(name: track.title, entries: [
            PlaylistEntry(orderIndex: 0, track: track)
        ])
        self.activePlaylist = playlist
        self.currentIndex = 0
        
        isBreakActive = false
        activeBreakItem = nil
        savePlaybackState()
        
        Task { @MainActor in
            await loadAndPlayTrack(track)
        }
    }
    
    public func loadPlaylist(_ playlist: Playlist, autoPlay: Bool = true) {
        stopBreak()
        self.activePlaylist = playlist
        self.currentIndex = 0

        savePlaybackState()
        
        if autoPlay {
            playCurrentEntry()
        } else {
            // Prepare track metadata and audio player without starting playback
            if let entry = currentEntry, let track = entry.track {
                AudioEngineService.shared.currentTrackTitle = track.title
                AudioEngineService.shared.currentTrackArtist = track.artist
                AudioEngineService.shared.currentTrackDanceType = track.danceType
                Task { @MainActor in
                    await prepareTrackWithoutAutoplay(track)
                }
            }
        }
    }
    
    public func clearQueue() {
        stopBreak()
        self.activePlaylist = nil
        self.currentIndex = 0
        savePlaybackState()
    }
    
    public func playEntry(at index: Int) {
        stopBreak()
        guard let entries = activePlaylist?.sortedEntries, index >= 0, index < entries.count else {
            return
        }
        self.currentIndex = index
        savePlaybackState()
        playCurrentEntry()
    }
    
    public func next() {
        stopBreak()
        guard let entries = activePlaylist?.sortedEntries, currentIndex + 1 < entries.count else {
            return
        }
        currentIndex += 1
        savePlaybackState()
        playCurrentEntry()
    }
    
    public func previous() {
        stopBreak()
        guard currentIndex > 0 else {
            AudioEngineService.shared.seek(to: 0)
            return
        }
        currentIndex -= 1
        savePlaybackState()
        playCurrentEntry()
    }
    
    /// Pause means pause: applause loops, countdown beeps and spoken announcements are
    /// frozen as well, and resume exactly where they stopped.
    private func setAuxiliaryPlaybackPaused(_ paused: Bool) {
        if paused {
            ApplausePlayerService.shared.pausePlayback()
            VoiceCountingAudioPlayer.shared.pausePlayback()
            AnnouncementService.shared.pausePlayback()
        } else {
            ApplausePlayerService.shared.resumePlayback()
            VoiceCountingAudioPlayer.shared.resumePlayback()
            AnnouncementService.shared.resumePlayback()
        }
    }
    
    public func togglePlayPause() {
        if isBreakActive {
            isBreakPaused.toggle()
            setAuxiliaryPlaybackPaused(isBreakPaused)
            return
        }
        if AudioEngineService.shared.isPlaying {
            AudioEngineService.shared.pause()
            setAuxiliaryPlaybackPaused(true)
        } else {
            setAuxiliaryPlaybackPaused(false)
            if AudioEngineService.shared.duration > 0 {
                AudioEngineService.shared.play()
            } else if let track = currentTrack {
                Task { @MainActor in
                    await loadAndPlayTrack(track)
                }
            }
        }
    }
    
    private func playCurrentEntry() {
        guard let entry = currentEntry else { return }
        
        if entry.entryType == .track, let track = entry.track {
            isBreakActive = false
            activeBreakItem = nil
            
            // Resolve file and load into audio engine
            Task { @MainActor in
                await loadAndPlayTrack(track)
            }
        } else if entry.entryType == .break {
            startBreak(duration: entry.breakDurationSec, mode: entry.breakMode, announcement: entry.announcementText)
        }
    }
    
    @MainActor
    public func loadAndPlayTrack(_ track: Track) async {
        AudioEngineService.shared.currentTrackTitle = track.title
        AudioEngineService.shared.currentTrackArtist = track.artist
        AudioEngineService.shared.currentTrackDanceType = track.danceType
        
        // Resolve URL from local cache manager
        var targetURL: URL? = AudioCacheManager.shared.localCacheURL(for: track)
        
        // If not in local cache, resolve security-scoped bookmark and cache it
        if targetURL == nil, let bookmarkData = track.bookmarkData {
            if let resolved = FileAccessService.shared.resolveBookmark(from: bookmarkData) {
                debugLog("Resolved bookmark for \(track.title) to: \(resolved.url.path)")
                if let cached = try? await AudioCacheManager.shared.getOrCacheAudioFile(from: resolved.url, trackID: track.id) {
                    targetURL = cached
                    track.localCacheRelativePath = AudioCacheManager.shared.cacheRelativePath(for: track.id, fileExtension: resolved.url.pathExtension)
                    debugLog("Cached file to sandbox: \(cached.path)")
                } else {
                    targetURL = resolved.url
                    debugLog("Using resolved security-scoped URL directly: \(resolved.url.path)")
                }
            } else {
                debugLog("Failed to resolve bookmarkData for track: \(track.title)")
            }
        }
        
        if let url = targetURL {
            do {
                let settings = SettingsStore.shared.settings
                AudioEngineService.shared.wdsfTimedMode = settings.wdsfTimedMode
                let playtime = settings.targetPlaytimeSec > 0 ? settings.targetPlaytimeSec : track.targetPlaytimeSec
                try AudioEngineService.shared.loadTrack(from: url, cueStart: track.cueStartSec, targetPlaytime: playtime)
                if pendingCrossfade {
                    AudioEngineService.shared.armCrossfadeIn(duration: 5.0)
                }
                AudioEngineService.shared.play()
                pendingCrossfade = false
                debugLog("Successfully started playback for track: \(track.title) (duration: \(AudioEngineService.shared.duration)s, targetPlaytime: \(playtime)s, timedMode: \(settings.wdsfTimedMode))")
            } catch {
                debugLog("Failed to play track \(track.title) at URL \(url.path): \(error)")
            }
        } else {
            debugLog("Could not resolve audio file for track: \(track.title). (localCacheRelativePath: \(track.localCacheRelativePath ?? "nil"), hasBookmark: \(track.bookmarkData != nil))")
        }
    }
    
    private func handleTrackCompletion() {
        // A break already owns the transition; a duplicate completion for the same
        // track must not start a second one (that re-triggered the applause).
        guard !isBreakActive else { return }
        guard let entries = activePlaylist?.sortedEntries else { return }
        
        if currentIndex + 1 < entries.count {
            // Crossfade replaces the inter-track break entirely.
            if SettingsStore.shared.settings.crossfadeEnabled {
                pendingCrossfade = true
                next()
                return
            }
            
            let nextIndex = currentIndex + 1
            let nextTrack = entries[nextIndex].track
            self.currentBreakNextDance = nextTrack?.danceType
            
            // If runtime breakDuration is configured (> 0), start an inter-track break
            if breakDurationSec > 0 {
                let nextEntry = entries[nextIndex]
                let announcement: String?
                if announcementsEnabled, let nextTrack = nextTrack {
                    // Check if entry or playlist specifies Heat information
                    let heatInfo: String
                    if let entryAnnouncement = nextEntry.announcementText, entryAnnouncement.localizedCaseInsensitiveContains("heat") {
                        heatInfo = " \(entryAnnouncement)"
                    } else {
                        heatInfo = ""
                    }
                    announcement = "\(nextTrack.danceType.rawValue)\(heatInfo)"
                } else {
                    announcement = nil
                }
                startBreak(duration: breakDurationSec, mode: breakMode, announcement: announcement)
            } else {
                next()
            }
        } else {
            // Finished playlist
            AudioEngineService.shared.stop()
        }
    }
    
    public func startBreak(duration: TimeInterval, mode: BreakMode, announcement: String?) {
        AudioEngineService.shared.stop()
        isBreakActive = true
        isBreakPaused = false
        breakRemainingSec = duration
        
        // Time window reserved for announcement + effect before the music starts:
        // - In .countdown mode: ~3 seconds for announcement + 3s for beeps (3, 2, 1) = 6s total (or earlier if break is short)
        // - In .applause mode: ~3 seconds for announcement + 5s for applause build & fade = 8s total
        // - In .silence mode: ~3 seconds before music starts
        let announcementTriggerTime: TimeInterval
        if let _ = announcement {
            if mode == .applause {
                announcementTriggerTime = min(duration, 8.0)
            } else if mode == .countdown {
                announcementTriggerTime = min(duration, 6.0)
            } else {
                announcementTriggerTime = min(duration, 3.5)
            }
        } else {
            announcementTriggerTime = -1.0
        }
        
        var hasSpokenAnnouncement = false
        var hasTriggeredPreSongApplause = false
        var hasTriggeredFadeOut = false
        
        // If the entire break is short (e.g. <= announcementTriggerTime), announce immediately
        if let announcement = announcement, duration <= announcementTriggerTime {
            AnnouncementService.shared.speak(text: announcement)
            hasSpokenAnnouncement = true
        }
        
        breakTimer?.invalidate()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            Task { @MainActor [weak self] in
                guard let self = self, self.isBreakActive else { return }
                if self.isBreakPaused { return }
                
                self.breakRemainingSec -= 1.0
                
                // 1. Spoken Dance Announcement: triggered before the next song begins (not at the end of previous song)
                if let announcement = announcement, !hasSpokenAnnouncement && self.breakRemainingSec <= announcementTriggerTime {
                    hasSpokenAnnouncement = true
                    AnnouncementService.shared.speak(text: announcement)
                }
                
                // 2. Countdown audio beeps at 3, 2, 1 between announcement and song start
                if mode == .countdown && self.breakRemainingSec <= 3 && self.breakRemainingSec > 0 {
                    let soundKey = (Int(self.breakRemainingSec) == 1) ? "metronome_hi" : "metronome_lo"
                    VoiceCountingAudioPlayer.shared.playCount(token: soundKey, volume: 1.0)
                }
                
                // 3. Applause filled between the announcement and song start
                if mode == .applause && self.breakRemainingSec <= 5.0 && !hasTriggeredPreSongApplause {
                    hasTriggeredPreSongApplause = true
                    // Fade in applause cleanly
                    ApplausePlayerService.shared.startFadeIn(duration: 2.0)
                }
                
                // When 2.5 seconds remain, fade out applause so it cleanly ends as music starts
                if mode == .applause && self.breakRemainingSec <= 2.5 && !hasTriggeredFadeOut {
                    hasTriggeredFadeOut = true
                    let fadeSec = max(1.0, self.breakRemainingSec)
                    ApplausePlayerService.shared.startFadeOut(duration: fadeSec)
                }
                
                if self.breakRemainingSec <= 0 {
                    self.finishBreakAndAdvance()
                }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        self.breakTimer = t
    }
    
    /// Finishes the break and proceeds to the next song, with a 4s silence pause if the upcoming dance is Paso Doble
    private func finishBreakAndAdvance() {
        self.stopBreak()
        
        let nextIndex = currentIndex + 1
        let entries = activePlaylist?.sortedEntries ?? []
        let nextTrack = (nextIndex < entries.count) ? entries[nextIndex].track : nil
        let isPasoDoble = (nextTrack?.danceType == .pasoDoble)
        
        if isPasoDoble {
            // Paso Doble regulation: applause fades out completely, wait 4 seconds of silence, then start song
            isBreakActive = true
            breakRemainingSec = 4.0
            
            breakTimer?.invalidate()
            let pasoTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] t in
                guard let self = self else {
                    t.invalidate()
                    return
                }
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.breakRemainingSec -= 1.0
                    if self.breakRemainingSec <= 0 {
                        self.stopBreak()
                        self.next()
                    }
                }
            }
            RunLoop.main.add(pasoTimer, forMode: .common)
            self.breakTimer = pasoTimer
        } else {
            self.next()
        }
    }
    
    public func skipBreak() {
        ApplausePlayerService.shared.stopImmediate()
        stopBreak()
        next()
    }
    
    public func addBreakTime(_ seconds: TimeInterval) {
        breakRemainingSec = max(0, breakRemainingSec + seconds)
    }
    
    public func stopBreak() {
        breakTimer?.invalidate()
        breakTimer = nil
        isBreakActive = false
        isBreakPaused = false
        breakRemainingSec = 0.0
        ApplausePlayerService.shared.stopImmediate()
    }
}
