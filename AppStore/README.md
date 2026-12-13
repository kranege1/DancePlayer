# DancePlayer — App Store release 1.0 (1)

## Build artifacts

| Artifact | Purpose |
|---|---|
| `DancePlayer-1.0-1-ios.ipa` | App Store build for iPhone / iPad (`com.gerald.DancePlayer`, 1.0 build 1) |
| `DancePlayer-1.0-1-macos.pkg` | Mac App Store installer package, sandboxed and hardened |
| `ExportOptions.plist` | App Store Connect export settings used for both packages |
| `DistributionSummary-*.plist` | Signing profile / certificate details |

Both packages are signed with the team’s cloud-managed **Apple Distribution** certificate and App Store provisioning profiles (expire 2027-10-28).

Submitted for App Review on 28 Oct 2026. iOS received a Guideline 2.1 information request on 29 Oct; review notes now contain the full response. macOS remains in review. Uploaded and attached to version 1.0:
- iOS build 1 — delivery UUID `d56aafcd-4997-429b-982c-65c497a1ffd4`, processing state VALID
- macOS build 1 — delivery UUID `d5a64100-83ec-4ec0-9f19-9d05cdc8605d`, processing state VALID

## Upload

Use Xcode Organizer (Window → Organizer → Archives), Transporter, or:

```bash
xcrun altool --upload-app \
  --type ios \
  --file "AppStore/DancePlayer-1.0-1-ios.ipa" \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"

xcrun altool --upload-app \
  --type macos \
  --file "AppStore/DancePlayer-1.0-1-macos.pkg" \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
```

An App Store Connect app record for `com.gerald.DancePlayer` must exist before upload.

## Build configuration

- Version **1.0**, build **1**. Increment `CURRENT_PROJECT_VERSION` for every upload.
- Deployment target: iOS/iPadOS 27.0, macOS 27.0.
- iPhone, iPad and Mac only (visionOS removed).
- App Sandbox + Hardened Runtime on macOS.
- Entitlements: app sandbox, user-selected read/write, app-scoped bookmarks, outgoing network client. The unused Music-library entitlement was removed.
- `UIBackgroundModes = audio` for lock-screen/background playback.
- `ITSAppUsesNonExemptEncryption = false` (HTTPS only).
- Category: Music. Display name: DancePlayer.
- Privacy manifest: `DancePlayer/PrivacyInfo.xcprivacy` (UserDefaults CA92.1, file timestamp C617.1; no tracking, no collected data).
- Release builds contain no `print` logging; `debugLog` is compiled out.
- App icon set is complete with no unassigned children.

## App Store Connect checklist

1. Create the app record and reserve `com.gerald.DancePlayer`.
2. Add description, keywords, support URL and a public privacy-policy URL.
3. Upload screenshots: iPhone 6.9", iPad 13", and Mac (at least one size per platform).
4. Category: Music. Age rating: complete questionnaire (likely 4+).
5. App Privacy: no analytics, accounts or tracking. Review whether ShazamKit audio matching and Deezer title lookups need to be disclosed in the privacy questionnaire before answering “Data Not Collected”.
6. Confirm the App ID has **ShazamKit** enabled (catalog access previously verified for this bundle ID).
7. Background audio is intentional: the app is a dance-music player with lock-screen controls.
8. Test on a physical iPhone/iPad and Mac: import files, iCloud bookmark restore, playback, background audio, finals generation, Shazam identification, and privacy-policy links.
9. Upload the IPA/PKG, wait for processing, add them to version 1.0, then submit for review.


App price: **Free** (set in App Store Connect on 28 Oct 2026).


Latest iOS build: **1.0 (4)**, delivery UUID `88305b4e-c342-41be-8438-946119ce8d03`, attached and VALID. Includes the import-overlay width fix and the clear-all crash fix.
