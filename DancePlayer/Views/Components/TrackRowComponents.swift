//
//  TrackRowComponents.swift
//  DancePlayer
//
//  The parts of a track row that the bucket browser and the library must show
//  identically. Each screen still composes its own leading control (selection
//  toggle, preview button) and trailing accessory (delete button, duration).
//

import SwiftUI

/// Title with an optional "now playing" waveform, plus artist and MPM.
struct TrackTitleCell: View {
    let track: Track
    let isCurrentTrack: Bool
    let isPlaying: Bool
    /// Buckets show the tournament target playtime; the library shows duration instead.
    var showsTargetPlaytime: Bool = false
    /// Search results are not grouped by bucket, so they spell out the dance.
    var showsDanceType: Bool = false
    /// Search rows keep only song + dance + artist; MPM is left to the bucket view.
    var showsMPM: Bool = true
    
    private var roundedMPM: Int {
        Int(round(track.mpm))
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(track.title)
                    .font(.body.bold())
                    .foregroundColor(isCurrentTrack ? .yellow : .white)
                    .lineLimit(1)
                
                if isPlaying {
                    Image(systemName: "waveform")
                        .foregroundColor(.yellow)
                        .font(.caption2)
                }
            }
            
            HStack(spacing: 8) {
                if showsDanceType {
                    Text(track.danceType.rawValue)
                        .font(.caption.bold())
                        .foregroundColor(track.danceType.accentColor)
                        .lineLimit(1)
                    
                    if !track.artist.isEmpty || showsMPM || (showsTargetPlaytime && track.targetPlaytimeSec > 0) {
                        Text("•")
                            .foregroundColor(.secondary)
                    }
                }
                
                if !track.artist.isEmpty {
                    Text(track.artist)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    if showsMPM || (showsTargetPlaytime && track.targetPlaytimeSec > 0) {
                        Text("•")
                            .foregroundColor(.secondary)
                    }
                }
                
                if showsMPM {
                    Text("\(roundedMPM) MPM")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(track.danceType.regulationMPMRange.contains(roundedMPM) ? .green : .orange)
                        .lineLimit(1)
                }
                
                if showsTargetPlaytime && track.targetPlaytimeSec > 0 {
                    if showsMPM {
                        Text("•")
                            .foregroundColor(.secondary)
                    }
                    
                    Text(formatPlaybackTime(track.targetPlaytimeSec))
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Five interactive stars that write the rating back to the audio file tag.
/// Pass `lock` to show the padlock toggle in front of the stars; while locked a tap
/// only pulses the padlock instead of changing the rating.
struct StarRatingView: View {
    let track: Track
    var font: Font = .caption
    var lock: Binding<Bool>?
    
    @State private var isPulsing = false
    
    init(track: Track, font: Font = .caption, lock: Binding<Bool>? = nil) {
        self.track = track
        self.font = font
        self.lock = lock
    }
    
    var body: some View {
        HStack(spacing: 3) {
            if let lock {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        lock.wrappedValue.toggle()
                    }
                } label: {
                    Image(systemName: lock.wrappedValue ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(isPulsing ? .red : (lock.wrappedValue ? .secondary : .yellow))
                        .scaleEffect(isPulsing ? 1.4 : 1.0)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(lock.wrappedValue ? "Click to unlock rating" : "Click to lock rating")
                .accessibilityLabel(lock.wrappedValue ? "Unlock rating" : "Lock rating")
            }
            
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { star in
                    Image(systemName: star <= track.qualityRating ? "star.fill" : "star")
                        .font(font)
                        .foregroundColor(star <= track.qualityRating ? .yellow : .white.opacity(0.25))
                        .onTapGesture {
                            if lock?.wrappedValue == true {
                                triggerLockWarning()
                            } else {
                                track.updateRating(track.qualityRating == star ? 0 : star)
                            }
                        }
                }
            }
        }
    }
    
    private func triggerLockWarning() {
        withAnimation(.easeInOut(duration: 0.15)) {
            isPulsing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            withAnimation(.easeOut(duration: 0.2)) {
                isPulsing = false
            }
        }
    }
}
