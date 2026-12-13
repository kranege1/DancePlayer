# App Review reply — Guideline 2.1 (iOS 1.0)

Paste this into the **Resolution Center** reply and attach the screen recording.

---

Hello App Review Team,

Thank you for the clarification. Please find the requested information below. A screen recording captured on a physical iPhone running the latest iOS is attached.

**1. App purpose and target audience**
DancePlayer Studio is a music player for ballroom, Latin and social dancers, dance teachers and competition coaches. It solves a specific training problem: ordinary players cannot run WDSF-style timed rounds, count beats in the dancer's language, or change tempo without changing pitch. The app provides pitch-preserving tempo control, beat-accurate voice/beep counting, WDSF target playtime with fade-out, dance buckets, cue points, and 5-dance finals with multi-heat playlists.

**2. Setup and main features (no login required)**
- Launch the app; the Player screen is the home screen.
- Open **Dance Buckets** and tap **Import**, or use **Setup > Import Files / iCloud**.
- Select any MP3, M4A, WAV or AIFF file from Files/iCloud Drive. No sample file is required; a Voice Memo exported to Files also works.
- Tap the imported song to play. Progress, Speed, Dancer Count, Playlist and Queue are the main modules and can be toggled at the bottom.
- Use **Speed** for pitch-preserving tempo, **Tap Beat 1** to align the count, and **Break** for the pause between tracks.
- **Playlists** can generate a WDSF 5-dance final. **Setup** contains counting, fade and library settings.
- No account, demo credentials, subscription or in-app purchase is required.

**3. External services**
- **Apple ShazamKit** — identifies a short signature from an imported audio file (never the microphone). Optional batch recognition is in Setup.
- **Deezer public search API** — only when ShazamKit finds no match, to look up missing title/artist/artwork.
- **Apple system services** — App Store distribution, Files/iCloud access, speech synthesis for announcements.
No authentication provider, payment processor, advertising, analytics or AI service is used. There are no third-party SDKs.

**4. Regional differences**
Core functionality is identical in all regions: importing, playback, counting, tempo, breaks and finals work fully offline. Only optional metadata/artwork lookups depend on ShazamKit/Deezer availability; if unavailable, imported songs still play normally. There are no region-specific features or content.

**5. Regulated industry / protected material**
The app is not in a regulated industry. It ships no third-party music catalog and no protected third-party content. Users import audio files they already own or have rights to; files stay on the device. The bundled count, metronome and applause sounds are original assets created for this app.

**6. Accounts / user-generated content**
There are no accounts, no user profiles, no uploads to our servers and no social sharing. The music library is local to the device. Account deletion and content-reporting/blocking flows therefore do not apply.

**Additional notes**
The app is a native SwiftUI app for iPhone, iPad and Mac. Background audio is intentional because it is a music player. The recording shows launch, import, playback, count, tempo, break, playlist/final and background playback.

Kind regards,
Gerald Kranewitter

---

## Recording script (physical iPhone, latest iOS)

Use the app build 1.0 (1) and the demo track `DancePlayer-Demo.m4a` (or any Voice Memo).

1. Start with the Home Screen, then launch **DancePlayer**.
2. Open **Dance Buckets** → **Import** → choose `DancePlayer-Demo.m4a`.
3. Show the imported song in the bucket, then tap it to play.
4. Let the progress bar and Dancer Count update; open **Speed** and change tempo.
5. Tap **Tap Beat 1** once so the count aligns.
6. Enable **Break** and show the break options.
7. Open **Playlists** and show the **Final** generator briefly.
8. Return to Player, start playback, lock the iPhone, and show the Lock Screen controls.
9. Stop the recording.

Keep the video under 3 minutes, show no personal files or notifications, and attach it to the Resolution Center reply.
