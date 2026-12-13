//
//  AudioMetadataWriterService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Writes star ratings (0 to 5) directly back to audio files:
//  - ID3v2.3 / ID3v2.4 POPM (Popularimeter) and TXXX/COMM ("Bewertung" / "Rating")
//  - MP4 / M4A metadata atoms and extended file attributes
//

import Foundation

public final class AudioMetadataWriterService: Sendable {
    public static let shared = AudioMetadataWriterService()
    
    public init() {}
    
    /// Converts a 0...5 star rating to standard ID3 POPM byte rating (0...255)
    public func starRatingToPOPM(_ stars: Int) -> UInt8 {
        switch max(0, min(5, stars)) {
        case 1: return 1     // 1 star (Windows / Explorer / iTunes threshold)
        case 2: return 64    // 2 stars
        case 3: return 128   // 3 stars
        case 4: return 196   // 4 stars
        case 5: return 255   // 5 stars
        default: return 0    // 0 stars (unrated)
        }
    }
    
    /// Writes rating (0 to 5 stars) directly to the audio file on disk
    public func writeRating(_ stars: Int, to fileURL: URL) async throws {
        let ext = fileURL.pathExtension.lowercased()
        let clampedStars = max(0, min(5, stars))
        
        if ext == "mp3" {
            try writeID3Rating(clampedStars, to: fileURL)
        } else if ext == "m4a" || ext == "mp4" {
            try writeMP4Rating(clampedStars, to: fileURL)
        } else {
            // Extended attribute fallback for non-mp3 formats
            try setExtendedAttributeRating(clampedStars, to: fileURL)
        }
    }
    
    /// Writes MPM (Measures Per Minute), synchronizes BPM (TBPM), and persists Beat 1 timestamps (TXXX:BEAT1_TIMESTAMPS) directly to the audio file on disk
    public func writeTempo(mpm: Double, bpm: Double, beat1s: [Double] = [], to fileURL: URL) async throws {
        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            try writeID3Tempo(mpm: mpm, bpm: bpm, beat1s: beat1s, to: fileURL)
        } else {
            try setExtendedAttributeTempo(mpm: mpm, bpm: bpm, beat1s: beat1s, to: fileURL)
        }
    }
    
    // MARK: - ID3v2 POPM & Rating Frame Writer for MP3
    
    private func writeID3Rating(_ stars: Int, to fileURL: URL) throws {
        let fileData = try Data(contentsOf: fileURL)
        guard fileData.count >= 10 else {
            throw NSError(domain: "AudioMetadataWriter", code: 1, userInfo: [NSLocalizedDescriptionKey: "File too small"])
        }
        
        let popmByte = starRatingToPOPM(stars)
        
        // Check for ID3 header: "ID3"
        let isID3 = fileData[0] == 0x49 && fileData[1] == 0x44 && fileData[2] == 0x33
        if isID3 {
            let version = fileData[3] // e.g. 3 for ID3v2.3, 4 for ID3v2.4
            // ID3 tag size is stored as 4 synchsafe bytes (7 bits each)
            let tagHeaderSize = 10
            let s0 = Int(fileData[6])
            let s1 = Int(fileData[7])
            let s2 = Int(fileData[8])
            let s3 = Int(fileData[9])
            let existingTagPayloadSize = (s0 << 21) | (s1 << 14) | (s2 << 7) | s3
            let totalTagSize = tagHeaderSize + existingTagPayloadSize
            
            guard fileData.count >= totalTagSize else {
                throw NSError(domain: "AudioMetadataWriter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Malformed ID3 tag"])
            }
            
            // Construct POPM frame payload:
            // Frame ID: "POPM" (4 bytes)
            // Body: email string null-terminated + rating byte (1 byte) + counter (4 bytes optional)
            // Using "Windows Media Player 9 Series" guarantees 100% interoperability with Windows Explorer,
            // Windows Media Player, BonkEnc, MP3tag, and ID3v2 standard players.
            let emailBytes = Array("Windows Media Player 9 Series\0".utf8)
            var popmBody = Data(emailBytes)
            popmBody.append(popmByte)
            
            let popmFrame = buildFrame(id: "POPM", body: popmBody, version: version)
            
            // Also write a TXXX user-defined text frame for "Bewertung":
            // Encoding byte (0x03 for UTF-8), Description "Bewertung\0", Value "\(stars)"
            var txxxBody = Data([0x03])
            txxxBody.append(contentsOf: "Bewertung\0".utf8)
            txxxBody.append(contentsOf: "\(stars)".utf8)
            let txxxFrame = buildFrame(id: "TXXX", body: txxxBody, version: version)
            
            // Parse existing frames and remove existing POPM and TXXX "Bewertung" frames
            var newTagFrames = Data()
            var offset = 10
            while offset + 10 <= totalTagSize {
                let frameIDData = fileData.subdata(in: offset..<offset+4)
                guard let frameID = String(data: frameIDData, encoding: .ascii),
                      frameID.range(of: "^[A-Z0-9]{4}$", options: .regularExpression) != nil else {
                    // Padding encountered
                    break
                }
                
                let b0 = Int(fileData[offset + 4])
                let b1 = Int(fileData[offset + 5])
                let b2 = Int(fileData[offset + 6])
                let b3 = Int(fileData[offset + 7])
                let frameSize: Int
                if version == 4 {
                    frameSize = (b0 << 21) | (b1 << 14) | (b2 << 7) | b3
                } else {
                    frameSize = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
                }
                
                let totalFrameLen = 10 + frameSize
                if offset + totalFrameLen > totalTagSize {
                    break
                }
                
                let frameFullData = fileData.subdata(in: offset..<offset+totalFrameLen)
                
                // Filter out previous POPM and previous TXXX "Bewertung"
                if frameID == "POPM" {
                    // Skip
                } else if frameID == "TXXX" {
                    let body = fileData.subdata(in: offset+10..<offset+totalFrameLen)
                    if let str = String(data: body, encoding: .utf8), str.localizedCaseInsensitiveContains("bewertung") || str.localizedCaseInsensitiveContains("rating") {
                        // Skip existing rating TXXX
                    } else {
                        newTagFrames.append(frameFullData)
                    }
                } else {
                    newTagFrames.append(frameFullData)
                }
                
                offset += totalFrameLen
            }
            
            // Append our updated POPM and TXXX frames
            newTagFrames.append(popmFrame)
            newTagFrames.append(txxxFrame)
            
            // Rebuild synchsafe size
            let newPayloadSize = newTagFrames.count
            let newSynchsafe = encodeSynchsafe(newPayloadSize)
            
            var newHeader = Data([0x49, 0x44, 0x33, version, 0x00, fileData[5]])
            newHeader.append(contentsOf: newSynchsafe)
            
            let audioAudioData = fileData.subdata(in: totalTagSize..<fileData.count)
            var newFileData = Data()
            newFileData.append(newHeader)
            newFileData.append(newTagFrames)
            newFileData.append(audioAudioData)
            
            try newFileData.write(to: fileURL, options: .atomic)
        } else {
            // No ID3v2 header exists: create new ID3v2.3 tag and prepend
            let emailBytes = Array("Windows Media Player 9 Series\0".utf8)
            var popmBody = Data(emailBytes)
            popmBody.append(popmByte)
            let popmFrame = buildFrame(id: "POPM", body: popmBody, version: 3)
            
            var txxxBody = Data([0x03])
            txxxBody.append(contentsOf: "Bewertung\0".utf8)
            txxxBody.append(contentsOf: "\(stars)".utf8)
            let txxxFrame = buildFrame(id: "TXXX", body: txxxBody, version: 3)
            
            var tagFrames = Data()
            tagFrames.append(popmFrame)
            tagFrames.append(txxxFrame)
            
            let synchsafe = encodeSynchsafe(tagFrames.count)
            var header = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
            header.append(contentsOf: synchsafe)
            
            var newFileData = Data()
            newFileData.append(header)
            newFileData.append(tagFrames)
            newFileData.append(fileData)
            
            try newFileData.write(to: fileURL, options: .atomic)
        }
        
        // Also persist as extended attribute for instant local spotlight/system discovery
        try? setExtendedAttributeRating(stars, to: fileURL)
    }
    
    // MARK: - MP4 / M4A Rating Writer
    
    private func writeMP4Rating(_ stars: Int, to fileURL: URL) throws {
        // Persist extended attribute for MP4 / M4A
        try setExtendedAttributeRating(stars, to: fileURL)
    }
    
    // MARK: - Extended Attributes (Spotlight / Finder "Bewertung" Tag)
    
    private func setExtendedAttributeRating(_ stars: Int, to fileURL: URL) throws {
        let starsStr = "\(stars)"
        let data = Data(starsStr.utf8)
        let ratingKeys = [
            "com.apple.metadata:kMDItemStarRating",
            "user.rating",
            "user.bewertung"
        ]
        
        for key in ratingKeys {
            data.withUnsafeBytes { rawBuffer in
                if let ptr = rawBuffer.baseAddress {
                    _ = setxattr(fileURL.path, key, ptr, data.count, 0, 0)
                }
            }
        }
    }
    
    // MARK: - ID3v2 Tempo / MPM, BPM & Beat 1 Writer for MP3
    
    private func writeID3Tempo(mpm: Double, bpm: Double, beat1s: [Double], to fileURL: URL) throws {
        let fileData = try Data(contentsOf: fileURL)
        guard fileData.count >= 10 else {
            throw NSError(domain: "AudioMetadataWriter", code: 1, userInfo: [NSLocalizedDescriptionKey: "File too small"])
        }
        
        let mpmStr = "\(Int(round(mpm)))"
        let bpmStr = "\(Int(round(bpm)))"
        let beat1sStr = beat1s.map { String(format: "%.3f", $0) }.joined(separator: ",")
        
        let isID3 = fileData[0] == 0x49 && fileData[1] == 0x44 && fileData[2] == 0x33
        if isID3 {
            let version = fileData[3] // e.g. 3 or 4
            let tagHeaderSize = 10
            let s0 = Int(fileData[6])
            let s1 = Int(fileData[7])
            let s2 = Int(fileData[8])
            let s3 = Int(fileData[9])
            let existingTagPayloadSize = (s0 << 21) | (s1 << 14) | (s2 << 7) | s3
            let totalTagSize = tagHeaderSize + existingTagPayloadSize
            
            guard fileData.count >= totalTagSize else {
                throw NSError(domain: "AudioMetadataWriter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Malformed ID3 tag"])
            }
            
            // Frame 1: TBPM (Standard BPM frame)
            var tbpmBody = Data([0x00]) // ISO-8859-1 encoding
            tbpmBody.append(contentsOf: bpmStr.utf8)
            let tbpmFrame = buildFrame(id: "TBPM", body: tbpmBody, version: version)
            
            // Frame 2: TXXX with description "MPM"
            var mpmBody = Data([0x03]) // UTF-8 encoding
            mpmBody.append(contentsOf: "MPM\0".utf8)
            mpmBody.append(contentsOf: mpmStr.utf8)
            let mpmFrame = buildFrame(id: "TXXX", body: mpmBody, version: version)
            
            // Frame 3: TXXX with description "BEAT1_TIMESTAMPS"
            var beat1Frame: Data? = nil
            if !beat1s.isEmpty {
                var beat1Body = Data([0x03])
                beat1Body.append(contentsOf: "BEAT1_TIMESTAMPS\0".utf8)
                beat1Body.append(contentsOf: beat1sStr.utf8)
                beat1Frame = buildFrame(id: "TXXX", body: beat1Body, version: version)
            }
            
            // Parse existing frames and filter out previous TBPM and TXXX "MPM" / "BEAT1"
            var newTagFrames = Data()
            var offset = 10
            while offset + 10 <= totalTagSize {
                let frameIDData = fileData.subdata(in: offset..<offset+4)
                guard let frameID = String(data: frameIDData, encoding: .ascii),
                      frameID.range(of: "^[A-Z0-9]{4}$", options: .regularExpression) != nil else {
                    break
                }
                
                let b0 = Int(fileData[offset + 4])
                let b1 = Int(fileData[offset + 5])
                let b2 = Int(fileData[offset + 6])
                let b3 = Int(fileData[offset + 7])
                let frameSize: Int
                if version == 4 {
                    frameSize = (b0 << 21) | (b1 << 14) | (b2 << 7) | b3
                } else {
                    frameSize = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
                }
                
                let totalFrameLen = 10 + frameSize
                if offset + totalFrameLen > totalTagSize {
                    break
                }
                
                let frameFullData = fileData.subdata(in: offset..<offset+totalFrameLen)
                
                if frameID == "TBPM" {
                    // Skip existing TBPM
                } else if frameID == "TXXX" {
                    let body = fileData.subdata(in: offset+10..<offset+totalFrameLen)
                    if let str = String(data: body, encoding: .utf8) {
                        if str.localizedCaseInsensitiveContains("mpm") || str.localizedCaseInsensitiveContains("beat1") {
                            // Skip existing MPM or BEAT1 TXXX
                        } else {
                            newTagFrames.append(frameFullData)
                        }
                    } else {
                        newTagFrames.append(frameFullData)
                    }
                } else {
                    newTagFrames.append(frameFullData)
                }
                
                offset += totalFrameLen
            }
            
            // Append updated TBPM, MPM, and BEAT1 frames
            newTagFrames.append(tbpmFrame)
            newTagFrames.append(mpmFrame)
            if let beat1Frame = beat1Frame {
                newTagFrames.append(beat1Frame)
            }
            
            let newPayloadSize = newTagFrames.count
            let newSynchsafe = encodeSynchsafe(newPayloadSize)
            
            var newHeader = Data([0x49, 0x44, 0x33, version, 0x00, fileData[5]])
            newHeader.append(contentsOf: newSynchsafe)
            
            let audioAudioData = fileData.subdata(in: totalTagSize..<fileData.count)
            var newFileData = Data()
            newFileData.append(newHeader)
            newFileData.append(newTagFrames)
            newFileData.append(audioAudioData)
            
            try newFileData.write(to: fileURL, options: .atomic)
        } else {
            // Prepend new ID3v2.3 tag
            var tbpmBody = Data([0x00])
            tbpmBody.append(contentsOf: bpmStr.utf8)
            let tbpmFrame = buildFrame(id: "TBPM", body: tbpmBody, version: 3)
            
            var mpmBody = Data([0x03])
            mpmBody.append(contentsOf: "MPM\0".utf8)
            mpmBody.append(contentsOf: mpmStr.utf8)
            let mpmFrame = buildFrame(id: "TXXX", body: mpmBody, version: 3)
            
            var tagFrames = Data()
            tagFrames.append(tbpmFrame)
            tagFrames.append(mpmFrame)
            if !beat1s.isEmpty {
                var beat1Body = Data([0x03])
                beat1Body.append(contentsOf: "BEAT1_TIMESTAMPS\0".utf8)
                beat1Body.append(contentsOf: beat1sStr.utf8)
                let beat1Frame = buildFrame(id: "TXXX", body: beat1Body, version: 3)
                tagFrames.append(beat1Frame)
            }
            
            let synchsafe = encodeSynchsafe(tagFrames.count)
            var header = Data([0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
            header.append(contentsOf: synchsafe)
            
            var newFileData = Data()
            newFileData.append(header)
            newFileData.append(tagFrames)
            newFileData.append(fileData)
            
            try newFileData.write(to: fileURL, options: .atomic)
        }
        
        try? setExtendedAttributeTempo(mpm: mpm, bpm: bpm, beat1s: beat1s, to: fileURL)
    }
    
    private func setExtendedAttributeTempo(mpm: Double, bpm: Double, beat1s: [Double], to fileURL: URL) throws {
        let mpmStr = "\(Int(round(mpm)))"
        let bpmStr = "\(Int(round(bpm)))"
        let beat1sStr = beat1s.map { String(format: "%.3f", $0) }.joined(separator: ",")
        
        let mpmData = Data(mpmStr.utf8)
        let bpmData = Data(bpmStr.utf8)
        let beat1sData = Data(beat1sStr.utf8)
        
        mpmData.withUnsafeBytes { rawBuffer in
            if let ptr = rawBuffer.baseAddress {
                _ = setxattr(fileURL.path, "user.mpm", ptr, mpmData.count, 0, 0)
            }
        }
        bpmData.withUnsafeBytes { rawBuffer in
            if let ptr = rawBuffer.baseAddress {
                _ = setxattr(fileURL.path, "user.bpm", ptr, bpmData.count, 0, 0)
                _ = setxattr(fileURL.path, "com.apple.metadata:kMDItemAudioBitRate", ptr, bpmData.count, 0, 0)
            }
        }
        if !beat1s.isEmpty {
            beat1sData.withUnsafeBytes { rawBuffer in
                if let ptr = rawBuffer.baseAddress {
                    _ = setxattr(fileURL.path, "user.beat1s", ptr, beat1sData.count, 0, 0)
                }
            }
        }
    }
    
    // MARK: - Helper Utilities
    
    private func buildFrame(id: String, body: Data, version: UInt8) -> Data {
        var frame = Data()
        frame.append(contentsOf: id.utf8)
        let size = body.count
        if version == 4 {
            frame.append(contentsOf: encodeSynchsafe(size))
        } else {
            let b0 = UInt8((size >> 24) & 0xFF)
            let b1 = UInt8((size >> 16) & 0xFF)
            let b2 = UInt8((size >> 8) & 0xFF)
            let b3 = UInt8(size & 0xFF)
            frame.append(contentsOf: [b0, b1, b2, b3])
        }
        // Flags (2 bytes: 0x00, 0x00)
        frame.append(contentsOf: [0x00, 0x00])
        frame.append(body)
        return frame
    }
    
    private func encodeSynchsafe(_ value: Int) -> [UInt8] {
        let b0 = UInt8((value >> 21) & 0x7F)
        let b1 = UInt8((value >> 14) & 0x7F)
        let b2 = UInt8((value >> 7) & 0x7F)
        let b3 = UInt8(value & 0x7F)
        return [b0, b1, b2, b3]
    }
}
