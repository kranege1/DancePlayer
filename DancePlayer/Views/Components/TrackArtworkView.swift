//
//  TrackArtworkView.swift
//  DancePlayer
//
//  Rounded cover art for a track, with a neutral placeholder when no artwork
//  has been recognised yet.
//

import SwiftUI

public struct TrackArtworkView: View {
    public let data: Data?
    public let danceType: DanceType?
    public let size: CGFloat
    /// Marks covers whose artist/title came from a title lookup rather than an
    /// audio match.
    public let isHeuristic: Bool
    
    public init(data: Data?, danceType: DanceType? = nil, size: CGFloat = 36, isHeuristic: Bool = false) {
        self.data = data
        self.danceType = danceType
        self.size = size
        self.isHeuristic = isHeuristic
    }
    
    public var body: some View {
        Group {
            if let data, let image = Self.loadImage(from: data) {
                imageView(image)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .overlay(alignment: .bottomTrailing) {
            if isHeuristic {
                Text("?")
                    .font(.system(size: max(8, size * 0.24), weight: .heavy, design: .rounded))
                    .foregroundColor(.black)
                    .frame(width: max(12, size * 0.34), height: max(12, size * 0.34))
                    .background(Circle().fill(Color.yellow))
                    .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1))
                    .offset(x: -size * 0.04, y: -size * 0.04)
            }
        }
        .accessibilityHidden(true)
    }
    
    /// Same size and rounded format as real artwork. Unidentified songs use
    /// their dance colour and short name (e.g. "SA" for Samba).
    private var placeholder: some View {
        ZStack {
            if let danceType {
                LinearGradient(
                    colors: [
                        danceType.accentColor.opacity(0.95),
                        danceType.accentColor.opacity(0.55)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                
                Text(danceType.abbreviation)
                    .font(.system(size: size * 0.32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .padding(.horizontal, 2)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            } else {
                LinearGradient(
                    colors: [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundColor(.white.opacity(0.35))
            }
        }
    }
    
    #if os(macOS)
    private func imageView(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .scaledToFill()
    }
    
    private static func loadImage(from data: Data) -> NSImage? {
        NSImage(data: data)
    }
    #else
    private func imageView(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
    }
    
    private static func loadImage(from data: Data) -> UIImage? {
        UIImage(data: data)
    }
    #endif
}

#Preview("Dance Placeholders") {
    HStack(spacing: 12) {
        ForEach([DanceType.samba, .vienneseWaltz, .westCoastSwing, .other]) { dance in
            VStack(spacing: 6) {
                TrackArtworkView(data: nil, danceType: dance, size: 64)
                Text(dance.abbreviation)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        
        VStack(spacing: 6) {
            TrackArtworkView(data: nil, danceType: .chacha, size: 64, isHeuristic: true)
            Text("metadata ?")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
    .padding(20)
    .background(Color(white: 0.08))
}
