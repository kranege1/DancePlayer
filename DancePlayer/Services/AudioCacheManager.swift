//
//  AudioCacheManager.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Sandbox local audio caching to eliminate network latency and ensure 100% offline studio reliability.
//

import Foundation
import CryptoKit

public final class AudioCacheManager: Sendable {
    public static let shared = AudioCacheManager()
    
    private let cacheDirectoryName = "AudioCache"
    
    public init() {
        createCacheDirectoryIfNeeded()
    }
    
    private var cacheDirectoryURL: URL {
        let fileManager = FileManager.default
        let baseDir: URL
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            baseDir = appSupport
        } else {
            baseDir = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        }
        let cacheDir = baseDir.appendingPathComponent(cacheDirectoryName, isDirectory: true)
        return cacheDir
    }
    
    private func createCacheDirectoryIfNeeded() {
        let dir = cacheDirectoryURL
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }
    
    /// Computes the expected relative cache path for a track
    public func cacheRelativePath(for trackID: UUID, fileExtension: String) -> String {
        let ext = fileExtension.isEmpty ? "mp3" : fileExtension
        return "\(cacheDirectoryName)/\(trackID.uuidString).\(ext)"
    }
    
    /// Resolves the local file URL if cached in sandbox
    public func localCacheURL(for track: Track) -> URL? {
        let fileManager = FileManager.default
        let searchBases = [
            fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
            fileManager.urls(for: .documentDirectory, in: .userDomainMask).first,
            fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
        ].compactMap { $0 }
        
        // 1. Check relative path if recorded
        if let relPath = track.localCacheRelativePath {
            for base in searchBases {
                let fullURL = base.appendingPathComponent(relPath)
                if fileManager.fileExists(atPath: fullURL.path),
                   let attr = try? fileManager.attributesOfItem(atPath: fullURL.path),
                   let size = attr[.size] as? Int64, size > 1024 {
                    return fullURL
                }
            }
            // Also check directly under AudioCache/ if relPath didn't prefix it
            let cacheURL = cacheDirectoryURL.appendingPathComponent(relPath)
            if fileManager.fileExists(atPath: cacheURL.path),
               let attr = try? fileManager.attributesOfItem(atPath: cacheURL.path),
               let size = attr[.size] as? Int64, size > 1024 {
                return cacheURL
            }
        }
        
        // 2. Scan AudioCache directory for track.id or title prefix
        let prefix = track.id.uuidString
        if let items = try? fileManager.contentsOfDirectory(at: cacheDirectoryURL, includingPropertiesForKeys: nil) {
            for item in items {
                let name = item.lastPathComponent
                if name.hasPrefix(prefix) {
                    return item
                }
                // Fallback: match by title without extension if title exists in filename
                let trackTitleSimple = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trackTitleSimple.isEmpty && name.localizedCaseInsensitiveContains(trackTitleSimple) {
                    return item
                }
            }
        }
        
        // 3. Fallback scan across common app directories for matching file
        let trackTitleClean = track.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trackTitleClean.isEmpty {
            for base in searchBases {
                if let enumerator = fileManager.enumerator(at: base, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                    for case let fileURL as URL in enumerator {
                        let fname = fileURL.deletingPathExtension().lastPathComponent.lowercased()
                        if fname.contains(trackTitleClean) || trackTitleClean.contains(fname) {
                            if let attr = try? fileManager.attributesOfItem(atPath: fileURL.path),
                               let size = attr[.size] as? Int64, size > 1024 {
                                return fileURL
                            }
                        }
                    }
                }
            }
        }
        
        return nil
    }
    
    /// Returns the local cached URL for a given track, downloading and copying from iCloud if needed
    public func getOrCacheAudioFile(from sourceURL: URL, trackID: UUID) async throws -> URL {
        createCacheDirectoryIfNeeded()
        
        let fileExtension = sourceURL.pathExtension.isEmpty ? "mp3" : sourceURL.pathExtension
        let cachedFileName = "\(trackID.uuidString).\(fileExtension)"
        let destinationURL = cacheDirectoryURL.appendingPathComponent(cachedFileName)
        
        // Return cached file if already exists and has size
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            let attributes = try? FileManager.default.attributesOfItem(atPath: destinationURL.path)
            if let size = attributes?[.size] as? Int64, size > 1024 {
                return destinationURL
            }
        }
        
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }
        
        // Ensure iCloud ubiquitous download is triggered if needed
        if FileManager.default.isUbiquitousItem(at: sourceURL) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: sourceURL)
        }
        
        // Safely copy to local sandbox cache
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try? FileManager.default.removeItem(at: destinationURL)
        }
        
        // Try direct file copy first; fallback to NSFileCoordinator or Data read/write
        var copySucceeded = false
        do {
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            copySucceeded = true
        } catch {
            // Fallback 1: NSFileCoordinator
            var coordError: NSError?
            let coordinator = NSFileCoordinator()
            coordinator.coordinate(readingItemAt: sourceURL, options: .withoutChanges, error: &coordError) { readURL in
                do {
                    let data = try Data(contentsOf: readURL, options: .mappedIfSafe)
                    try data.write(to: destinationURL, options: .atomic)
                    copySucceeded = true
                } catch {
                    debugLog("NSFileCoordinator copy failed: \(error)")
                }
            }
        }
        
        // Fallback 2: Direct Data stream
        if !copySucceeded {
            let data = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
            try data.write(to: destinationURL, options: .atomic)
        }
        
        return destinationURL
    }
    
    /// Computes SHA256 file hash for deduplication
    public func computeFileHash(for url: URL) -> String {
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let hash = SHA256.hash(data: data)
            return hash.compactMap { String(format: "%02x", $0) }.joined()
        } catch {
            return ""
        }
    }
    
    /// Clears all cached files to free up disk space
    public func clearCache() {
        let dir = cacheDirectoryURL
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for item in items {
            try? FileManager.default.removeItem(at: item)
        }
    }
}
