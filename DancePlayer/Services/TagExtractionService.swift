//
//  TagExtractionService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Native audio metadata extraction, ID3 POPM rating parsing, and dance type inference.
//

import Foundation
import AVFoundation

public struct ExtractedMetadata: Sendable {
    public let title: String
    public let artist: String
    public let danceType: DanceType
    public let bpm: Double
    public let qualityRating: Int // 0 to 5
    public let durationSec: Double
    public let beat1Timestamps: [Double]
}

public final class TagExtractionService: Sendable {
    public static let shared = TagExtractionService()
    
    public init() {}
    
    /// Extracts metadata, POPM star rating, and dance classification from a local audio file
    public func extractMetadata(from fileURL: URL, fallbackURL: URL? = nil) async -> ExtractedMetadata {
        let asset = AVURLAsset(url: fileURL)
        
        let sourceURL = fallbackURL ?? fileURL
        var title = sourceURL.deletingPathExtension().lastPathComponent
        var artist = "Unknown Artist"
        var bpm: Double = 0.0
        var rating: Int = 0
        var durationSec: Double = 0.0
        
        // Extract duration
        if let duration = try? await asset.load(.duration) {
            durationSec = CMTimeGetSeconds(duration)
        }
        
        var genre = ""
        var comment = ""
        var beat1Timestamps: [Double] = []
        
        // Load common and native metadata
        if let metadata = try? await asset.load(.metadata) {
            for item in metadata {
                guard let key = item.commonKey?.rawValue ?? item.keyString else { continue }
                
                if key == AVMetadataKey.commonKeyTitle.rawValue, let str = try? await item.load(.stringValue), !str.trimmingCharacters(in: .whitespaces).isEmpty {
                    title = str
                } else if key == AVMetadataKey.commonKeyArtist.rawValue, let str = try? await item.load(.stringValue), !str.trimmingCharacters(in: .whitespaces).isEmpty {
                    artist = str
                } else if key.lowercased().contains("genre") {
                    if let str = try? await item.load(.stringValue) {
                        genre = str
                    }
                } else if key.lowercased().contains("comment") {
                    if let str = try? await item.load(.stringValue) {
                        comment = str
                    }
                } else if key.lowercased().contains("beat1") {
                    if let str = try? await item.load(.stringValue) {
                        let parts = str.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                        if !parts.isEmpty {
                            beat1Timestamps = parts.sorted()
                        }
                    }
                } else if key.lowercased().contains("bpm") || key.lowercased().contains("tbpm") {
                    if let str = try? await item.load(.stringValue), let val = Double(str) {
                        bpm = val
                    } else if let num = try? await item.load(.numberValue) {
                        bpm = num.doubleValue
                    }
                } else if key.lowercased().contains("mpm") || key.lowercased().contains("tempo") {
                    if let str = try? await item.load(.stringValue), let val = Double(str) {
                        if val > 15 && val < 90 {
                            // Tagged explicitly as MPM
                            bpm = val // will be normalized with danceType beatsPerBar below
                        }
                    } else if let num = try? await item.load(.numberValue) {
                        let val = num.doubleValue
                        if val > 15 && val < 90 {
                            bpm = val
                        }
                    }
                } else if key.lowercased() == "popm" || key.lowercased().contains("rating") || key.lowercased().contains("bewertung") {
                    // 1. POPM binary data format: [email\0][rating byte 0-255][counter bytes]
                    if let data = try? await item.load(.dataValue) {
                        if let r = Self.parsePOPMRating(from: data) {
                            rating = r
                        }
                    } else if let num = try? await item.load(.numberValue) {
                        let raw = num.intValue
                        rating = Self.mapPOPMByteToStars(UInt8(max(0, min(255, raw))))
                    } else if let str = try? await item.load(.stringValue) {
                        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let intVal = Int(trimmed) {
                            if intVal <= 5 {
                                rating = max(0, intVal)
                            } else {
                                rating = Self.mapPOPMByteToStars(UInt8(max(0, min(255, intVal))))
                            }
                        }
                    }
                }
            }
        }
        
        // ID3 binary read for POPM rating directly from the file
        if rating == 0 && fileURL.pathExtension.lowercased() == "mp3" {
            rating = Self.readID3RatingDirectly(from: fileURL)
        }
        if rating == 0, let fallback = fallbackURL, fallback != fileURL, fallback.pathExtension.lowercased() == "mp3" {
            rating = Self.readID3RatingDirectly(from: fallback)
        }
        
        // Clean title
        let cleanTitle = cleanDisplayTitle(title)
        
        // Priority 1: Filename beginning from original file URL (e.g. "Tango - A Media Luz.mp3")
        let originalFilename = sourceURL.deletingPathExtension().lastPathComponent
        
        let inferredDance: DanceType = DanceType.match(from: originalFilename)
            ?? DanceType.match(from: sourceURL.path)
            ?? DanceType.match(from: fileURL.path)
            ?? DanceType.match(from: artist)
            ?? DanceType.match(from: genre)
            ?? DanceType.match(from: comment)
            ?? DanceType.match(from: cleanTitle)
            ?? .other
        
        // If BPM was tagged in MPM (e.g. 28-32 for Slow Waltz where BPM is 84-96),
        // normalize to full BPM (BPM = MPM * beatsPerBar)
        if bpm > 15.0 && inferredDance != .other {
            let beats = inferredDance.beatsPerBar
            // If the value matches the MPM range (or is around half/third of BPM range)
            let mpmRange = inferredDance.regulationMPMRange
            let bpmRange = inferredDance.regulationBPMRange
            if (bpm >= Double(mpmRange.lowerBound - 5) && bpm <= Double(mpmRange.upperBound + 5)) &&
               (bpm < Double(bpmRange.lowerBound - 10)) {
                bpm = bpm * Double(beats)
            }
        }
        
        // If BPM was not tagged at all, provide standard regulation midpoint
        if bpm == 0.0 && inferredDance != .other {
            let range = inferredDance.regulationBPMRange
            bpm = Double(range.lowerBound + range.upperBound) / 2.0
        }
        
        // If multiple beat 1 points were extracted from tags, calculate exact tempo!
        if beat1Timestamps.count >= 2 {
            let sorted = beat1Timestamps.sorted()
            let intervals = zip(sorted, sorted.dropFirst()).map { $1 - $0 }
            let positiveIntervals = intervals.filter { $0 > 0.4 && $0 < 10.0 }
            if !positiveIntervals.isEmpty {
                let medianBarInterval = positiveIntervals.sorted()[positiveIntervals.count / 2]
                let calculatedMPM = 60.0 / medianBarInterval
                let beats = Double(max(1, inferredDance.beatsPerBar))
                bpm = calculatedMPM * beats
            }
        }
        
        return ExtractedMetadata(
            title: cleanTitle,
            artist: artist,
            danceType: inferredDance,
            bpm: bpm,
            qualityRating: rating,
            durationSec: durationSec,
            beat1Timestamps: beat1Timestamps
        )
    }
    
    /// Strips leading track numbers and trailing BPM tags
    public func cleanDisplayTitle(_ raw: String) -> String {
        var str = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Remove leading track numbers: e.g. "01 - ", "Track 02 - "
        if let regex = try? NSRegularExpression(pattern: #"^(\d{1,3}\.?\s*[-\u2013]?\s+|Track\s+\d+\s*[-\u2013]?\s*)"#, options: .caseInsensitive) {
            str = regex.stringByReplacingMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), withTemplate: "")
        }
        
        // Remove trailing BPM markers: e.g. " - 128 BPM", " (32 MPM)"
        if let regex = try? NSRegularExpression(pattern: #"[\s-\u2013]+[([]?(\d+\s*BPM|\d+\s*MPM)[)\]]?"#, options: .caseInsensitive) {
            str = regex.stringByReplacingMatches(in: str, options: [], range: NSRange(location: 0, length: str.utf16.count), withTemplate: "")
        }
        
        return str.trimmingCharacters(in: .whitespaces)
    }
    
    // MARK: - ID3 POPM Rating Helpers
    
    /// Parses an ID3 POPM frame data payload: [null-terminated email][1 byte rating][optional 4 byte counter]
    public static func parsePOPMRating(from data: Data) -> Int? {
        guard let nullIdx = data.firstIndex(of: 0) else { return nil }
        let ratingIdx = data.index(after: nullIdx)
        guard ratingIdx < data.endIndex else { return nil }
        let rawByte = data[ratingIdx]
        return mapPOPMByteToStars(rawByte)
    }
    
    /// Maps standard ID3 POPM / Windows Media Player rating byte to 0...5 stars:
    /// 0 -> 0★
    /// 1...31 -> 1★
    /// 32...95 -> 2★ (standard 64 / 0x40)
    /// 96...159 -> 3★ (standard 128 / 0x80)
    /// 160...223 -> 4★ (standard 196 / 0xC4)
    /// 224...255 -> 5★ (standard 255 / 0xFF)
    public static func mapPOPMByteToStars(_ rawByte: UInt8) -> Int {
        switch rawByte {
        case 0: return 0
        case 1...31: return 1
        case 32...95: return 2
        case 96...159: return 3
        case 160...223: return 4
        case 224...255: return 5
        default: return 0
        }
    }
    
    /// Direct binary parser for ID3 POPM frame to guarantee immediate and 100% reliable rating extraction
    public static func readID3RatingDirectly(from fileURL: URL) -> Int {
        let didAccess = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }
        
        // Read file bytes safely using standard Foundation Data
        guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe), data.count >= 10 else {
            return 0
        }
        
        guard data[0] == 0x49, data[1] == 0x44, data[2] == 0x33 else {
            return 0
        }
        
        // Synchsafe integer calculation for ID3 tag size
        let tagSize = (
            ((Int(data[6]) & 0x7F) << 21) |
            ((Int(data[7]) & 0x7F) << 14) |
            ((Int(data[8]) & 0x7F) << 7) |
            (Int(data[9]) & 0x7F)
        )
        
        // Scan tag data (up to 2MB to support embedded artwork)
        let readCount = max(1024, min(tagSize, min(2 * 1024 * 1024, data.count - 10)))
        guard readCount > 0, data.count >= 10 + readCount else { return 0 }
        
        let tagData = data.subdata(in: 10..<(10 + readCount))
        return parseID3RatingFromBuffer(tagData)
    }
    
    /// Parses rating from a raw tag data buffer by searching for the "POPM" frame
    public static func parseID3RatingFromBuffer(_ tagData: Data) -> Int {
        guard let popmPattern = "POPM".data(using: .ascii) else { return 0 }
        
        var searchStart = tagData.startIndex
        while searchStart < tagData.endIndex,
              let popmRange = tagData.range(of: popmPattern, in: searchStart..<tagData.endIndex) {
            
            let popmIdx = popmRange.lowerBound
            if popmIdx + 10 < tagData.endIndex {
                let frameHeader = tagData.subdata(in: popmIdx..<popmIdx + 10)
                let frameSize = (Int(frameHeader[4]) << 24) | (Int(frameHeader[5]) << 16) | (Int(frameHeader[6]) << 8) | Int(frameHeader[7])
                let safeSize = (frameSize > 0 && frameSize < 1000) ? frameSize : 64
                let frameDataStart = popmIdx + 10
                let frameDataEnd = min(frameDataStart + safeSize, tagData.endIndex)
                
                if frameDataStart < frameDataEnd {
                    let frameData = tagData.subdata(in: frameDataStart..<frameDataEnd)
                    // POPM format: email\0 + rating_byte + counter (optional)
                    if let nullPos = frameData.firstIndex(of: 0) {
                        let ratingPos = frameData.index(after: nullPos)
                        if ratingPos < frameData.endIndex {
                            let ratingByte = frameData[ratingPos]
                            let stars = mapPOPMByteToStars(ratingByte)
                            if stars > 0 {
                                return stars
                            }
                        }
                    }
                }
            }
            searchStart = popmRange.upperBound
        }
        return 0
    }
}

private extension AVMetadataItem {
    var keyString: String? {
        if let keyStr = key as? String {
            return keyStr
        } else if let num = key as? NSNumber {
            return num.stringValue
        }
        return nil
    }
}
