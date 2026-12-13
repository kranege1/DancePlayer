# DancePlayer Architecture & Agent Index

> **AGENT INSTRUCTION:** Read this file first before scanning the codebase. Use this map to locate exact files and functions relevant to your task. Whenever you add, rename, delete, or significantly modify files, classes, or function signatures, you MUST update `agent.md` before finishing your task.

---

## 1. Project Overview & Tech Stack
- **Purpose:** Apple Multiplatform (macOS & iOS/iPadOS) audio player and tournament trainer for ballroom dancers and tournament marshals, supporting WDSF regulation timing, pitch-preserving tempo adjustment, automatic Beat 1 / bar-grid detection, live dance bucket sorting, and competition heat/final generation.
- **Tech Stack:** Swift 5.9+, SwiftUI, SwiftData, AVFoundation (`AVAudioEngine`, `AVAudioUnitTimePitch`), Apple Accelerate (`vDSP`), MediaPlayer (`MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`), Xcode 15+.
- **Entry Points:**
  - App Lifecycle: `DancePlayer/MyApp.swift` (`@main struct MyApp: App`)
  - Root Navigation & Adaptive Shell: `DancePlayer/ContentView.swift` (`struct ContentView: View`)

---

## 2. Directory & File Architecture

```
DancePlayer/
├── MyApp.swift                          # App lifecycle, SwiftData container setup, menu commands
├── AppLog.swift                         # DEBUG-only logging shim (silent in Release)
├── PrivacyInfo.xcprivacy                # App Store privacy manifest (UserDefaults / file timestamp)
├── ContentView.swift                    # Multiplatform root navigation (Sidebar on macOS, TabView on iOS)
├── Models/
│   ├── DanceType.swift                  # WDSF/WDC dance definitions, regulation BPM/MPM, classification rules
│   ├── Track.swift                      # SwiftData Track entity (metadata, ratings, beat grid, audio caching)
│   ├── Playlist.swift                   # SwiftData Playlist and PlaylistEntry entities
│   ├── BreakItem.swift                  # Competition round break structure and modes
│   └── PlayerSettings.swift             # Persistent user studio preferences and playback modes
├── Services/
│   ├── AudioEngineProtocols.swift       # Playback state enum & engine protocol definition
│   ├── AudioEngineService.swift         # Core AVAudioEngine player, time-stretching, cue & fade management
│   ├── QueueController.swift            # Playlist sequencing, track-to-break transitions, session persistence
│   ├── TagExtractionService.swift       # Audio tag reader (ID3 POPM, genre, title, dance inference)
│   ├── AudioMetadataWriterService.swift # ID3 POPM & atom rating writer back to source files
│   ├── AudioCacheManager.swift          # Sandbox local cache manager & file hashing
│   ├── FileAccessService.swift          # Security-scoped URL bookmarks for iCloud/local storage
│   ├── DownbeatDetectionService.swift   # Accelerate vDSP Beat 1 candidate phase detector
│   ├── TransientSnappingEngine.swift    # Sub-millisecond tap transient snapping engine
│   ├── BarGridSolver.swift              # OLS linear regression bar grid solver
│   ├── RhythmicCountingService.swift    # Real-time dance counting sync ("Zählweise der Tänzer")
│   ├── CompetitionFinalsGenerator.swift # WDSF 5-dance finals & multi-heat playlist builder
│   ├── AnnouncementService.swift        # Native speech synthesizer for tournament announcements
│   ├── SongIdentificationService.swift  # ShazamKit recognition, metadata + artwork backfill
│   ├── AudioPlayerFactory.swift         # AVAudioPlayer creation/prepare off the main thread
│   └── NowPlayingService.swift          # System Lock Screen & Now Playing media center integration
└── Views/
    ├── Player/
    │   └── PlayerView.swift             # Main player interface (time-stretching, counting pills, transport)
    ├── Library/
    │   ├── LibraryView.swift            # Song library, iCloud import, rating filters, duplicate removal
    │   └── ImportVisualizerView.swift   # Animated visualizer for live file routing into dance buckets
    ├── Buckets/
    │   └── DanceBucketsView.swift       # Dedicated bucket browser by Standard, Latin, and Social dances
    ├── Playlists/
    │   └── PlaylistsView.swift          # Competition finals generator UI and playlist queue inspector
    ├── Settings/
    │   └── SettingsView.swift           # Tournament timing, counting configuration, library maintenance
    ├── Stage/
    │   └── DancerStageView.swift        # 10-meter high-contrast stage view for tripod iPad / dance hall Mac
    └── Components/
        ├── BeatPillView.swift           # Visual rhythmic counting pill indicator
        ├── DanceBadgeView.swift         # Semantic WDSF dance category badge
        ├── TrackArtworkView.swift       # Rounded cover art; dance-coloured abbreviation placeholder
        ├── MarqueeText.swift            # Auto-scrolling single-line label for the mini player
        └── PlayerBannerBar.swift        # Shared now-playing / transport bar used by Player and every menu
```

### Detailed File Index

#### Root & App Lifecycle
- **`DancePlayer/MyApp.swift`**
  - *Responsibility:* Application entry point configuring SwiftData `ModelContainer` and macOS menu commands.
  - *Key Exports:*
    - `struct MyApp: App`
  - *Internal Dependencies:* `ContentView`, `Track`, `Playlist`, `PlaylistEntry`, `AudioEngineService`, `QueueController`.

- **`DancePlayer/ContentView.swift`**
  - *Responsibility:* Root navigation container managing macOS `NavigationSplitView` and iOS `TabView`.
  - *Key Exports:*
    - `enum NavigationSection: String, CaseIterable, Identifiable`: App sections (`player`, `library`, `buckets`, `playlists`, `setup`).
    - `struct ContentView: View`: Main host view with stage mode overlay and session restoration task.
  - *Internal Dependencies:* `PlayerView`, `LibraryView`, `DanceBucketsView`, `PlaylistsView`, `SettingsView`, `DancerStageView`, `QueueController`, `Track`, `Playlist`.

#### Models
- **`DancePlayer/Models/DanceType.swift`**
  - *Responsibility:* Defines standard/latin/social dances, regulation BPM/MPM, accent colors, counting patterns, and regex matching.
  - *Color palette:* the five Standard dances use the blue ramp Medium Blue `#1F73D9` → Midnight Blue `#0A1F61`; the five Social/Other dances use the green ramp Medium Green `#2A9E59` → Deep Pine `#0D4D29`. `DanceCategory.accentColor` gives Standard Royal Dark Blue `#1445A3`, Latin dark red `#C62828`, Social forest green `#1F7D42`; `finalsAccentColor` aliases it for finals. A `#Preview("Dance Palette")` renders both ramps and the category accents.
  - *Key Exports:*
    - `enum DanceCategory: String, CaseIterable, Identifiable, Codable`: `.standard`, `.latin`, `.social`.
    - `enum DanceType: String, CaseIterable, Identifiable, Codable`: 15 dances (`.waltz`, `.tango`, `.vienneseWaltz`, `.foxtrot`, `.quickstep`, `.samba`, `.chacha`, `.rumba`, `.pasoDoble`, `.jive`, `.discofox`, `.salsa`, `.bachata`, `.westCoastSwing`, `.other`).
    - `DanceType.match(from text: String) -> DanceType?`: Matches dance type by prioritized filename prefix, parent directory, and aliases.
    - *Paso Doble counting:* `CountingStyle.standardNumbers` uses `1, 2, 3, 4`; the 2/4 grid maps two bars to one phrase (`RhythmicCountingService.mapToPedagogicalIndex`), so each number highlights in turn while BPM/MPM math stays 2 beats per bar.
  - *Internal Dependencies:* None.

- **`DancePlayer/Models/Track.swift`**
  - *Responsibility:* SwiftData entity representing a persisted audio track.
  - *Key Exports:*
    - `@Model class Track`: Stores metadata, BPM, `qualityRating` (0-5★), `rhythmRating`, cue points, beat offsets (`beat1OffsetSec`), `bookmarkData`, `fileHash`, local cache paths, `identifiedAt` (Shazam success marker) and external-storage `artworkData`.
    - `func updateRating(_ newRating: Int)`: Updates memory rating and persists back to file on disk.
  - *Internal Dependencies:* `DanceType`, `AudioMetadataWriterService`, `FileAccessService`, `AudioCacheManager`.

- **`DancePlayer/Models/Playlist.swift`**
  - *Responsibility:* SwiftData entities for custom playlists and competition round lineups.
  - *Key Exports:*
    - `enum PlaylistEntryType: String, Codable`: `.track`, `.break`.
    - `@Model class PlaylistEntry`: Single item in a playlist referencing a `Track` or break config.
    - `@Model class Playlist`: Container holding cascade-deleting `entries`, break settings, and competition flags.
    - `Playlist.categoryAccent`: derived colour for UI (Standard blue, Latin amber, Social green, mixed purple, empty neutral).
    - `Playlist.finalsBadgeAssetName`: `FinalIconStandard` / `FinalIconLatin` for single-category finals, used everywhere a finals icon appears.
  - *Internal Dependencies:* `Track`, `BreakItem`.

- **`DancePlayer/Models/BreakItem.swift`**
  - *Responsibility:* Value structure representing tournament round pauses.
  - *Key Exports:*
    - `enum BreakMode: String, Codable, CaseIterable, Identifiable`: `.countdown`, `.applause`, `.silence`.
    - `struct BreakItem: Identifiable, Codable, Hashable, Sendable`: Holds break duration, mode, announcement text, and heat info.
    - `BreakMode.shortName`: compact labels (`Beeps`, `Applause`, `Silence`) for tight module headers.
  - *Internal Dependencies:* `DanceType`.

- **`DancePlayer/Models/PlayerSettings.swift`**
  - *Responsibility:* In-memory and persistent player configuration.
  - *Key Exports:*
    - `enum PlaySequence: String, Codable, CaseIterable`: `.defaultOrder`, `.rating`, `.shuffle`.
    - `enum AudioCountMode: String, Codable, CaseIterable`: `.muted`, `.voice`, `.metronome`, `.drum`.
    - `struct PlayerSettings: Codable, Sendable`: Holds tournament fade settings, countdown lead times, Bluetooth latency offsets, and `crossfadeEnabled` (default `false`).
  - *Internal Dependencies:* None.

#### Services
- **`DancePlayer/Services/AudioEngineProtocols.swift`**
  - *Responsibility:* Playback contract and state definitions.
  - *Key Exports:*
    - `enum PlaybackState: Sendable`: `.stopped`, `.playing`, `.paused`, `.inBreak(remainingSec:)`.
    - `protocol AudioEngineServiceProtocol`: Interface for audio players.
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/AudioEngineService.swift`**
  - *Responsibility:* Core audio engine managing `AVAudioEngine`, `AVAudioPlayerNode`, and `AVAudioUnitTimePitch`.
  - *Key Exports:*
    - `@Observable class AudioEngineService: @unchecked Sendable`: Singleton (`.shared`) for audio playback, pitch-preserving speed changes (`-30%` to `+30%`), cue points, and fade-outs.
    - `func loadTrack(from url: URL, cueStart: TimeInterval, targetPlaytime: TimeInterval) throws`
    - `func play()`, `func pause()`, `func stop()`, `func togglePlayPause()`
    - `func seek(to time: TimeInterval)`, `func setSpeed(percentage: Double)`
  - *Performed playtime:* `performedPlaytimeSec` accumulates only pieces that actually played (60 Hz tick distances, final piece banked on `pause()`). Cue starts, seeks, rewinds and pauses add nothing, replaying earlier parts keeps adding; reset by `loadTrack`.
  - *Mixer levels:* `PlayerSettings.musicMixGain(for:)` (1→0) and `.voiceMixGain(for:)` (0→1) are linear balance gains, both capped by `audioCountVolume`; the old 1.4× voice boost is gone so music and count share the same maximum. The engine applies the persisted master volume and music balance in `init` before the first track.
  - *Timers:* the `ApplausePlayerService` fade/burst/safety timers run on the main run loop and assert `MainActor.assumeIsolated`, so their actor-isolated playback state is touched synchronously.
  - *Crossfade:* `armCrossfadeIn(duration:)` ramps a freshly loaded track up from silence over 5 s; `applyCrossfadeIn(effectiveTime:baseVolume:)` owns the player volume while it runs.
  - *Threading:* the AVAudioEngine graph is built, connected and started on a worker thread (semaphore hand-off) because `AVAudioSession` activation inside those calls is flagged as a main-thread hang risk; it uses the macOS/iOS 27 throwing APIs (`connectNode(_:to:format:)`, `playAudio()`) instead of the deprecated `connect`/`play`; `play()` reactivates the session off-main via `activateAudioSession` and starts playback through a token-guarded completion.
  - *Internal Dependencies:* `DanceType`.

- **`DancePlayer/Services/QueueController.swift`**
  - *Responsibility:* Orchestrates playlist queue progression, track-to-break transitions, break timers, and session state.
  - *Key Exports:*
    - `@Observable class QueueController: @unchecked Sendable`: Singleton (`.shared`) managing queue state.
    - `func playSingleTrack(_ track: Track)`, `func loadPlaylist(_ playlist: Playlist, autoPlay: Bool)`
    - `func next()`, `func previous()`, `func togglePlayPause()`
    - `func restoreLastSession(allTracks: [Track], allPlaylists: [Playlist])`
    - `func savePlaybackState()`
  - *Crossfade:* with `settings.crossfadeEnabled`, `handleTrackCompletion` skips the inter-track break, advances immediately and arms the 5 s fade-in on the next track.
  - *Internal Dependencies:* `Playlist`, `Track`, `BreakItem`, `AudioEngineService`, `AudioCacheManager`, `FileAccessService`, `AnnouncementService`.

- **`DancePlayer/Services/TagExtractionService.swift`**
  - *Responsibility:* Asynchronously extracts audio metadata, parses ID3 POPM star ratings, and determines dance types.
  - *Key Exports:*
    - `struct ExtractedMetadata: Sendable`: Container for title, artist, danceType, bpm, qualityRating, durationSec.
    - `class TagExtractionService: Sendable`: Singleton (`.shared`) with `func extractMetadata(from fileURL: URL, fallbackURL: URL?) async -> ExtractedMetadata`.
    - `static func parsePOPMRating(from data: Data) -> Int?`
    - `static func mapPOPMByteToStars(_ byte: UInt8) -> Int`
  - *Internal Dependencies:* `DanceType`.

- **`DancePlayer/Services/AudioMetadataWriterService.swift`**
  - *Responsibility:* Modifies audio files on disk (ID3v2 POPM frames for MP3, QuickTime atoms for M4A) to save ratings.
  - *Key Exports:*
    - `class AudioMetadataWriterService: Sendable`: Singleton (`.shared`).
    - `func writeRating(_ stars: Int, to fileURL: URL) async throws`
    - `func starRatingToPOPM(_ stars: Int) -> UInt8`
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/AudioCacheManager.swift`**
  - *Responsibility:* Copies remote/iCloud audio files into sandbox local storage to guarantee 100% offline playback.
  - *Key Exports:*
    - `class AudioCacheManager: Sendable`: Singleton (`.shared`).
    - `func getOrCacheAudioFile(from sourceURL: URL, trackID: UUID) async throws -> URL`
    - `func localCacheURL(for track: Track) -> URL?`
    - `func computeFileHash(for url: URL) -> String`
    - `func cacheRelativePath(for trackID: UUID, fileExtension: String) -> String`
  - *Internal Dependencies:* `Track`.

- **`DancePlayer/Services/FileAccessService.swift`**
  - *Responsibility:* Manages persistent security-scoped bookmarks for files selected via `NSOpenPanel` or `fileImporter`.
  - *Key Exports:*
    - `class FileAccessService: Sendable`: Singleton (`.shared`).
    - `func createBookmarkData(for url: URL) -> Data?`
    - `func resolveBookmark(from data: Data) -> (url: URL, isStale: Bool)?`
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/DownbeatDetectionService.swift`**
  - *Responsibility:* Analyzes first 20 seconds of audio via `vDSP_vsq` energy downmix to calculate Beat 1 candidate phase.
  - *Key Exports:*
    - `class DownbeatDetectionService: Sendable`: Singleton (`.shared`).
    - `func detectCandidateBeat1(in fileURL: URL, danceType: DanceType, nominalBPM: Double) -> TimeInterval`
  - *Internal Dependencies:* `DanceType`.

- **`DancePlayer/Services/TransientSnappingEngine.swift`**
  - *Responsibility:* Snaps user tap timestamps to nearby transient kick/bass peaks within an 80ms window.
  - *Key Exports:*
    - `class TransientSnappingEngine: Sendable`: Singleton (`.shared`).
    - `func snapToNearestTransient(in fileURL: URL, tapTime: TimeInterval, windowSec: TimeInterval) -> TimeInterval`
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/BarGridSolver.swift`**
  - *Responsibility:* Fits linear bar grid ($t_i = t_0 + k_i \cdot T_{bar}$) using Ordinary Least Squares (OLS) regression over tapped anchors.
  - *Key Exports:*
    - `struct BarGridInfo: Sendable`: Holds `activeBarIndex`, `activeBeatIndex`, `beatFraction`, `currentBarStartTime`, `nextBarStartTime`.
    - `class BarGridSolver: Sendable`: Singleton (`.shared`).
    - `func solveLinearGrid(anchors: [TimeInterval], estimatedBarInterval: TimeInterval) -> (t0: TimeInterval, barInterval: TimeInterval)?`
    - `func computeGridInfo(at currentTime: TimeInterval, t0: TimeInterval, barInterval: TimeInterval, beatsPerBar: Int) -> BarGridInfo`
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/RhythmicCountingService.swift`**
  - *Responsibility:* Synchronizes real-time dance pedagogical tokens ("1", "2", "3", "a", "4"), haptics, and audio click generators.
  - *Mixer:* applies `PlayerSettings.musicMixGain` / `voiceMixGain` on each token trigger; moving the balance right fades the music down while raising the count by the same amount.
  - *Key Exports:*
    - `@Observable class RhythmicCountingService: @unchecked Sendable`: Singleton (`.shared`).
    - `func update(currentTime: TimeInterval, track: Track?, settings: PlayerSettings)`
  - *Internal Dependencies:* `Track`, `PlayerSettings`, `BarGridSolver`.

- **`DancePlayer/Services/CompetitionFinalsGenerator.swift`**
  - *Responsibility:* Automatically generates standard or latin 5-dance finals, rotating heats, and round breaks.
  - *Validation:* `generateFinal` is `throws` and raises `FinalGenerationError` when any of the five discipline dances has no eligible track; it never substitutes another dance's song (the old `?? availableTracks.first` fallback put Quicksteps into Latin finals).
  - *Key Exports:*
    - `class CompetitionFinalsGenerator: Sendable`: Singleton (`.shared`).
    - `enum Discipline: String, CaseIterable`: `.standard`, `.latin`.
    - `func generateFinal(...) -> Playlist`
  - *Internal Dependencies:* `DanceType`, `Track`, `Playlist`, `BreakItem`.

- **`DancePlayer/Services/AnnouncementService.swift`**
  - *Responsibility:* Native speech synthesis (`AVSpeechSynthesizer`) for announcing upcoming heats and dance types.
  - *Key Exports:*
    - `class AnnouncementService: NSObject, @unchecked Sendable`
    - `func speak(text: String, language: String)`
    - `func stop()`
  - *Threading:* atomic MP3s are created and prepared on a worker queue (`prepareToPlay()` activates the audio session), then started on the main queue; a generation token discards players prepared for a stopped/rewritten announcement.
  - *Dance matching:* `resolveAnnouncementSequence` matches whole words/phrases and prefers the longest keyword, so "Salsa" no longer hits Samba's "sa" alias and "Viennese Waltz" beats plain "Waltz". A DEBUG-only `debugAnnouncementFiles(for:)` reports the resolved files.
  - *Internal Dependencies:* None.

- **`DancePlayer/Services/SongIdentificationService.swift`**
  - *Responsibility:* Batch-recognises tracks with ShazamKit (`SHSignatureGenerator.signature(from:)` + `SHSession`), corrects title/artist and downloads cover artwork.
  - *Key Exports:*
    - `@Observable @MainActor class SongIdentificationService`: `.shared`, `start(tracks:context:)`, `cancel()`, progress counters and `currentTrackTitle`.
  - *Behaviour:* skips tracks with `identifiedAt != nil`, saves after each match, leaves not-found/failed tracks for a later run, and sleeps 150 ms between matches. Tries a signature at the cue start and, when nothing matches, a second one at 40 % of the track. Publishes live counts plus the last eight `RecognitionResult`s (original title, matched title/artist, no-match/failure detail) for the Settings card.
  - *Metadata fallback:* when Shazam finds nothing, `lookupMetadata` queries Deezer's search API by title (+ artist only if it is a real artist, not a dance name), picks the closest title (Levenshtein similarity ≥ 0.72), pulls title/artist/cover and stores `identificationSourceRaw = "metadata"`; these covers show a yellow "?" badge (Deezer covers are URL-based, `cover_xl`).
  - *Signatures:* 10 s read from the file start (resampled to 44.1 kHz when needed); a full-asset signature is rejected by ShazamKit as invalid. Surfaces Shazam errors (`lastError`) in the Settings card.
  - *Provisioning:* the Shazam catalog requires ShazamKit to be enabled for the app's App ID. The target now uses `com.gerald.DancePlayer` (team G5TABJE8Q2) and catalog access was verified (a too-short clip returns 201, not 202). The macOS target carries `com.apple.security.network.client` for catalog/artwork traffic.
  - *Internal Dependencies:* `Track`, `AudioCacheManager`, `FileAccessService`, ShazamKit.

- **`DancePlayer/Services/NowPlayingService.swift`**
  - *Responsibility:* Integrates with macOS / iOS Lock Screen and Now Playing controls via `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`.
  - *Key Exports:*
    - `class NowPlayingService: @unchecked Sendable`: Singleton (`.shared`).
    - `func updateNowPlaying(track: Track?, isPlaying: Bool, currentTime: TimeInterval, duration: TimeInterval, playbackRate: Double)`
  - *Internal Dependencies:* `AudioEngineService`, `QueueController`.

#### Views & Components
- **`DancePlayer/Views/Player/PlayerView.swift`**
  - *Responsibility:* Primary transport view featuring high-res timeline scrubber, A-B looper, speed slider, beat counting pills, and break banners.
  - *Module toggles:* `PlayerBubble` (`count`, `waveform`, `breakMode`, `progress`, `playlist`, `queue`) drives the toggle bar, which now sits in the bottom safe-area inset directly above the compact player banner. Compact widths show icons only (one row), regular widths icon + label. Icons: Count `number.circle.fill`, Waveform `waveform`, Break `pause.rectangle.fill`, Progress `chart.bar.xaxis`, Playlist `music.note.list`, Queue `list.number`.
  - *Detail bubbles:* every module renders in one shared `playerDetailBubble()` card (fill `Color(white: 0.145)`, 0.14 white stroke, soft shadow) so Count, Waveform, Break, Progress, Playlist and Queue stand clearly apart from the 0.08 window background. Progress has its own `PROGRESS` header and three labelled stat tiles — `Playtime` (sum of all played pieces — cue starts / seeks / pauses not counted), `Max playtime` (full song length) and `End time` (cue start + chosen target playtime, orange when it would run past the song) — with the +5s control in the End time tile; it also hosts the speed slider.
  - *Break module (compact, space-saving):* three slim rows on every device — header with `NEXT BREAK` + a segmented mode selector on the trailing edge (`breakModeSelector`: Beeps / Applause / Silence, icon-only on iPhone, `BreakMode.shortName`); a mini duration slider with the yellow duration value at its end; and one inline switch row (`breakOptionToggle`, `.small` style) for `Crossfade 5 s` (default off) and `Announcements` (default off). With crossfade on, the modes, slider and announcements are dimmed and disabled. The full explanation text and the old per-mode pill buttons were removed. The header no longer shows a "WDSF Timed" chip and the Dancer Count header no longer shows the counting-style badge.
  - *Progress module:* hosts the playback-speed slider (moved here from the pinned transport banner) plus two draggable markers on the bar: a white circle playhead for the current position (drag to scrub) and a small yellow tab at the end of the timed window (drag to set `settings.targetPlaytimeSec`, 10–300 s, clamped to the track). The `+5s` shortcut writes back to the settings so tab and value stay in sync.
  - *Adaptive layout:* `updateWaveformHeight()` grows `ScrollingWaveformView` from its 64 pt base into free vertical space (cap 220 pt) and falls back to 64 pt whenever the player would otherwise scroll. `fontScale` raises typography up to 1.2× on wide regular-width windows.
  - *Header:* the top of the player shows the active playlist/final only — official finals badge (or a category-tinted stack glyph for ordinary playlists), playlist name, `Competition Final`/`Playlist` and the track count. Song cover, title, artist and dance badge were removed here and live only in the pinned mini player; the old tap-to-expand artwork overlay is gone.
  - *Bottom banner:* the shared `PlayerBannerBar` component — cover artwork (44/50 pt), title and "artist • MPM" as `MarqueeText` (auto-scrolls when too long), star rating, transport on the trailing edge, and a thin current-position progress line (draggable to seek). `ContentView` places the same bar in a `VStack` below every non-player section, so it consumes layout space (not an overlay) and long lists can scroll fully above it; the Player screen keeps its own bar with the module toggles above it.
  - *All modules off:* when `visibleBubbles` is empty, the content area shows the current cover art (`playerArtworkHero`) in an inset, rounded frame (12/20 pt padding) using aspect-fit, or a dance-coloured placeholder; it is laid out above the bottom inset, so it can never overlap the module row or transport banner.
  - *Internal Dependencies:* `AudioEngineService`, `QueueController`, `RhythmicCountingService`, `PlayerSettings`, `SettingsView`, `BeatPillView`, `DanceBadgeView`.

- **`DancePlayer/Views/Library/LibraryView.swift`**
  - *Responsibility:* Music repository view supporting file import from iCloud Drive/local disk, star rating filters, live import visualization, and duplicate removal.
  - *Artwork:* each row shows `TrackArtworkView(data:danceType:size:)`; missing cover art falls back to a rounded tile in the dance colour with its abbreviation (SA, VW, WCS …).
  - *Internal Dependencies:* `Track`, `DanceType`, `TagExtractionService`, `AudioCacheManager`, `FileAccessService`, `DownbeatDetectionService`, `ImportVisualizerView`, `DanceBadgeView`, `TrackArtworkView`, `QueueController`.

- **`DancePlayer/Views/Library/ImportVisualizerView.swift`**
  - *Responsibility:* Animated modal display showing incoming tracks being analyzed and routed into dance bucket cards.
  - *Key Exports:*
    - `struct DroppedItem: Identifiable, Sendable`
    - `struct ImportVisualizerView: View`
  - *Internal Dependencies:* `DanceType`, `DanceBadgeView`.

- **`DancePlayer/Views/Buckets/DanceBucketsView.swift`**
  - *Responsibility:* Categorized browser grouping registered songs into Standard, Latin, and Social disclosure sections with direct batch playback and deduplication controls.
  - *Search:* a non-empty search hides the category overview and switches the list to flat song results (no category/dance headers), matched by title, artist, dance name, abbreviation or category; each row spells out the dance type (`TrackTitleCell.showsDanceType`, MPM and target playtime omitted). Empty dance buckets and categories are omitted from the grouped list and the overview pills.
  - *Key Exports:*
    - `struct DanceBucketsView: View`
  - *Internal Dependencies:* `Track`, `DanceType`, `AudioEngineService`, `QueueController`, `DanceBadgeView`.

- **`DancePlayer/Views/Playlists/PlaylistsView.swift`**
  - *Responsibility:* Interface to create and manage custom playlists and auto-generate WDSF Competition Finals.
  - *Final action:* the section header (`Playlists` + `New Playlist`) also has a sparkles `Final` button that presents the shared `GenerateFinalSheet`; generated finals are inserted and loaded into the queue without autoplay.
- *Category colours:* each row shows a `Playlist.categoryAccent` stripe (50 pt) plus the playlist title in the same accent colour at 21 pt; the song-count capsule sits directly below the title. Every row starts with a 50 pt leading badge: finals show their circular `FinalIconStandard` / `FinalIconLatin` artwork, ordinary playlists show a category-tinted `music.note.list` glyph on a matching circle. The break line was removed (break timing is not owned by the playlist), row padding is tightened, and the row actions are icon-only (add, queue, play, delete) with help/accessibility labels. On regular widths the actions sit inline on the right of the header (single 50 pt row); compact widths stack them beneath the title. The `#Preview` uses in-memory sample playlists to show Standard/Latin/Social side by side.
  - *Key Exports:*
    - `struct PlaylistsView: View`
  - *Internal Dependencies:* `Playlist`, `Track`, `CompetitionFinalsGenerator`, `QueueController`, `DanceBadgeView`.

- **`DancePlayer/Views/Settings/SettingsView.swift`**
  - *Responsibility:* Configuration modal for regulation fade times, counting mode, and studio maintenance (e.g. clearing all registered songs).
  - *Song Recognition card:* `SongIdentificationService` batch run with progress bar, current title/artist, live identified/no-match/failed counters, per-song result rows with artwork thumbnails and status badges, a "Recently identified" list (store-backed, sorted by `identifiedAt`, with artwork), cancel button and error details. The button counts tracks without `identifiedAt`.
  - *Music import row:* `musicCatalogSummary`, `importFilesButton(compact:)` and `openLibraryButton(compact:)` keep the card readable: on iPhone the summary sits above two equal-width buttons (Import / Open Library), on regular widths the buttons stay on one row and refuse to truncate.
  - *Key Exports:*
    - `struct SettingsView: View`
  - *Internal Dependencies:* `PlayerSettings`, `Track`, `Playlist`.

- **`DancePlayer/Views/Stage/DancerStageView.swift`**
  - *Responsibility:* Full-screen, high-contrast, large-typography display readable from 10 meters away during tournament training.
  - *Key Exports:*
    - `struct DancerStageView: View`
  - *Internal Dependencies:* `AudioEngineService`, `QueueController`, `RhythmicCountingService`, `DanceBadgeView`.

- **`DancePlayer/Views/Components/BeatPillView.swift`**
  - *Responsibility:* Animated capsule row showing the active beat in the bar with monospaced tokens.
  - *Key Exports:*
    - `struct BeatPillView: View(tokens: [String], activeIndex: Int, accentColor: Color, isLarge: Bool)`
  - *Internal Dependencies:* None.

- **`DancePlayer/Views/Components/DanceBadgeView.swift`**
  - *Responsibility:* Compact or full semantic badge showing dance abbreviation (e.g., `SW`, `TG`, `CC`) and background color.
  - *Key Exports:*
    - `struct DanceBadgeView: View(danceType: DanceType, isCompact: Bool)`
  - *Internal Dependencies:* `DanceType`.

---

## 3. Core Data Models & State Management

```
┌────────────────────────────────────────────────────────┐
│                   SwiftData Models                     │
│  ┌───────────────┐     ┌───────────────┐               │
│  │     Track     │◀───-┤ PlaylistEntry │               │
│  └───────────────┘     └───────┬───────┘               │
│                                │ (cascade)             │
│                        ┌───────▼───────┐               │
│                        │   Playlist    │               │
│                        └───────────────┘               │
└────────────────────────────────────────────────────────┘
                           ▲
                           │ Persistence & Query
┌──────────────────────────┴─────────────────────────────┐
│               Global Observable Singletons             │
│  • AudioEngineService.shared    (AVAudioEngine state)  │
│  • QueueController.shared       (Playlist & Breaks)    │
│  • RhythmicCountingService.shared (Bar/Beat Tracking)  │
└────────────────────────────────────────────────────────┘
```

- **Persistence Layer:** Uses SwiftData (`@Model Track`, `@Model Playlist`, `@Model PlaylistEntry`). Configured at the root `WindowGroup` in `MyApp.swift`. Views consume records via `@Query`.
- **Runtime Playback State:** Managed by `@Observable` singletons (`AudioEngineService.shared`, `QueueController.shared`, `RhythmicCountingService.shared`). Views bind to these using `@Bindable`.
- **Security & Caching:** Security-scoped bookmarks (`FileAccessService`) allow cross-session access to iCloud/external files. `AudioCacheManager` copies files into the app sandbox (`Application Support/AudioCache/`) keyed by track UUID.
- **Audio File Tag Sync:** User star ratings modified inside the app are written directly into physical audio files (`AudioMetadataWriterService`) in ID3v2 POPM frames (MP3) or QuickTime atoms (M4A).

---

## 4. Key Execution Flows

### 1. Song Import & Bucket Routing Flow
1. User selects files/folders in `LibraryView.swift` via `.fileImporter`.
2. `LibraryView.handleImportResult(_:)` starts security-scoped resource access and recurses into subdirectories.
3. For each file, `AudioCacheManager.getOrCacheAudioFile` copies the file to the local sandbox.
4. `TagExtractionService.extractMetadata` extracts tags (title, artist, BPM, POPM stars) and classifies the dance type using `DanceType.match(from:)`.
5. `DownbeatDetectionService.detectCandidateBeat1` uses Accelerate `vDSP` to estimate Beat 1.
6. A `Track` instance is inserted into SwiftData `modelContext` and saved.
7. `ImportVisualizerView` renders the live drop animation into the corresponding bucket.
8. `DanceBucketsView` automatically observes the updated `@Query var allTracks` and expands active categories.

### 2. Audio Playback & Beat Counting Loop
1. User taps play on a song in `PlayerView.swift`, `DanceBucketsView.swift`, or `LibraryView.swift`.
2. `QueueController.playSingleTrack(track)` prepares the local cached URL and invokes `AudioEngineService.loadTrack(...)`.
3. `AudioEngineService.play()` starts the `AVAudioPlayerNode` through `AVAudioUnitTimePitch`.
4. A high-frequency timer (30ms) in `PlayerView` invokes `RhythmicCountingService.update(...)`.
5. `BarGridSolver.computeGridInfo(...)` uses $t_0$ (`beat1OffsetSec`), `barInterval`, and elapsed time to calculate the active beat index and progress.
6. `BeatPillView` updates the highlighted beat pill in real time.
7. When playtime reaches regulation limit (e.g. 90s), `AudioEngineService` triggers a smooth fade-out and posts `.wdsfTrackDidFinish`.
8. `QueueController` receives notification and initiates round break countdown or advances to the next dance.

### 3. Tournament Final Generation Flow
1. User opens `PlaylistsView.swift` and selects discipline (`Standard` or `Latin`), heat count, and break duration.
2. User taps "Generate Final".
3. `CompetitionFinalsGenerator.generateFinal(...)` filters available tracks by dance and star rating, builds `PlaylistEntry` records, and creates a `Playlist(isCompetitionFinal: true)`.
4. The generated playlist is inserted into `modelContext` and loaded into `QueueController`.
5. `QueueController` starts playback of the first heat/dance, with automated speech announcements via `AnnouncementService`.

---

## 5. App Store Release

- **Artifacts:** `AppStore/` holds the distribution-signed `DancePlayer-1.0-1-ios.ipa`, `DancePlayer-1.0-1-macos.pkg`, export options, distribution summaries and the submission checklist. Regenerate with `xcodebuild archive` + `-exportArchive … -allowProvisioningUpdates` (cloud-managed Apple Distribution certificate).
- **Build settings:** version 1.0 / build 1; iOS/iPadOS + macOS only (visionOS removed); Hardened Runtime and App Sandbox on; outgoing network entitlement; `UIBackgroundModes = audio`; `ITSAppUsesNonExemptEncryption = false`; Music category.
- **Privacy:** `DancePlayer/PrivacyInfo.xcprivacy` declares no tracking/collected data and the required reasons for UserDefaults (CA92.1) and file timestamps (C617.1). Keep it in the synchronized `DancePlayer/` folder so it is copied to both bundles.
- **Logging:** use `debugLog` (never `print`) so Release binaries stay silent.
- **Release verification:** both Release builds and both archives succeed with zero source warnings; the IPA and PKG are signed with Apple Distribution (`get-task-allow = false`).
- **Before upload:** increment `CURRENT_PROJECT_VERSION`; provide privacy-policy/support URLs, screenshots, App Privacy answers and the ShazamKit-enabled App ID in App Store Connect.

## 6. Conventions & Constraints
- **Platform Independence:** Maintain macOS and iOS/iPadOS compatibility. Use conditional compilation (`#if os(macOS)` vs `#else`) for platform-specific UI styles (`.listStyle(.inset)` vs `.listStyle(.insetGrouped)`).
- **Pitch-Preserving Time Stretching:** Tempo changes MUST use `AVAudioUnitTimePitch.rate` with `overlap = 8.0` to prevent pitch shifts during dance training.
- **Dance Classification Priority:** In `DanceType.match(from:)`, longer multi-word dance names (`Slow Waltz`, `Slow Foxtrot`, `Paso Doble`, `Viennese Waltz`, `West Coast Swing`) MUST take precedence over shorter abbreviations to prevent false matches (e.g. `"sl"` for Salsa matching `"Slow Waltz"`).
- **Offline Reliability:** Never assume continuous access to iCloud URLs. Always resolve through `AudioCacheManager.localCacheURL(for:)` first before playing.
- **MainActor ModelContext Rule:** All SwiftData insertions and saves must be dispatched on `@MainActor` to prevent CoreData/SwiftData concurrency traps.
- **Default MainActor isolation:** the target compiles with `-default-isolation=MainActor`, so stateless helpers that run in background tasks are explicitly `nonisolated` (`FileAccessService`, `DownbeatDetectionService`, `TransientSnappingEngine`, `DanceType`, `ShazamMatcher`). Bookmark resolution/`startAccessingSecurityScopedResource` and DSP analysis therefore stay off the main actor.
