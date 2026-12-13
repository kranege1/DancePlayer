//
//  ImportVisualizerView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Live animated visualization showing imported audio files analyzed and routed into WDSF dance buckets.
//

import SwiftUI

public struct DroppedItem: Identifiable, Sendable {
    public let id = UUID()
    public let filename: String
    public let title: String
    public let artist: String
    public let danceType: DanceType
    public let detectedPrefix: String
    public let bpm: Double
    public let qualityRating: Int
    public let isDuplicate: Bool
    public let isBelowMinRating: Bool
    
    public init(
        filename: String,
        title: String,
        artist: String,
        danceType: DanceType,
        detectedPrefix: String,
        bpm: Double,
        qualityRating: Int = 0,
        isDuplicate: Bool = false,
        isBelowMinRating: Bool = false
    ) {
        self.filename = filename
        self.title = title
        self.artist = artist
        self.danceType = danceType
        self.detectedPrefix = detectedPrefix
        self.bpm = bpm
        self.qualityRating = qualityRating
        self.isDuplicate = isDuplicate
        self.isBelowMinRating = isBelowMinRating
    }
}

public struct ImportVisualizerView: View {
    let currentItem: DroppedItem?
    let recentItems: [DroppedItem]
    let bucketCounts: [DanceType: Int]
    let isFinished: Bool
    let totalProcessed: Int
    let totalFiles: Int
    let minRatingFilter: Int
    let onDismiss: () -> Void
    
    @State private var pulseScale: CGFloat = 1.0
    
    public init(
        currentItem: DroppedItem?,
        recentItems: [DroppedItem],
        bucketCounts: [DanceType: Int],
        isFinished: Bool,
        totalProcessed: Int,
        totalFiles: Int,
        minRatingFilter: Int = 0,
        onDismiss: @escaping () -> Void
    ) {
        self.currentItem = currentItem
        self.recentItems = recentItems
        self.bucketCounts = bucketCounts
        self.isFinished = isFinished
        self.totalProcessed = totalProcessed
        self.totalFiles = totalFiles
        self.minRatingFilter = minRatingFilter
        self.onDismiss = onDismiss
    }
    
    private let standardDances: [DanceType] = [.waltz, .tango, .vienneseWaltz, .foxtrot, .quickstep]
    private let latinDances: [DanceType] = [.samba, .chacha, .rumba, .pasoDoble, .jive]
    private let socialDances: [DanceType] = [.discofox, .salsa, .bachata, .westCoastSwing, .other]
    
    public var body: some View {
        GeometryReader { proxy in
            let cardWidth = min(max(proxy.size.width - 48, 280), 620)
            
            ZStack {
                Color.black.opacity(0.85).ignoresSafeArea()
                
                VStack(spacing: 20) {
                // Header
                headerView
                
                // Active Analyzer Card
                activeInspectionCard
                    .frame(height: 130)
                
                // Dance Buckets Grid
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        bucketSection(title: "WDSF Standard", dances: standardDances)
                        bucketSection(title: "WDSF Latin", dances: latinDances)
                        bucketSection(title: "Social & Other", dances: socialDances)
                    }
                    .padding(.horizontal, 4)
                }
                
                // Bottom Button when finished
                if isFinished {
                    Button(action: onDismiss) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Done - View Music Library")
                        }
                        .font(.headline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(Color(white: 0.12))
                    .shadow(color: .black.opacity(0.6), radius: 30, x: 0, y: 15)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
            .frame(width: cardWidth)
            .padding(.vertical, 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: isFinished ? "checkmark.seal.fill" : "wand.and.stars")
                        .foregroundColor(isFinished ? .green : .yellow)
                        .font(.title2)
                    
                    Text(isFinished ? "Import Complete" : "Sorting Music into Dance Buckets")
                        .font(.headline.bold())
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                
                HStack(spacing: 6) {
                    Text(isFinished ? "All \(totalProcessed) tracks classified" : "Processing file \(totalProcessed) of \(totalFiles)...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    
                    if minRatingFilter > 0 {
                        Text("Min \(minRatingFilter)★+")
                            .font(.caption2.bold())
                            .foregroundColor(.yellow)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.18))
                            .cornerRadius(4)
                            .fixedSize()
                    }
                }
            }
            
            Spacer()
            
            if isFinished {
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            } else {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 24, height: 24)
                    .rotationEffect(.degrees(isFinished ? 0 : 360))
                    .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: isFinished)
            }
        }
    }
    
    // MARK: - Active Analyzer Card
    
    private var activeInspectionCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(white: 0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(currentItem?.danceType.accentColor ?? Color.yellow.opacity(0.3), lineWidth: 2)
                        .animation(.easeInOut(duration: 0.25), value: currentItem?.danceType)
                )
            
            if let item = currentItem {
                let mpm = Int(round(item.bpm / Double(max(1, item.danceType.beatsPerBar))))
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "waveform")
                            .font(.title3)
                            .foregroundColor(item.danceType.accentColor)
                            .symbolEffect(.variableColor.iterative.reversing, isActive: !isFinished)
                        
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.filename)
                                .font(.subheadline.bold().monospaced())
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            
                            Text(item.title)
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.82))
                                .lineLimit(1)
                        }
                        
                        Spacer(minLength: 4)
                        
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { star in
                                Image(systemName: star <= item.qualityRating ? "star.fill" : "star")
                                    .font(.system(size: 10))
                                    .foregroundColor(star <= item.qualityRating ? .yellow : .gray.opacity(0.35))
                            }
                        }
                        .fixedSize()
                    }
                    
                    Divider().background(Color.white.opacity(0.10))
                    
                    HStack(spacing: 6) {
                        if item.isBelowMinRating {
                            Image(systemName: "star.slash.fill")
                                .foregroundColor(.orange)
                                .font(.caption)
                            Text("Skipped — below \(minRatingFilter)★ filter")
                                .font(.caption.bold())
                                .foregroundColor(.orange)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        } else if item.isDuplicate {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .font(.caption)
                            Text("Duplicate — already registered")
                                .font(.caption.bold())
                                .foregroundColor(.orange)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        } else {
                            Text(item.detectedPrefix)
                                .font(.caption2.bold())
                                .foregroundColor(.yellow)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.yellow.opacity(0.16))
                                .cornerRadius(4)
                            
                            Image(systemName: "arrow.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            
                            Text(item.danceType.rawValue)
                                .font(.caption.bold())
                                .foregroundColor(item.danceType.accentColor)
                                .lineLimit(1)
                            
                            DanceBadgeView(danceType: item.danceType, isCompact: true)
                            
                            Spacer(minLength: 4)
                            
                            Text("\(mpm) MPM")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                                .fixedSize()
                        }
                        
                        Spacer(minLength: 0)
                    }
                }
                .padding(12)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.96).combined(with: .opacity),
                    removal: .opacity
                ))
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle")
                        .font(.title2)
                        .foregroundColor(.secondary)
                    Text(isFinished ? "Sorting complete" : "Reading next audio file...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    // MARK: - Bucket Sections
    
    private func bucketSection(title: String, dances: [DanceType]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundColor(.secondary)
            
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                ForEach(dances) { dance in
                    bucketCell(for: dance)
                }
            }
        }
    }
    
    private func bucketCell(for dance: DanceType) -> some View {
        let isReceiving = currentItem?.danceType == dance
        let count = bucketCounts[dance] ?? 0
        
        return HStack(spacing: 8) {
            // Dance Abbrev Tag
            Text(dance.abbreviation)
                .font(.caption2.bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(dance.accentColor)
                .foregroundColor(.white)
                .cornerRadius(6)
            
            VStack(alignment: .leading, spacing: 1) {
                Text(dance.rawValue)
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text("\(count) song\(count == 1 ? "" : "s")")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(isReceiving ? .yellow : .secondary)
            }
            
            Spacer()
            
            if isReceiving {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(dance.accentColor)
                    .font(.subheadline)
                    .scaleEffect(1.2)
                    .transition(.scale)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isReceiving ? dance.accentColor.opacity(0.3) : Color(white: 0.16))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isReceiving ? dance.accentColor : Color.white.opacity(0.06), lineWidth: isReceiving ? 2 : 1)
        )
        .scaleEffect(isReceiving ? 1.05 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isReceiving)
    }
}

#if DEBUG
#Preview("Import — iPhone") {
    ImportVisualizerView(
        currentItem: DroppedItem(
            filename: "Serenata.mp3",
            title: "Serenata",
            artist: "Ballroom Orchestra",
            danceType: .tango,
            detectedPrefix: "TO",
            bpm: 128,
            qualityRating: 5
        ),
        recentItems: [],
        bucketCounts: [.tango: 32, .vienneseWaltz: 0, .samba: 0, .chacha: 0, .rumba: 0],
        isFinished: false,
        totalProcessed: 32,
        totalFiles: 407,
        minRatingFilter: 5,
        onDismiss: {}
    )
    .preferredColorScheme(.dark)
}
#endif
