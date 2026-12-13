//
//  MiniPlayerBar.swift
//  DancePlayer
//
//  Compact now-playing bar used inside the Library sheet. Full sections use the
//  richer `PlayerBannerBar` mounted by ContentView / PlayerView.
//

import SwiftUI

struct MiniPlayerBar: View {
    let danceType: DanceType
    let title: String
    let artist: String
    let currentTime: TimeInterval
    let duration: TimeInterval
    let isPlaying: Bool
    let onPlayPause: () -> Void
    let onStop: () -> Void
    
    var body: some View {
        HStack(spacing: 14) {
            Text(danceType.abbreviation)
                .font(.caption2.bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(danceType.accentColor)
                .foregroundColor(.white)
                .cornerRadius(4)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                if !artist.isEmpty {
                    Text(artist)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            Text("\(formatPlaybackTime(currentTime)) / \(formatPlaybackTime(duration))")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
            
            Button(action: onPlayPause) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.2))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? "Pause" : "Play")
            
            Button(action: onStop) {
                Image(systemName: "stop.fill")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(white: 0.15))
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color.white.opacity(0.12)),
            alignment: .top
        )
    }
}
