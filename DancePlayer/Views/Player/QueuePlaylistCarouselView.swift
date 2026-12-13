//
//  QueuePlaylistCarouselView.swift
//  DancePlayer
//
//  Bottom queue carousel showing playlist tracks with centered active song,
//  abbreviated dance types (e.g. "RB" for Rumba), dance-colored song names,
//  and smooth transition animation.
//

import SwiftUI

public struct QueuePlaylistCarouselView: View {
    public let playlist: Playlist?
    public let entries: [PlaylistEntry]
    public let currentIndex: Int
    public let onSelectEntry: (Int) -> Void
    
    public init(
        playlist: Playlist?,
        entries: [PlaylistEntry],
        currentIndex: Int,
        onSelectEntry: @escaping (Int) -> Void
    ) {
        self.playlist = playlist
        self.entries = entries
        self.currentIndex = currentIndex
        self.onSelectEntry = onSelectEntry
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header: Playlist Name & Count
            HStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .foregroundColor(.yellow)
                    .font(.caption.bold())
                
                Text(playlist?.name ?? "Current Queue")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Spacer()
                
                if !entries.isEmpty {
                    Text("\(currentIndex + 1) of \(entries.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(4)
                }
            }
            .padding(.horizontal, 4)
            
            // Carousel Scroll
            GeometryReader { geo in
                let halfWidth = geo.size.width / 2.0
                
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(0..<entries.count, id: \.self) { index in
                                let entry = entries[index]
                                let isCurrent = (index == currentIndex)
                                
                                queueItemView(entry: entry, index: index, isCurrent: isCurrent)
                                    .id(index)
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                            onSelectEntry(index)
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, max(20, halfWidth - 100))
                        .padding(.vertical, 8)
                    }
                    .onChange(of: currentIndex) { _, newIndex in
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                    .onAppear {
                        proxy.scrollTo(currentIndex, anchor: .center)
                    }
                }
            }
            .frame(height: 58)
        }
        .padding(12)
        .background(Color(white: 0.10))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
        )
    }
    
    @ViewBuilder
    private func queueItemView(entry: PlaylistEntry, index: Int, isCurrent: Bool) -> some View {
        if entry.entryType == .track, let track = entry.track {
            let danceType = track.danceType
            let color = danceType.accentColor
            
            HStack(spacing: 8) {
                // Colored dance abbreviation pill (e.g., "RB" for Rumba)
                Text(danceType.abbreviation)
                    .font(.system(size: isCurrent ? 13 : 11, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, isCurrent ? 8 : 6)
                    .padding(.vertical, isCurrent ? 5 : 3)
                    .background(color)
                    .cornerRadius(6)
                    .shadow(color: isCurrent ? color.opacity(0.6) : .clear, radius: 4)
                
                // Heat badge if present (e.g., "H1", "H2")
                if let announcement = entry.announcementText, announcement.localizedCaseInsensitiveContains("heat") {
                    Text(announcement)
                        .font(.system(size: isCurrent ? 11 : 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.yellow)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.yellow.opacity(0.18))
                        .cornerRadius(4)
                }
                
                // Song Title in Dance Accent Color
                Text(track.title)
                    .font(.system(size: isCurrent ? 15 : 13, weight: isCurrent ? .bold : .medium))
                    .foregroundColor(color)
                    .lineLimit(1)
            }
            .padding(.horizontal, isCurrent ? 14 : 10)
            .padding(.vertical, isCurrent ? 10 : 7)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isCurrent ? color.opacity(0.18) : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isCurrent ? color : Color.white.opacity(0.08), lineWidth: isCurrent ? 1.5 : 1)
            )
            .scaleEffect(isCurrent ? 1.08 : 0.95)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: isCurrent)
        } else {
            // Break item
            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.caption)
                    .foregroundColor(.yellow)
                Text("Break (\(Int(entry.breakDurationSec))s)")
                    .font(.caption.bold())
                    .foregroundColor(.yellow)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.yellow.opacity(0.12))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isCurrent ? Color.yellow : Color.clear, lineWidth: 1.5)
            )
            .scaleEffect(isCurrent ? 1.05 : 0.95)
        }
    }
}
