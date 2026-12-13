//
//  SongIdentificationService.swift
//  DancePlayer
//
//  Uses ShazamKit to recognise tracks and correct title/artist, and downloads
//  the matched artwork. Successfully identified tracks carry `identifiedAt`
//  and are skipped on later runs.
//

import Foundation
import AVFoundation
import ShazamKit
import Observation
import SwiftData

public struct RecognitionResult: Identifiable, Sendable {
    public enum Kind: String, Sendable {
        case identified
        case notFound
        case failed
    }
    
    public let id = UUID()
    public let originalTitle: String
    public let matchedTitle: String?
    public let matchedArtist: String?
    public let kind: Kind
    public let detail: String?
    public let artworkData: Data?
    public let danceType: DanceType?
    public let isHeuristic: Bool
}

@MainActor
@Observable
public final class SongIdentificationService {
    public static let shared = SongIdentificationService()
    
    public private(set) var isRunning = false
    public private(set) var currentTrackTitle: String?
    public private(set) var currentTrackArtist: String?
    public private(set) var completed = 0
    public private(set) var total = 0
    public private(set) var identifiedCount = 0
    public private(set) var notFoundCount = 0
    public private(set) var failedCount = 0
    public private(set) var lastError: String?
    public private(set) var recentResults: [RecognitionResult] = []
    /// Successfully identified songs (newest first), kept across runs for the
    /// "Recently identified" list.
    public private(set) var recentlyIdentified: [RecognitionResult] = []
    
    private var task: Task<Void, Never>?
    private var lastMatchTitle: String?
    private var lastMatchArtist: String?
    private var lastFailureDetail: String?
    private var lastMatchArtwork: Data?
    private var lastWasHeuristic = false
    
    private init() {}
    
    /// Starts recognition for every track in `tracks` that has never been
    /// identified successfully.
    public func start(tracks: [Track], context: ModelContext) {
        guard !isRunning else { return }
        
        let pending = tracks.filter { $0.identifiedAt == nil }
        guard !pending.isEmpty else { return }
        
        total = pending.count
        completed = 0
        identifiedCount = 0
        notFoundCount = 0
        failedCount = 0
        lastError = nil
        recentResults = []
        lastMatchTitle = nil
        lastMatchArtist = nil
        lastFailureDetail = nil
        isRunning = true
        
        task = Task { [weak self] in
            guard let self else { return }
            
            for track in pending {
                if Task.isCancelled { break }
                
                let originalTitle = track.title
                self.currentTrackTitle = track.title
                self.currentTrackArtist = track.artist
                self.lastMatchTitle = nil
                self.lastMatchArtist = nil
                self.lastFailureDetail = nil
                self.lastMatchArtwork = nil
                self.lastWasHeuristic = false
                
                let outcome = await self.identify(track, context: context)
                if Task.isCancelled { break }
                
                switch outcome {
                case .identified: self.identifiedCount += 1
                case .notFound: self.notFoundCount += 1
                case .failed: self.failedCount += 1
                }
                
                self.recentResults.insert(
                    RecognitionResult(
                        originalTitle: originalTitle,
                        matchedTitle: self.lastMatchTitle,
                        matchedArtist: self.lastMatchArtist,
                        kind: outcome == .identified ? .identified : (outcome == .notFound ? .notFound : .failed),
                        detail: outcome == .identified ? nil : self.lastFailureDetail,
                        artworkData: self.lastMatchArtwork,
                        danceType: track.danceType,
                        isHeuristic: self.lastWasHeuristic
                    ),
                    at: 0
                )
                if self.recentResults.count > 8 {
                    self.recentResults.removeLast()
                }
                
                if outcome == .identified {
                    self.recentlyIdentified.insert(self.recentResults[0], at: 0)
                    if self.recentlyIdentified.count > 10 {
                        self.recentlyIdentified.removeLast()
                    }
                }
                
                self.completed += 1
                
                // Stay gentle with the Shazam service during large batches.
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
            
            self.currentTrackTitle = nil
            self.currentTrackArtist = nil
            self.isRunning = false
            self.task = nil
        }
    }
    
    /// Cancels after the track that is currently being matched.
    public func cancel() {
        task?.cancel()
    }
    
    // MARK: - Recognition
    
    private enum Outcome {
        case identified
        case notFound
        case failed
    }
    
    private func identify(_ track: Track, context: ModelContext) async -> Outcome {
        guard let url = resolveURL(for: track) else {
            lastFailureDetail = "Audiodatei nicht gefunden"
            return .failed
        }
        
        let safeStart = max(0, min(track.cueStartSec, max(0, track.durationSec - 10)))
        var (item, error) = await matchItem(in: url, at: safeStart)
        
        if Task.isCancelled { return .failed }
        
        // Long intros or silence at the start: retry deeper into the track.
        if item == nil, error == nil, track.durationSec > 45 {
            let alternative = max(0, min(track.durationSec * 0.4, track.durationSec - 10))
            if abs(alternative - safeStart) > 5 {
                (item, error) = await matchItem(in: url, at: alternative)
            }
        }
        
        if Task.isCancelled { return .failed }
        
        if let item {
            lastWasHeuristic = false
            lastMatchTitle = item.title
            lastMatchArtist = item.artist
            
            if let title = item.title, !title.isEmpty {
                track.title = title
            }
            if let artist = item.artist, !artist.isEmpty {
                track.artist = artist
            }
            track.identifiedAt = Date()
            track.identificationSourceRaw = "shazam"
            
            if let artworkURL = item.artworkURL,
               let (data, _) = try? await URLSession.shared.data(from: artworkURL),
               !data.isEmpty, data.count < 4_000_000 {
                track.artworkData = data
                lastMatchArtwork = data
            } else {
                lastMatchArtwork = track.artworkData
            }
            
            try? context.save()
            return .identified
        }
        
        // Last resort: the song may simply not be in Shazam's audio catalog.
        // Look the title up online (iTunes Search) and mark the result as
        // heuristic so the UI can show a question mark.
        if let match = await lookupMetadata(title: track.title, artist: track.artist) {
            lastWasHeuristic = true
            lastMatchTitle = match.title
            lastMatchArtist = match.artist
            
            track.title = match.title
            track.artist = match.artist
            track.identifiedAt = Date()
            track.identificationSourceRaw = "metadata"
            
            if let artworkURL = match.artworkURL,
               let (data, _) = try? await URLSession.shared.data(from: artworkURL),
               !data.isEmpty, data.count < 4_000_000 {
                track.artworkData = data
                lastMatchArtwork = data
            } else {
                lastMatchArtwork = track.artworkData
            }
            
            try? context.save()
            return .identified
        }
        
        if let error {
            let message = friendlyError(error)
            lastFailureDetail = message
            lastError = message
            return .failed
        }
        lastFailureDetail = "Kein Treffer im Shazam-Katalog"
        return .notFound
    }
    
    // MARK: - Metadata lookup (Deezer Search)
    
    private struct MetadataMatch {
        let title: String
        let artist: String
        let artworkURL: URL?
    }
    
    private struct DeezerSearchResponse: Decodable {
        let data: [DeezerTrack]
    }
    
    private struct DeezerTrack: Decodable {
        let title: String?
        let artist: DeezerArtist?
        let album: DeezerAlbum?
    }
    
    private struct DeezerArtist: Decodable {
        let name: String?
    }
    
    private struct DeezerAlbum: Decodable {
        let coverXl: String?
        let coverBig: String?
        
        enum CodingKeys: String, CodingKey {
            case coverXl = "cover_xl"
            case coverBig = "cover_big"
        }
    }
    
    private func lookupMetadata(title: String, artist: String) async -> MetadataMatch? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanTitle.count >= 2 else { return nil }
        
        let artistIsUseful = isMeaningfulArtist(artist)
        let term = artistIsUseful ? "\(cleanTitle) \(artist)" : cleanTitle
        
        var components = URLComponents(string: "https://api.deezer.com/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: term),
            URLQueryItem(name: "limit", value: "12")
        ]
        guard let url = components?.url else { return nil }
        
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let response = try? JSONDecoder().decode(DeezerSearchResponse.self, from: data) else {
            return nil
        }
        
        var best: (track: DeezerTrack, score: Double)?
        for track in response.data {
            guard let name = track.title else { continue }
            var score = titleSimilarity(cleanTitle, name)
            if artistIsUseful, let candidateArtist = track.artist?.name {
                score += 0.12 * titleSimilarity(artist, candidateArtist)
            }
            if score > (best?.score ?? 0) {
                best = (track, score)
            }
        }
        
        guard let best, best.score >= 0.72,
              let matchedTitle = best.track.title,
              let matchedArtist = best.track.artist?.name else {
            return nil
        }
        
        var artworkURL: URL?
        if let raw = best.track.album?.coverXl ?? best.track.album?.coverBig {
            artworkURL = URL(string: raw)
        }
        
        return MetadataMatch(title: matchedTitle, artist: matchedArtist, artworkURL: artworkURL)
    }
    
    private func isMeaningfulArtist(_ artist: String) -> Bool {
        let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        
        let lower = trimmed.lowercased()
        if lower == "unknown artist" || lower == "unknown" { return false }
        
        return !DanceType.allCases.contains {
            $0.rawValue.lowercased() == lower || $0.abbreviation.lowercased() == lower
        }
    }
    
    private func titleSimilarity(_ lhs: String, _ rhs: String) -> Double {
        let a = normalizeTitle(lhs)
        let b = normalizeTitle(rhs)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 1 }
        if a.contains(b) || b.contains(a) { return 0.9 }
        
        let distance = levenshtein(a, b)
        let length = max(a.count, b.count)
        return max(0, 1 - Double(distance) / Double(max(1, length)))
    }
    
    private func normalizeTitle(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .replacingOccurrences(of: "\\(.*?\\)", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\[.*?\\]", with: " ", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
    
    private func levenshtein(_ a: String, _ b: String) -> Int {
        let aChars = Array(a)
        let bChars = Array(b)
        if aChars.isEmpty { return bChars.count }
        if bChars.isEmpty { return aChars.count }
        
        var previous = Array(0...bChars.count)
        var current = [Int](repeating: 0, count: bChars.count + 1)
        
        for i in 1...aChars.count {
            current[0] = i
            for j in 1...bChars.count {
                let cost = aChars[i - 1] == bChars[j - 1] ? 0 : 1
                current[j] = min(
                    previous[j] + 1,
                    current[j - 1] + 1,
                    previous[j - 1] + cost
                )
            }
            swap(&previous, &current)
        }
        return previous[bChars.count]
    }
    
    private func matchItem(in url: URL, at startSeconds: Double) async -> (SHMatchedMediaItem?, String?) {
        let signature = await Task.detached(priority: .utility) {
            Self.makeSignature(from: url, startSeconds: startSeconds)
        }.value
        
        guard let signature else {
            return (nil, "Signatur konnte nicht erzeugt werden")
        }
        
        let matcher = ShazamMatcher()
        let item = await matcher.match(signature)
        return (item, matcher.errorDescription)
    }
    
    private func friendlyError(_ raw: String) -> String {
        if raw.contains("202") {
            return "Shazam-Katalog nicht erreichbar (Match attempt failed, Code 202)"
        }
        if raw.contains("201") {
            return "Audiosignatur zu kurz (Code 201)"
        }
        return raw
    }
    
    private func resolveURL(for track: Track) -> URL? {
        if let cached = AudioCacheManager.shared.localCacheURL(for: track) {
            return cached
        }
        if let bookmark = track.bookmarkData,
           let resolved = FileAccessService.shared.resolveBookmark(from: bookmark) {
            return resolved.url
        }
        return nil
    }
    
    /// Builds a ~10 s Shazam signature from the start of the file.
    ///
    /// `SHSignatureGenerator.signature(from:)` produces a signature for the whole
    /// asset (e.g. 133 s), which ShazamKit rejects as invalid. Query signatures
    /// must be short, so the audio is read into a buffer and — if the file uses
    /// an unsupported sample rate — converted to 44.1 kHz first.
    nonisolated private static func makeSignature(from url: URL, startSeconds: Double = 0) -> SHSignature? {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let inputFormat = file.processingFormat
        guard inputFormat.sampleRate > 0 else { return nil }
        
        let maxSeconds = 10.0
        let startFrame = AVAudioFramePosition(max(0, startSeconds) * inputFormat.sampleRate)
        file.framePosition = min(startFrame, file.length)
        let framesToRead = AVAudioFrameCount(min(Double(file.length - file.framePosition), maxSeconds * inputFormat.sampleRate))
        guard framesToRead > 0,
              let inputBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: framesToRead) else {
            return nil
        }
        
        do {
            try file.read(into: inputBuffer)
        } catch {
            return nil
        }
        
        let supportedRates: [Double] = [44_100, 48_000, 32_000, 16_000]
        let rateIsSupported = supportedRates.contains { abs($0 - inputFormat.sampleRate) < 1 }
        
        let generator = SHSignatureGenerator()
        if rateIsSupported {
            do {
                try generator.append(inputBuffer, at: nil)
                return generator.signature()
            } catch {
                return nil
            }
        }
        
        // Resample to 44.1 kHz, which ShazamKit accepts.
        guard let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 44_100,
            channels: inputFormat.channelCount,
            interleaved: false
        ), let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            return nil
        }
        
        let ratio = outputFormat.sampleRate / inputFormat.sampleRate
        let outputCapacity = AVAudioFrameCount(Double(framesToRead) * ratio)
        guard outputCapacity > 0,
              let outputBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
            return nil
        }
        
        var conversionError: NSError?
        var suppliedInput = false
        converter.convert(to: outputBuffer, error: &conversionError) { _, status in
            if suppliedInput {
                status.pointee = .noDataNow
                return nil
            }
            suppliedInput = true
            status.pointee = .haveData
            return inputBuffer
        }
        
        guard conversionError == nil else { return nil }
        
        do {
            try generator.append(outputBuffer, at: nil)
            return generator.signature()
        } catch {
            return nil
        }
    }
}

/// One-shot Shazam session. Polls for the delegate result so cancellation can
/// stop the wait without leaking a continuation.
private nonisolated final class ShazamMatcher: NSObject, SHSessionDelegate {
    private let session = SHSession()
    private let lock = NSLock()
    private var result: SHMatchedMediaItem?
    private var finished = false
    private var errorDescriptionStorage: String?
    
    var errorDescription: String? {
        lock.lock()
        defer { lock.unlock() }
        return errorDescriptionStorage
    }
    
    override init() {
        super.init()
        session.delegate = self
    }
    
    func match(_ signature: SHSignature, timeout: TimeInterval = 12) async -> SHMatchedMediaItem? {
        session.match(signature)
        let deadline = Date().addingTimeInterval(timeout)
        
        while Date() < deadline, !Task.isCancelled {
            let state = snapshot()
            if state.finished { return state.item }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return nil
    }
    
    /// Synchronous snapshot so NSLock is never used directly in an async context.
    private func snapshot() -> (finished: Bool, item: SHMatchedMediaItem?) {
        lock.lock()
        defer { lock.unlock() }
        return (finished, result)
    }
    
    private func finish(with item: SHMatchedMediaItem?) {
        lock.lock()
        if !finished {
            result = item
            finished = true
        }
        lock.unlock()
    }
    
    func session(_ session: SHSession, didFind match: SHMatch) {
        finish(with: match.mediaItems.first)
    }
    
    func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        if let error {
            debugLog("ShazamKit no match: \(error.localizedDescription)")
            lock.lock()
            errorDescriptionStorage = error.localizedDescription
            lock.unlock()
        }
        finish(with: nil)
    }
}

#if DEBUG
extension SongIdentificationService {
    /// Debug-only end-to-end check that does not touch stored tracks.
    nonisolated static func debugRecognitionReport(for url: URL, startSeconds: Double = 0) async -> String {
        guard let signature = makeSignature(from: url, startSeconds: startSeconds) else {
            return "signature generation failed"
        }
        let matcher = ShazamMatcher()
        guard let item = await matcher.match(signature) else {
            return "signature duration \(String(format: "%.1f", signature.duration))s -> no match"
        }
        return "signature duration \(String(format: "%.1f", signature.duration))s -> \(item.title ?? "?") / \(item.artist ?? "?")"
    }
}
#endif

#if DEBUG
extension SongIdentificationService {
    /// Debug-only metadata lookup without touching stored tracks.
    func debugMetadataLookup(title: String, artist: String) async -> String {
        guard let match = await lookupMetadata(title: title, artist: artist) else {
            return "no metadata match"
        }
        return "\(match.title) / \(match.artist) / \(match.artworkURL?.absoluteString ?? "no artwork")"
    }
}
#endif
