# User Requirements Specification (URS)
## DancePlayer: Native Apple Ecosystem Dance Training & Competition Audio Player
**Target Platforms:** macOS 14+, iOS 17+, iPadOS 17+ (Universal SwiftUI Multiplatform)  
**Document Version:** 1.1.0 (Apple HIG Enriched)  
**Status:** Approved for Implementation  
**Reference Benchmark:** [DancePlayer Web App](https://danceplayer.onrender.com)  
**Design Standard:** [Apple Human Interface Guidelines (HIG)](https://developer.apple.com/design/human-interface-guidelines/)

---

## 1. Executive Summary & Purpose

### 1.1 Project Overview
DancePlayer is a specialized, professional-grade audio playback, practice, and competition management application tailored specifically for ballroom, latin, and social dancers, dance teachers, adjudicators, and tournament DJs.

While the existing web reference (`https://danceplayer.onrender.com`) proved the functional concepts of dance categorization, WDSF tournament timings, and rhythmic counting helpers, it is inherently constrained by browser sandbox limitations (Safari IndexedDB audio quotas, lack of direct file tag editing, audio thread latency, and offline unreliability in studio basements).

This specification details the complete transition to an **exclusively native Apple ecosystem application** running across **macOS, iOS, and iPadOS**. It leverages Apple native frameworks (`AVFoundation`, `AVAudioEngine`, `CoreAudio`, `CoreHaptics`, `MediaPlayer`, `SwiftData`, `AppIntents`, and `SwiftUI`) to deliver:
1. Low-latency, hardware-accelerated time-stretching (speed adjustment without pitch alteration).
2. Direct iCloud Drive integration with an automatic, high-performance local sandbox audio cache.
3. In-place ID3 POPM rating read/write capabilities (eliminating external helper utilities).
4. Interactive rhythmic beat counting ("Zählweise der Tänzer") with real-time dynamic phrase mapping.
5. Automated WDSF/WDC 5-dance competition finals and multi-heat generator with customizable break intervals and announcements.
6. Advanced dancer-specific features benchmarked against industry applications (Anytune, Tempo SlowMo, ShowCueSystems), including A-B looping trainers, Bluetooth foot-pedal integration, and Apple Watch remote control.
7. **Complete compliance with the Apple Human Interface Guidelines (HIG)** across typography, color hierarchy, SF Symbols, layout adaptivity, haptic feedback, accessibility, and system media integration (`MPNowPlayingInfoCenter`).

---

## 2. Analysis of the Reference Web Application (`danceplayer.onrender.com`)

The reference web application was thoroughly analyzed to preserve and elevate every established feature:

```mermaid
flowchart TD
    subgraph WebApp [Existing Web Application: danceplayer.onrender.com]
        UI[Web UI: HTML5 / React / CSS]
        IDB[(IndexedDB Local Audio Store)]
        WA[Web Audio API: Oscillator / AudioContext]
        MB[MusicBrainz & Grok API Integrations]
        PWA[Safari PWA Cache]
    end

    subgraph NativeApp [New Native Apple Solution: DancePlayer]
        SwiftUI[Native SwiftUI: macOS / iPadOS / iOS]
        AVEngine[AVAudioEngine & AVAudioUnitTimePitch]
        Cache[iCloud Drive + Sandbox Local Disk Cache]
        SwiftData[(SwiftData & In-Place ID3/POPM Tag Writer)]
        HIG[Apple HIG System: SF Symbols / Dynamic Type / Haptics]
        HW[Bluetooth Foot Pedals / Apple Watch / Live Activities]
    end

    WebApp -.->|Superseded by Native Architecture| NativeApp
```

### 2.1 Core Feature Inventory from Reference
1. **Dance Categorization & Metadata:**
   - **International Latin (5 dances):** Samba (`SA`), Cha Cha Cha (`CC`), Rumba (`RB`), Paso Doble (`PD`), Jive (`JV`).
   - **International Standard (5 dances):** Slow Waltz (`SW`), Tango (`TG`), Viennese Waltz (`VW`), Slow Foxtrot (`SF`), Quickstep (`QS`).
   - **Social & Others:** Discofox, Salsa, Bachata, West Coast Swing, Other (`OTH`).
   - **Folder Alias Parser:** Automatic dance style inference from directory structures (e.g., `langsamer walzer` $\rightarrow$ Waltz, `cha-cha` $\rightarrow$ ChaCha, `paso` $\rightarrow$ Paso Doble).
   - **ID3 Star Rating Detection:** Extraction of POPM (Popularimeter) ratings (1 to 5 stars) directly from audio file tags.
   - **Online Metadata Enrichment:** MusicBrainz Lucene queries and xAI Grok API parsing for unstructured filenames.

2. **Playback Engine & Controls:**
   - **Pitch-Preserved Time Stretching:** Variable playback speed (-30% to +30%) without altering musical pitch.
   - **WDSF Timed Mode:** Regulation tournament playback duration (default 90 seconds) with automated 5-second linear/exponential fade-out and custom cue start points.
   - **Play Sequences:** Default playlist order, rating-based ("Best to Worst"), and Shuffle.

3. **Rhythmic Counting Engine ("Zählweise der Tänzer"):**
   - Real-time beat tracking synchronized to dance-specific meter:
     - **Cha Cha Cha:** `2 - 3 - 4 & 1` or `1 - 2 - 3 - 4`
     - **Rumba:** `2 - 3 - 4 - 1`
     - **Samba:** `1 a 2` or `1 & 2` or `1 - 2`
     - **Waltz & Viennese Waltz:** `1 - 2 - 3` or `1-6 (2 Bars)`
     - **Tango:** `Slow - Slow - Quick - Quick - Slow` / `1 - 2 - 3 - 4`
     - **Paso Doble:** March meter (`1 - 2`) with 8-beat/4-bar flamenco highlight phrase mapping.
     - **Foxtrot & Quickstep:** `Slow - Quick - Quick` / `1 - 2 - 3 - 4`.
   - **Audio Count Output Modes:** `Muted`, `Voice` (spoken count tokens), `Metronome`, `Drum`.
   - **Latency Calibration:** Interactive tap-tempo latency calibration measuring physical response delay in milliseconds.

4. **Competition Finals & Practice Modes:**
   - **Auto-Create Final Playlist:** Single-click generation of a 5-dance regulation final (Standard or Latin).
   - **Multi-Heat Support:** Configure 1, 2, or multiple heats with options for "Same song for all heats" or rotation.
   - **Automated Breaks:** Configurable pause intervals between songs (e.g., 15s) with modes: `Countdown` (visual/audio beeps), `Applause`, or `Silence`.
   - **Dance Announcements:** Text-to-speech announcement of upcoming dances and heat numbers.

### 2.2 Critical Pain Points in Web App Resolved by Native Implementation
| Web App Limitation | Native Apple Solution |
| :--- | :--- |
| **Storage Eviction:** Safari PWA storage can be purged unpredictably by iOS. | **Persistent Sandbox & iCloud:** Files safely tracked via Security-Scoped Bookmarks and persistent local container storage. |
| **Read-Only Tag Dilemma:** Required an external "Desktop Helper Tool" because browsers cannot write ID3 tags to disk. | **Native In-Place Tag Writing:** Direct writing of POPM ratings and BPM metadata into MP3/M4A/AIFF files. |
| **Audio Latency & Jitter:** Web Audio buffer scheduling experiences thread priority jitter when UI is active. | **Hardware Real-Time Audio:** `AVAudioEngine` and CoreAudio real-time priority threads with sub-10ms response. |
| **No Hands-Free Operation:** Requires touching phone/laptop screen with sweaty hands during dance practice. | **External Hardware Support:** BLE Foot Pedals (AirTurn/PageFlip), Apple Watch, and lock-screen Live Activities. |
| **Generic Non-HIG UI:** Web controls lack platform consistency, system font hierarchy, and tactile feedback. | **Full Apple HIG Compliance:** Native typography, SF Symbols, CoreHaptics, Dynamic Type, and platform windowing. |

---

## 3. System Architecture & Technical Foundation

```mermaid
graph TD
    subgraph UI Layer [Native Multiplatform SwiftUI Layer - Apple HIG]
        MacView[macOS Window & Menu Bar Extra]
        iPadView[iPadOS Stage Manager & Split Views]
        iOSView[iOS Dynamic Island & Player Sheets]
        WatchView[watchOS Remote Companion]
    end

    subgraph Business Layer [Domain Services & ViewModels]
        PlayerVM[Player & Queue ViewModel]
        LibraryVM[Library & Import ViewModel]
        FinalsVM[Competition Finals ViewModel]
        CountingEngine[Rhythmic Counting & Calibration Service]
    end

    subgraph Audio Subsystem [CoreAudio / AVFoundation]
        Engine[AVAudioEngine]
        TimePitch[AVAudioUnitTimePitch (-30% to +30%)]
        PlayerNode[AVAudioPlayerNode]
        SynthNode[AVAudioUnitSampler / SpeechSynthesizer]
        HapticsNode[CoreHaptics Engine]
    end

    subgraph Data & Storage [Persistence & Files]
        SwiftDataDB[(SwiftData Store)]
        iCloudProvider[iCloud Drive Security-Scoped Access]
        LocalCache[Sandbox Local Disk Audio Cache]
        TagLib[Native ID3 / POPM / AVMetadata Writer]
    end

    subgraph System Integration [Apple Platform Frameworks]
        NowPlaying[MPNowPlayingInfoCenter]
        RemoteCommands[MPRemoteCommandCenter]
        ActivityKit[Live Activities / Dynamic Island]
        AudioSession[AVAudioSession Management]
    end

    UI Layer --> Business Layer
    Business Layer --> Audio Subsystem
    Business Layer --> Data & Storage
    Business Layer --> System Integration
```

### 3.1 Technology Stack
- **Target OS:** macOS 14.0+, iOS 17.0+, iPadOS 17.0+
- **Language & Runtime:** Swift 6 with strict concurrency checking (`Sendable`, `actor`, `MainActor`)
- **UI Framework:** SwiftUI with native Apple HIG controls (no web views or hybrid shells)
- **Design System:** Apple Human Interface Guidelines (SF Symbols 5/6, San Francisco Typography, Dynamic Colors)
- **State Management:** Swift Observation Framework (`@Observable`)
- **Persistence:** SwiftData backed by SQLite
- **Audio Processing:** `AVAudioEngine`, `AVAudioPlayerNode`, `AVAudioUnitTimePitch`, `CoreAudio`
- **System Media Integration:** `MediaPlayer` (`MPNowPlayingInfoCenter`, `MPRemoteCommandCenter`)
- **Sensory Feedback:** `CoreHaptics` and `UIImpactFeedbackGenerator`
- **Speech & Announce:** `AVSpeechSynthesizer` with system neural voice selection (German/English)
- **File System:** `NSFileCoordinator`, `URL` Security-Scoped Bookmarks, `UniformTypeIdentifiers`

---

## 4. Detailed Functional Requirements (FR)

### FR-01: iCloud Audio Sourcing & Local Sandbox Caching
* **FR-01.1 Direct iCloud Picker:** The user must be able to import individual audio files, folders, or entire music libraries directly from iCloud Drive or local Files app using `.fileImporter`.
* **FR-01.2 Security-Scoped Bookmarks:** The app must persist access across application launches using persistent security-scoped bookmarks (`URL.bookmarkData(options: .withSecurityScope, ...)`).
* **FR-01.3 Automated On-Demand Local Caching:**
  - When an iCloud file is queued for playback or added to an active playlist, the app must automatically download and copy the file into the App Sandbox container (`Application Support/AudioCache/`).
  - Playback must occur directly from the fast local SSD/flash cache to ensure zero network latency, stutter-free time-stretching, and instant scrubbing.
* **FR-01.4 Cache Manager & Eviction Policy:**
  - Users can configure maximum cache storage (e.g., 5 GB, 20 GB, or Unlimited).
  - Cache uses LRU (Least Recently Used) eviction for non-favorited files while maintaining metadata in SwiftData.
  - A manual "Preload All Playlist Tracks to Local Storage" button must be available for offline dance hall prep.

### FR-02: Native High-Fidelity Audio Engine & Time-Stretching
* **FR-02.1 Engine Architecture:** Audio playback must be built on `AVAudioEngine` connecting an `AVAudioPlayerNode` through an `AVAudioUnitTimePitch` unit to the engine's `mainMixerNode`.
* **FR-02.2 Tempo Control (Pitch-Preserved):**
  - Variable speed range: $-30\%$ to $+30\%$ in $1\%$ increments (and fine-step $0.5\%$ increments).
  - Musical pitch must remain perfectly constant (time-stretching algorithm set to `.spectral` or `.timeDomain` for dance percussion clarity).
* **FR-02.3 Independent Pitch Tuning:**
  - Independent pitch shift controls ($-6$ to $+6$ semitones) for vocal tuning or key change without affecting speed.
* **FR-02.4 WDSF Regulation Timed Playback:**
  - Configurable tournament timer (default: 90 seconds, adjustable from 30s to 180s).
  - Configurable cue start offset (start song at $N$ seconds into the track to skip long intros).
  - Automated exponential fade-out over a configurable window (default: 5.0 seconds).
  - Visual cue bar indicating current position, fade window, and time remaining until completion.

### FR-03: Rhythmic Counting, Beat 1 Anchoring & Auto-Detection Engine ("Zählweise")
* **FR-03.1 Human Tap Anchoring & Physical Latency Limitations:**
  - In ballroom/latin dance practice, the exact start of the rhythmic phrase (Measure 1, Beat 1) is paramount for choreography entry.
  - Because human motor tapping exhibits unavoidable reaction-time jitter ($\pm 30\text{--}80\text{ms}$), relying purely on raw tap timestamps causes phase offsets and audible metronome misalignment.
* **FR-03.2 Clean Mathematical Calculation of Subsequent Beat 1s:**
  - **Transient Peak Snapping (Zero-Latency Alignment):** When the user taps "Beat 1" at timestamp $t_{\text{tap}}$, the audio engine inspects the audio buffer within a localized window $[t_{\text{tap}} - 80\text{ms}, t_{\text{tap}} + 80\text{ms}]$ using Apple's `Accelerate` (vDSP) framework. The anchor point automatically snaps to the nearest low-frequency transient peak (kick drum or double-bass attack), completely neutralizing human motor delay and touch-screen latency.
  - **Single-Tap Global Grid Propagation:** Leveraging the strict-tempo nature of ballroom/competition music, once Beat 1 is snapped at $t_0$ and the track BPM is known (from ID3 tag or meter analysis), the entire song's bar grid is deterministically computed in forward and reverse:
    $$\text{Beat}_1(k) = t_0 + k \cdot T_{\text{bar}} = t_0 + k \cdot \left(\frac{\text{BeatsPerBar} \times 60}{\text{BPM}}\right), \quad k \in \mathbb{Z}$$
  - **Closed-Form Linear Regression (Multi-Tap Anchoring):** If the user taps multiple Beat 1 anchors throughout the song (e.g., at bar 1, bar 16, bar 32), the system solves for zero-phase $t_0$ and bar interval $T_{\text{bar}}$ using Ordinary Least Squares (OLS) regression over the observed pairs $(k_i, t_i)$. This yields sub-millisecond tempo precision and prevents cumulative drift across a 3-minute track.
  - **Phase-Shift Nudge ($\pm 1$ Beat):** A dedicated quick-action button allows shifting the active phase by $\pm 1$ or $\pm 2$ beats without re-tapping (essential when Latin tracks feature ambiguous pickup bars or syncopated intro phrases).
* **FR-03.3 Automatic Beat 1 (Downbeat) Identifier:**
  - **Native DSP Downbeat Analyzer (`Accelerate` / `vDSP` - Free & Built-In):**
    - Applies a 2nd-order Butterworth low-pass filter ($f_c \approx 150\text{Hz}$) to isolate percussive downbeat transients.
    - Computes spectral flux / onset detection function (ODF) via `vDSP_fft_zrip`.
    - Scores candidate downbeat phases $\phi \in [0, T_{\text{bar}})$ across the first 16 bars:
      $$S(\phi) = \sum_{k=0}^{15} \text{ODF}(\phi + k \cdot T_{\text{bar}})$$
    - The phase $\phi^*$ maximizing cumulative transient energy is selected as the candidate Beat 1.
    - *Footprint:* 100% free, 0 MB binary overhead, pure Swift/vDSP, executes in $<100\text{ms}$ on Apple Silicon.
  - **Pretrained CoreML Downbeat Neural Network (`BeatNet` / `WaveBeat` - Free & Open Source):**
    - Employs a lightweight Convolutional Recurrent Neural Network (CRNN) model (available under MIT/Apache 2.0 licenses).
    - Takes a log-mel spectrogram as input and outputs frame-by-frame joint probabilities for `P(beat)` and `P(downbeat)`.
    - Runs accelerated on the Apple Neural Engine (ANE) with $>95\%$ downbeat accuracy, even on syncopated Latin music (Cha Cha, Samba, Rumba) where acoustic accents do not fall on beat 1.
  - **Hybrid "Smart Assist" User Flow:**
    - On file import, the app automatically predicts the candidate Beat 1 and displays a subtle golden marker on the waveform.
    - The user can either accept the automatic Beat 1 with zero clicks, tap once to snap-align, or use the Phase-Shift nudge.
* **FR-03.4 Dance-Specific Counting Mapping:**
  - Dynamic phrase mapping reflecting standard dance pedagogy:
    - **Samba:** Polyrhythmic bounce counts (`1 a 2` with weight distribution $0.75s, 0.25s, 1.0s$).
    - **Cha Cha Cha:** Chassé timing (`2 - 3 - 4 & 1`).
    - **Rumba:** Delay on count 1 (`2 - 3 - 4 - 1`).
    - **Slow Waltz / Viennese Waltz:** 3/4 rise-and-fall timing (`1 - 2 - 3`, 2-bar `1 - 6`).
    - **Tango:** Staccato timing (`Slow Slow Quick Quick Slow`).
    - **Paso Doble:** Dual march counting (`1 - 2 - 1 - 2`) with highlight phrase synchronization (Highlight 1, 2, and 3).
    - **Foxtrot & Quickstep:** `Slow - Quick - Quick` / `1 - 2 - 3 - 4`.
* **FR-03.5 Audio Counting Modes:**
  - `Muted`: Visual count only.
  - `Voice`: Natural spoken counts ("One, Two, Cha-Cha, One" or "One, Two, Three").
  - `Metronome`: High-pitch accent on beat 1, low click on weak beats.
  - `Drum`: Snare/Kick acoustic percussion samples.
  - Audio count volume and offset adjustment ($\pm 200\text{ms}$) to align with wireless Bluetooth speaker latencies.
* **FR-03.6 Interactive Tap Latency Calibration:**
  - Integrated calibration screen where the user taps in sync with 10 random audio beeps.
  - Calculates the user's hardware/human tap latency and applies it automatically to beat alignment.

### FR-04: Competition Finals & Multi-Heat Generator
* **FR-04.1 Automated 5-Dance Finals Generation:**
  - Single-click generation for:
    - **Standard Final:** Slow Waltz $\rightarrow$ Tango $\rightarrow$ Viennese Waltz $\rightarrow$ Slow Foxtrot $\rightarrow$ Quickstep.
    - **Latin Final:** Samba $\rightarrow$ Cha Cha Cha $\rightarrow$ Rumba $\rightarrow$ Paso Doble $\rightarrow$ Jive.
  - Optional inclusion of 10-Dance combined finals.
* **FR-04.2 Quality Rating Filtering:**
  - Allows generating finals only from songs rated $\ge 3\text{ stars}$, $\ge 4\text{ stars}$, or exactly $5\text{ stars}$.
* **FR-04.3 Multi-Heat Tournament Mode:**
  - Configurable heat count ($1, 2, 3, 4\dots$ heats).
  - Mode A: "Same song for all heats" (standard competition fair-testing rule).
  - Mode B: "Unique song per heat" (variety practice).
* **FR-04.4 Tournament Inter-Dance Breaks:**
  - Configurable pause between dances (e.g., 10s to 60s, default 15s).
  - Break Modes:
    - `Countdown`: Audio count-in beeps (at $-3, -2, -1$ sec) + visual countdown bar.
    - `Applause`: Realistic crowd applause audio playback simulating competition atmosphere.
    - `Silence`: Pure silent pause.
* **FR-04.5 Spoken Tournament Marshalling Announcements:**
  - Native `AVSpeechSynthesizer` speaks upcoming round details (e.g., *"Heat 1, Slow Foxtrot"*).
  - Configurable language (`en-US` or `de-DE`).

### FR-05: Native In-Place File Tag Editing & Metadata Architecture
* **FR-05.1 Direct ID3 POPM Star Rating Editing:**
  - Unlike the web app, the native app must write star ratings (0 to 5 stars) directly into the physical audio file's ID3v2 POPM frame or MP4 `rate` tag.
  - Changes made in the app immediately reflect in Finder, Music app, and DJ software.
* **FR-05.2 Automatic Folder & Tag Inference:**
  - Scans folder hierarchies using aliases (`DANCE_FOLDER_ALIASES`) to classify untagged tracks.
  - Detects BPM and embeds it into the ID3 `TBPM` tag.
* **FR-05.3 Track Editor Sheet:**
  - Native HIG modal sheet to modify: Title, Artist, Dance Type, Quality Rating (0-5★), Rhythm Rating, Cue Start Time, Target Duration, and Beat 1 Alignment.

### FR-06: Multiplatform Adaptive Interface (macOS, iPadOS, iOS)
* **FR-06.1 macOS HIG Desktop Experience:**
  - Standard 3-column `NavigationSplitView` (Sidebar: Libraries, Playlists, Finals; Center: Track List / Queue; Right: Inspector & Dynamic Counter).
  - Native macOS Menu Bar integration (`AppMenu`, `File`, `Edit`, `Playback`, `View`, `Window`) with global keyboard shortcuts (Space: Play/Pause, Up/Down: Speed $\pm 1\%$, $\text{Cmd}+\text{Right}$: Next Dance).
  - macOS Menu Bar Extra (`MenuBarExtra`) providing a persistent mini transport control directly in the macOS status bar.
* **FR-06.2 iPadOS HIG Stand Experience:**
  - Optimized for studio stand mounting with iPad Stage Manager, Split View, and Slide Over.
  - Pointer interaction with magnetic hover effects on transport controls.
  - High-Contrast "Dancer View": 10-meter readable typography for current dance style, tempo, remaining time, and beat number.
* **FR-06.3 iOS HIG Mobile Experience:**
  - Single-hand navigation with collapsible bottom player sheet via `.presentationDetents([.fraction(0.12), .large])`.
  - Dynamic Island and Lock Screen Live Activities displaying round countdown and current dance badge.

---

## 5. Apple Human Interface Guidelines (HIG) Design System

To ensure DancePlayer feels completely native, intuitive, and deeply integrated into the Apple ecosystem, the following explicit Apple HIG foundations and interaction patterns are codified as mandatory requirements:

```mermaid
flowchart TD
    subgraph HIGFoundations [HIG Foundations]
        Typo[Typography: San Francisco & SF Mono Tabular]
        Color[Color & Semantic Materials: Light/Dark & High Contrast]
        Icons[Iconography: SF Symbols 5/6 Variable Color]
        Haptics[Feedback: CoreHaptics & System Sounds]
        A11y[Accessibility: VoiceOver & Dynamic Type]
    end

    subgraph HIGPatterns [HIG Interaction Patterns]
        Nav[Navigation: NavigationSplitView & Sheets]
        Media[Media: MPNowPlayingInfoCenter & MPRemoteCommand]
        LiveAct[Glanceability: Live Activities & Dynamic Island]
        Controls[Controls: Steppers, Sliders, Context Menus]
        Touch[Ergonomics: Minimum 44x44pt & 60x60pt Stage Mode]
    end

    HIGFoundations --> HIGPatterns
```

### 5.1 Typography: San Francisco & Tabular Numerals
* **System Typefaces:** Exclusively use Apple's San Francisco family:
  - **SF Pro:** Primary interface text, titles, buttons, and navigation labels.
  - **SF Mono with Tabular Numerals (`.monospacedDigit()`):** Mandatory for all dynamic musical metrics, including:
    - Beat counter pills (`1`, `2`, `3`, `4`, `&`, `a`).
    - BPM readouts (e.g., `128 BPM`, `+2.5%`).
    - Timers and timecodes (`01:30`, remaining countdowns, latency in milliseconds).
    *Rationale:* Prevents distracting horizontal text jitter as digits change during real-time playback.
* **Dynamic Type Scaling:**
  - All text styles must use Apple's semantic font styles (`.largeTitle`, `.title`, `.title2`, `.title3`, `.headline`, `.subheadline`, `.body`, `.callout`, `.footnote`, `.caption`).
  - Layouts must dynamically expand vertically without clipping text when accessibility text sizes are enabled.

### 5.2 Color, Materials & Contrast Hierarchy
* **Semantic System Colors:**
  - Primary text: `Color(.label)`
  - Secondary text: `Color(.secondaryLabel)`
  - Backgrounds: `Color(.systemBackground)`, `Color(.secondarySystemBackground)`
  - Translucency: Use native SwiftUI materials (`.regularMaterial`, `.ultraThinMaterial`) for player floating bars and sidebars.
* **Dance Style Semantic Color Palette:**
  Each dance style is assigned a recognizable, distinctive accent color that adapts harmoniously across Light and Dark appearances:
  - **Samba:** Amber Gold (`#E67E00` Light / `#FFA726` Dark)
  - **Cha Cha Cha:** Crimson Flame (`#C0392B` Light / `#EF5350` Dark)
  - **Rumba:** Royal Orchid (`#8E44AD` Light / `#AB47BC` Dark)
  - **Paso Doble:** Bullring Ochre (`#B8860B` Light / `#FFD54F` Dark)
  - **Jive:** Vivid Magenta (`#D81B8A` Light / `#F06292` Dark)
  - **Slow Waltz:** Ocean Sapphire (`#1565C0` Light / `#42A5F5` Dark)
  - **Tango:** Midnight Slate (`#37474F` Light / `#78909C` Dark)
  - **Viennese Waltz:** Imperial Emerald (`#00897B` Light / `#26A69A` Dark)
  - **Slow Foxtrot:** Forest Pine (`#2E7D32` Light / `#66BB6A` Dark)
  - **Quickstep:** Electric Tangerine (`#F57C00` Light / `#FF9800` Dark)
  - **Other / Social:** Cool Steel (`#546E7A` Light / `#90A4AE` Dark)
* **Differentiate Without Color:**
  - Never convey dance style or quality rating solely through color. Color badges must always be accompanied by text abbreviations (e.g. `[TG]`, `[CC]`) and numeric star counts (`5★`).
* **Studio High-Contrast Dark Mode:**
  - Specialized high-contrast mode meeting WCAG 2.1 AAA contrast ratios ($> 7:1$) to ensure readability on dance floor stands from 10 meters away in dim ballroom practice halls.

### 5.3 Iconography: SF Symbols 5 & 6
* Standardized semantic glyphs:
  - Playback Transport: `play.fill`, `pause.fill`, `forward.fill`, `backward.fill`, `stop.fill`.
  - Looping & Speed: `repeat`, `repeat.1`, `shuffle`, `gauge.with.needle`, `slider.horizontal.3`.
  - Rhythm & Metronome: `metronome`, `waveform`, `music.note.list`, `timer`.
  - Ratings & Stars: `star.fill`, `star.leadinghalf.filled`, `star`.
  - Marshalling & Breaks: `speaker.wave.3.fill`, `mic.fill`, `hands.clap.fill`, `bell.fill`.
  - Hardware & Cloud: `icloud.and.arrow.down`, `applewatch`, `airplayaudio`, `pedal.brake.fill`.
* **Symbol Rendering Modes:** Use `hierarchical` and `palette` rendering modes to convey secondary states (e.g., active vs muted counting modes).

### 5.4 Sensory Feedback & CoreHaptics
* **Tactile Haptic Feedback (iOS/iPadOS):**
  - **Downbeat (Beat 1):** Heavy impact (`UIImpactFeedbackGenerator(style: .heavy)`) reinforcing the rhythmic pulse.
  - **Subdivisions / Weak Beats:** Subtle light tick (`UIImpactFeedbackGenerator(style: .light)`).
  - **Countdown Inter-Dance Beeps:** Rigid impact at $-3, -2, -1$ seconds (`UIImpactFeedbackGenerator(style: .rigid)`).
  - **Tap Latency Calibration:** Sensory synchronization burst confirming physical contact.
* **Audio Session Management:**
  - Audio category set to `AVAudioSession.Category.playback` with mode `.default`.
  - Proper route change handling: Automatically pause playback if headphones or Bluetooth speakers are disconnected (`AVAudioSession.routeChangeNotification`) to avoid unintended loud playback in studio environments.
  - Interruption handling: Graceful pause and resume on phone calls and alarm interruptions.

### 5.5 System Media Integration: Now Playing & Remote Commands
* **`MPNowPlayingInfoCenter`:**
  - Publish rich metadata: Track Title, Artist, Dance Type (as Album title), high-resolution artwork, playback duration, current elapsed time, and `MPNowPlayingInfoPropertyPlaybackRate` reflecting real-time time-stretched speed.
* **`MPRemoteCommandCenter`:**
  - Support lock screen, Apple Watch, Control Center, and headphone/AirPods remote commands:
    - `playCommand` / `pauseCommand` / `togglePlayPauseCommand`.
    - `changePlaybackPositionCommand` (scrubbing from lock screen).
    - `skipForwardCommand` / `skipBackwardCommand` (jump 1 phrase / 8 beats).
    - `changePlaybackRateCommand` (stepping speed from remote devices).

### 5.6 Touch Targets, Layout & Ergonomics
* **Apple Standard Touch Targets:**
  - Minimum touch target size on iOS/iPadOS is **$44 \times 44\text{ pt}$**.
  - Minimum interactive size on macOS is **$28 \times 28\text{ pt}$**.
* **Dancer Stage Mode Ergonomics:**
  - Transport buttons (Play/Pause, Next Dance, Tempo Steppers) expand to **$64 \times 64\text{ pt}$** or larger with distinct separation ($> 16\text{ pt}$ padding) to prevent erroneous taps when approaching an iPad mounted on a tripod stand while moving.
* **Safe Area & Windowing:**
  - Strict respect for safe area insets on iPhone (Dynamic Island, Home Indicator) and iPad/Mac window borders.
  - Full support for iPadOS Stage Manager and resizable windowing from compact iPhone proportions up to full-screen 32-inch Studio Display canvases on Mac.

### 5.7 Accessibility (a11y)
* **VoiceOver:**
  - All custom controls (Beat Pill, A-B loop handles, Speed Stepper, Star Rating selector) must implement explicit `accessibilityLabel`, `accessibilityValue`, and `accessibilityTraits`.
  - Sliders must support `accessibilityAdjustableAction` for incremental 1% adjustments using swipe up/down.
* **Reduce Motion:**
  - Respect `accessibilityReduceMotion` system preference by disabling pulsating animations on beat indicators and waveform bars, replacing them with simple high-contrast state color transitions.

---

## 6. Proposed Additional Features (Competitive Benchmark & Innovations)

Based on industry benchmarks (*Anytune*, *Tempo SlowMo*, *ShowCueSystems*, and *BallroomDJ*), the following high-value native capabilities are specified:

```mermaid
mindmap
  root((DancePlayer Native))
    A-B Practice Looper
      Variable loop markers
      Speed-up trainer: +2% BPM per loop
      Phrase jump: back 8 beats
    Hardware & Remote Control
      Bluetooth Foot Pedals AirTurn PageFlip
      Apple Watch Companion App
      Lock Screen Live Activities
    Audio Intelligence
      Accelerate vDSP Auto-BPM Detection
      Vocal Suppression / Rhythm Isolator
      AirPlay 2 Multi-room studio sync
    Paso Doble Intelligence
      Automatic 1st 2nd 3rd Highlight cues
      Visual phrase indicator
```

### 6.1 A-B Practice Looper & Speed Escalation Trainer (from *Anytune*)
* Dancers frequently need to drill a difficult 4-bar or 8-bar choreography figure repeatedly.
* **A-B Markers:** Set In (A) and Out (B) points with millisecond scrubbing accuracy.
* **Speed Trainer Mode:** Automatically loop section A-B, starting at a reduced speed (e.g. 70%), increasing playback speed by a user-defined step (e.g. $+2\%$) after each clean repetition until 100% is reached.

### 6.2 Bluetooth Foot-Pedal Support (AirTurn / PageFlip / Generic MIDI)
* Dancers have sweaty hands and cannot walk over to the iPad during partner practice.
* Map standard BLE foot-pedal keys:
  - **Pedal 1 (Left):** Jump back 1 bar / Restart current phrase or loop.
  - **Pedal 2 (Right):** Play / Pause.
  - **Long Press:** Speed adjust $\pm 2\%$.

### 6.3 Paso Doble Highlight / Crash Point Markers
* Paso Doble music (specifically *España Cañí*) has strict dramatic highlights:
  - First Highlight (around 0:42)
  - Second Highlight (around 1:18)
  - Third Highlight (around 1:55)
* DancePlayer will visually flag and display countdown timers to upcoming Paso Doble highlights on the timeline, allowing couples to practice finishing their routines precisely on the crash.

### 6.4 Automatic Real-Time BPM & Downbeat Detection (`Accelerate` / `vDSP`)
* On-device FFT autocorrelation algorithm using Apple's `Accelerate` framework.
* Automatically estimates BPM and detects the first downbeat when importing new songs, reducing the need for manual beat tapping.

### 6.5 Apple Watch Remote Companion App
* Independent watchOS app paired via WatchConnectivity.
* Features: Large Play/Pause button, current dance badge, current tempo stepper, and "Next Dance" trigger. Allows instructors to walk freely around the studio floor while controlling audio.

### 6.6 Vocal Suppression / Rhythm Isolator
* Toggleable mid-side audio processing filter attenuating center-panned vocal frequencies ($300\text{Hz} - 3.5\text{kHz}$).
* Amplifies bass lines and percussion to assist beginners in identifying the rhythmic pulse.

---

## 7. Non-Functional Requirements (NFR)

* **NFR-01 (Audio Latency):** Audio start/pause latency must be $< 15\text{ms}$; metronome/count trigger jitter must be $< 5\text{ms}$.
* **NFR-02 (Offline Autonomy):** 100% of core playback, looping, counting, and finals functions must work without an active internet connection.
* **NFR-03 (Display Visibility & Contrast):** High-Contrast Dancer mode must be readable from a distance of 8 meters under studio lighting conditions with WCAG 2.1 AAA contrast ratios.
* **NFR-04 (Apple HIG Compliance):** Strict adherence to Apple Human Interface Guidelines:
  - Native typography (San Francisco & SF Mono with `.monospacedDigit()`).
  - Standard SF Symbols 5/6 glyphs with hierarchical rendering.
  - Minimum touch targets of $44\text{ pt}$ on iOS/iPadOS and $28\text{ pt}$ on macOS ($64\text{ pt}$ in Stage Mode).
  - Dynamic Type scaling without truncation or clipping.
  - System media integration (`MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`).
* **NFR-05 (Data Integrity & Safety):** Modifying file tags (POPM/BPM) must use safe temporary file writing (`replaceItemAt`) to prevent audio corruption in case of power interruption.
* **NFR-06 (Energy Efficiency):** Audio processing pipeline must maintain background execution efficiency without causing thermal throttling or excessive battery drain during 3-hour dance sessions.

---

## 8. Modular Work Packages for Implementation Agents

To enable parallel or sequential implementation by autonomous coding agents without collisions, the project is structured into **8 decoupled Work Packages (WPs)**:

```mermaid
gantt
    title DancePlayer Implementation Sequence
    dateFormat  X
    axisFormat %s

    section Foundation
    WP-1 Data Models & SwiftData Schema       :active, wp1, 0, 2
    WP-2 Native AVAudioEngine Pipeline         :active, wp2, 0, 3

    section Core Services
    WP-3 iCloud & Sandbox Caching Service     :wp3, after wp1, 3
    WP-4 ID3 Tagging & Metadata Service        :wp4, after wp1, 3

    section Rhythms & Rounds
    WP-5 Rhythmic Counting & Tap Calibration   :wp5, after wp2, 3
    WP-6 Tournament Final & Queue Controller   :wp6, after wp1, 3

    section User Interface - Apple HIG
    WP-7 Multiplatform SwiftUI UI Suite        :wp7, after wp5, 5

    section Advanced Features
    WP-8 Practice Looper, Pedals & Watch App   :wp8, after wp7, 4
```

---

### Work Package WP-1: Core Data Models & SwiftData Schema
* **Agent Responsibility:** Define the complete domain model and persistence architecture.
* **Key Deliverables:**
  1. `DanceType` enum: International Standard, International Latin, Social styles, metadata (tempo ranges, colors, abbreviations, beats per bar).
  2. `Track` model: SwiftData `@Model` with UUID, security-scoped bookmark URL, local cache path, title, artist, BPM, qualityRating (0-5), rhythmRating, cueStartSec, targetPlaytimeSec, beat1OffsetSec, and fileHash.
  3. `Playlist` & `PlaylistEntry` models: Support for mixed tracks and `BreakItem` entries.
  4. `SessionRule` & `PlayerSettings` models: Preserving settings across sessions.
* **Target Files:**
  - `Models/DanceType.swift`
  - `Models/Track.swift`
  - `Models/Playlist.swift`
  - `Models/BreakItem.swift`
  - `Models/PlayerSettings.swift`
* **Verification:** Unit tests confirming schema migration, serialization, and default configuration initialization.

---

### Work Package WP-2: Native Audio Engine & Playback Pipeline
* **Agent Responsibility:** Implement the low-level `AVAudioEngine` pipeline for pitch-preserved time-stretching, cue points, and fade windows.
* **Key Deliverables:**
  1. `AudioEngineService`: Encapsulates `AVAudioEngine`, `AVAudioPlayerNode`, and `AVAudioUnitTimePitch`.
  2. Playback controls: `play()`, `pause()`, `seek(to: TimeInterval)`, `setSpeed(percentage: Double)`.
  3. Automated WDSF Fade-Out: High-precision timer applying exponential volume ramps during the final 5 seconds of the target playtime.
  4. Real-time playback time publisher (`CurrentValueSubject` or `@Observable` properties).
  5. Audio session interruption and route change handling.
* **Target Files:**
  - `Services/AudioEngineService.swift`
  - `Services/AudioEngineProtocols.swift`
* **Verification:** Audio pipeline test playing test audio with seamless $\pm 30\%$ speed variation without audio glitches or pitch drift.

---

### Work Package WP-3: iCloud File System & Local Audio Caching Service
* **Agent Responsibility:** Manage file security, iCloud Drive synchronization, and zero-latency local sandbox disk caching.
* **Key Deliverables:**
  1. `FileAccessService`: Resolves and persists security-scoped bookmark data for directories and files.
  2. `AudioCacheManager`: Transparently manages `Application Support/AudioCache/`, pre-fetching iCloud tracks before playback, verifying file checksums, and handling LRU cleanup.
  3. Batch folder importer: Recursively scans selected iCloud folders for audio files (`.mp3`, `.m4a`, `.wav`, `.aif`, `.flac`).
* **Target Files:**
  - `Services/FileAccessService.swift`
  - `Services/AudioCacheManager.swift`
* **Verification:** Successfully import files from iCloud Drive, confirm they are mirrored to sandbox cache, and play offline with network disabled.

---

### Work Package WP-4: Metadata Extraction, ID3 POPM Tag Editor & MusicBrainz
* **Agent Responsibility:** Handle audio file metadata extraction, in-place tag writing, and classification.
* **Key Deliverables:**
  1. `TagExtractionService`: Reads ID3v2 POPM ratings, ID3 TBPM, and standard metadata using `AVMetadataItem`.
  2. `NativeTagWriter`: Writes updated star ratings (0-5★) directly back to disk file tags safely.
  3. `DanceClassificationService`: Employs folder alias heuristics (`DANCE_FOLDER_ALIASES`) and fuzzy title parsing to determine dance genre.
  4. Optional `MusicBrainzClient`: Asynchronous REST client querying MusicBrainz recording tags.
* **Target Files:**
  - `Services/TagExtractionService.swift`
  - `Services/NativeTagWriter.swift`
  - `Services/DanceClassificationService.swift`
  - `Services/MusicBrainzClient.swift`
* **Verification:** Modify a track's rating in-app, inspect the file externally in Finder or terminal (`id3v2 -l`), and verify tag persistence.

---

### Work Package WP-5: Rhythmic Beat Counting Engine, Transient Snapping & Downbeat Detection
* **Agent Responsibility:** Implement the "Zählweise der Tänzer" dynamic counting engine, transient peak snapping, linear regression bar grid solver, automatic downbeat detector, and CoreHaptics sync.
* **Key Deliverables:**
  1. `RhythmicCountingService`: Synchronizes with `AudioEngineService` timeline to calculate current bar, beat index, and subdivision.
  2. `TransientSnappingEngine`: Uses Apple `Accelerate` (vDSP) to window the audio buffer around user taps and snap Beat 1 to the nearest physical kick/bass transient peak.
  3. `BarGridSolver`: Computes deterministic forward/reverse Beat 1 propagation from BPM or multi-anchor Ordinary Least Squares (OLS) linear regression.
  4. `DownbeatDetectionService`:
     - Native DSP onset analyzer using bandpass filtering and spectral flux phase candidate scoring.
     - Optional CoreML CRNN integration (`BeatNet`) for zero-click downbeat prediction.
     - $\pm 1$ beat quick Phase-Shift nudge.
  5. Audio synthesizer for counting: Metronome click generation, synthesized drum hits, and spoken voice tokens ("1", "2", "3", "4", "&", "a").
  6. `HapticsFeedbackService`: Triggers synced tactile pulses for downbeats and countdown beeps via `CoreHaptics`.
  7. Dynamic pattern formatter: Resolves active dance counting pattern (e.g., Cha Cha `2 3 4 & 1`, Samba `1 a 2`, Waltz `1 2 3`).
  8. `TapLatencyCalibrator`: Generates random beeps, records user tap intervals, and computes mean hardware/human latency in milliseconds.
* **Target Files:**
  - `Services/RhythmicCountingService.swift`
  - `Services/TransientSnappingEngine.swift`
  - `Services/BarGridSolver.swift`
  - `Services/DownbeatDetectionService.swift`
  - `Services/HapticsFeedbackService.swift`
  - `Services/TapLatencyCalibrator.swift`
  - `Views/Components/BeatPillView.swift`
  - `Views/Calibration/TapCalibrationSheet.swift`
* **Verification:** Tapping near a drum hit snaps to the true peak within $\pm 2\text{ms}$; auto-detector correctly identifies downbeats in test tracks; Beat pill highlights visually and haptically in sync with audio clicks.

---

### Work Package WP-6: Tournament Round Generator & Queue Controller
* **Agent Responsibility:** Orchestrate competition finals, heats, inter-dance breaks, spoken announcements, and system Now Playing updates.
* **Key Deliverables:**
  1. `CompetitionFinalsGenerator`: Logic to generate 5-dance Latin/Standard playlists according to WDSF rules with rating constraints.
  2. Multi-Heat Manager: Supports 1 to $N$ heats with "Same song" or "Rotated songs" logic.
  3. `QueueController`: Manages sequential execution of `[Track, BreakItem, Track, BreakItem...]`.
  4. `BreakAudioService`: Plays break countdown beeps, applause audio, or maintains silence.
  5. `AnnouncementService`: Employs `AVSpeechSynthesizer` to vocalize upcoming dances.
  6. `NowPlayingService`: Updates `MPNowPlayingInfoCenter` and handles `MPRemoteCommandCenter` transport controls.
* **Target Files:**
  - `Services/CompetitionFinalsGenerator.swift`
  - `Services/QueueController.swift`
  - `Services/AnnouncementService.swift`
  - `Services/NowPlayingService.swift`
  - `ViewModels/FinalsViewModel.swift`
* **Verification:** Trigger a 5-dance final with 2 heats; verify each dance plays for exactly 90s, fades out over 5s, followed by a 15s break with announcement and countdown, with lock-screen remote control active.

---

### Work Package WP-7: Multiplatform SwiftUI UI Suite (Apple HIG Conforming)
* **Agent Responsibility:** Build the complete native graphical user interface conforming strictly to Apple Human Interface Guidelines.
* **Key Deliverables:**
  1. Main Navigation: Adaptive `NavigationSplitView` accommodating macOS 3-column layout and iOS tab/sheet structure.
  2. Design System Tokens: Typography (SF Pro, SF Mono with `.monospacedDigit()`), semantic dynamic colors, and SF Symbols 5/6.
  3. `PlayerView`: Waveform / scrubber bar, tempo slider with `accessibilityAdjustableAction`, pitch controls, WDSF toggle, and volume mixer.
  4. `LibraryView`: Track list with dance badges, star rating controls, sorting, search, and batch edit toolbar.
  5. `PlaylistsView`: Saved playlists, Finals generator panel, and queue editor.
  6. `DancerStageView`: Giant, high-contrast, studio-stand view ($64\text{ pt}$ touch targets, 10-meter readability).
  7. macOS Menu Bar Extra (`MenuBarExtra`) & native keyboard shortcuts.
* **Target Files:**
  - `Views/Main/ContentView.swift`
  - `Views/Player/PlayerView.swift`
  - `Views/Library/LibraryView.swift`
  - `Views/Playlists/PlaylistsView.swift`
  - `Views/Stage/DancerStageView.swift`
  - `Views/Components/DanceBadgeView.swift`
* **Verification:** Run on macOS, iPad simulator, and iPhone simulator; confirm responsive adaptivity, keyboard shortcuts, Dynamic Type scaling, and theme contrast.

---

### Work Package WP-8: Advanced Practice Tools & Platform Extensions
* **Agent Responsibility:** Implement specialized dancer tools, remote controls, and hardware integration.
* **Key Deliverables:**
  1. `PracticeLooper`: A-B section looping with automated speed escalation trainer ($+2\%$ BPM per iteration).
  2. `PasoDoblePhraseTracker`: Visual highlight timeline and countdowns for Spanish Gypsy Dance highlights.
  3. `BluetoothPedalManager`: Intercepts BLE keyboard/pedal signals (PageFlip, AirTurn) to trigger hands-free play/pause and looping.
  4. `LiveActivityManager`: ActivityKit widget for iOS Dynamic Island and Lock Screen round countdowns.
  5. `WatchRemoteApp`: Lightweight watchOS companion app for wrist-based playback control with Digital Crown tempo scrubbing.
* **Target Files:**
  - `Services/PracticeLooper.swift`
  - `Services/BluetoothPedalManager.swift`
  - `Extensions/LiveActivity/DancePlayerActivity.swift`
  - `DancePlayerWatchApp/`
* **Verification:** Loop a 4-bar section with speed trainer active; verify speed escalates incrementally after each cycle; verify Live Activity countdown on Dynamic Island.

---

## 9. Summary & Next Steps

This enriched User Requirements Specification incorporates the Apple Human Interface Guidelines to guarantee that DancePlayer is not only functionally superior to the original web application, but also an exemplary native citizen of macOS, iOS, iPadOS, and watchOS.

**Strict Constraint Adherence:**
As requested, **no code has been generated or altered**. The specification is complete, authoritative, and ready for execution across Work Packages WP-1 through WP-8.
