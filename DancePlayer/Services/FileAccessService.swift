//
//  FileAccessService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Security-Scoped Bookmark management for persistent iCloud Drive and local file access.
//

import Foundation

public final class FileAccessService: Sendable {
    // Bookmark resolution and security-scoped access are stateless and must be
    // callable from background metadata writers, so keep the service off the
    // main actor despite the project's default MainActor isolation.
    public nonisolated static let shared = FileAccessService()
    
    public nonisolated init() {}
    
    /// Creates a persistent security-scoped bookmark for a file or folder URL
    public nonisolated func createBookmarkData(for url: URL) -> Data? {
        // Attempt with security scope first
        #if os(macOS)
        let optionsList: [URL.BookmarkCreationOptions] = [[.withSecurityScope], []]
        #else
        let optionsList: [URL.BookmarkCreationOptions] = [[]]
        #endif
        
        for options in optionsList {
            do {
                let data = try url.bookmarkData(
                    options: options,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                return data
            } catch {
                continue
            }
        }
        debugLog("Failed to create bookmark data for \(url.lastPathComponent)")
        return nil
    }
    
    /// Resolves a security-scoped bookmark and starts accessing the resource
    public nonisolated func resolveBookmark(from data: Data) -> (url: URL, isStale: Bool)? {
        #if os(macOS)
        let optionsList: [URL.BookmarkResolutionOptions] = [
            [.withSecurityScope],
            [.withoutUI],
            []
        ]
        #else
        let optionsList: [URL.BookmarkResolutionOptions] = [[], [.withoutUI]]
        #endif
        
        for options in optionsList {
            var isStale = false
            do {
                let url = try URL(
                    resolvingBookmarkData: data,
                    options: options,
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
                
                let didStart = url.startAccessingSecurityScopedResource()
                if !didStart {
                    debugLog("Note: startAccessingSecurityScopedResource returned false for \(url.path)")
                }
                
                return (url, isStale)
            } catch {
                continue
            }
        }
        debugLog("Failed to resolve bookmark with all options")
        return nil
    }
    
    /// Safely stops accessing a security scoped resource
    public nonisolated func stopAccessing(url: URL) {
        url.stopAccessingSecurityScopedResource()
    }
}
