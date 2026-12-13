//
//  AnnouncementService.swift
//  DancePlayer
//
//  Plays studio-recorded ultra-realistic neural MP3 announcements for tournament marshalling.
//  Concatenates atomic spoken words in sequence:
//  [Dance Name MP3] -> (optional pause) -> ["Heat" MP3] -> (optional pause) -> [Number 1-8 MP3]
//  Fallback to system speech synthesizer if text contains unmapped words.
//

import Foundation
import AVFoundation

public final class AnnouncementService: NSObject, @unchecked Sendable, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    public static let shared = AnnouncementService()
    
    private var activePlayer: AVAudioPlayer?
    private var playlistQueue: [URL] = []
    private let synthesizer = AVSpeechSynthesizer()
    private var pausedAudioWhilePlaying = false
    /// Invalidates players that are still being prepared when an announcement
    /// is stopped or replaced.
    private var queueGeneration = 0
    
    public override init() {
        super.init()
        synthesizer.delegate = self
    }
    
    /// Speaks or plays a dance announcement by concatenating atomic words (e.g. "Samba", "Heat", "1")
    public func speak(text: String, language: String = "en-US") {
        stop()
        
        let sequence = resolveAnnouncementSequence(for: text)
        if !sequence.isEmpty {
            self.playlistQueue = sequence
            playNextInQueue()
            return
        }
        
        // Fallback to system neural voice synthesizer if unmapped
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.48 // Clear, measured delivery
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        
        if let voice = AVSpeechSynthesisVoice(language: language) {
            utterance.voice = voice
        }
        
        synthesizer.speak(utterance)
    }
    
    /// Freezes spoken announcements (speech and any queued audio) while paused.
    /// Only what was actually running is resumed — finished prompts stay finished.
    public func pausePlayback() {
        if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .immediate)
        }
        if let player = activePlayer, player.isPlaying {
            pausedAudioWhilePlaying = true
            player.pause()
        }
    }
    
    public func resumePlayback() {
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
        }
        guard pausedAudioWhilePlaying, let player = activePlayer else { return }
        pausedAudioWhilePlaying = false
        player.play()
    }
    
    public func stop() {
        queueGeneration += 1
        playlistQueue.removeAll()
        if let player = activePlayer, player.isPlaying {
            player.stop()
        }
        activePlayer = nil
        
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
    
    private func playNextInQueue() {
        guard !playlistQueue.isEmpty else {
            activePlayer = nil
            return
        }
        
        let nextURL = playlistQueue.removeFirst()
        let generation = queueGeneration
        
        // `prepareToPlay()` activates the shared audio session, and doing that
        // on the main thread is reported as a hang risk. Prepare on a worker
        // queue and start playback back on the main queue.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let prepared = try? AVAudioPlayer(contentsOf: nextURL)
            prepared?.volume = 1.0
            prepared?.prepareToPlay()
            
            DispatchQueue.main.async {
                guard let self, generation == self.queueGeneration else { return }
                
                guard let prepared else {
                    debugLog("Failed to play atomic announcement MP3 at \(nextURL.lastPathComponent)")
                    self.playNextInQueue()
                    return
                }
                
                prepared.delegate = self
                prepared.play()
                self.activePlayer = prepared
            }
        }
    }
    
    // MARK: - AVAudioPlayerDelegate
    
    public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        // Small natural 80ms pause between spoken words
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.playNextInQueue()
        }
    }
    
    // MARK: - Sequence Resolver
    
    private func resolveAnnouncementSequence(for text: String) -> [URL] {
        let clean = text.lowercased()
        var urls: [URL] = []
        
        // 1. Detect Dance Name
        let danceDefs: [(file: String, keywords: [String])] = [
            ("announce_samba", ["samba", "sb", "sa"]),
            ("announce_chacha", ["cha cha cha", "chacha", "cha-cha", "cha cha"]),
            ("announce_rumba", ["rumba", "rhumba", "rb"]),
            ("announce_paso_doble", ["paso doble", "pasodoble", "paso"]),
            ("announce_jive", ["jive"]),
            ("announce_waltz", ["slow waltz", "langsamer walzer", "english waltz", "ewaltz", "waltz"]),
            ("announce_tango", ["tango"]),
            ("announce_viennese_waltz", ["viennese waltz", "wiener walzer", "vwaltz", "viennese"]),
            ("announce_foxtrot", ["slow foxtrot", "slowfoxtrot", "slow fox", "slowfox", "foxtrot"]),
            ("announce_quickstep", ["quickstep", "quick step"]),
            ("announce_discofox", ["discofox", "disco fox"]),
            ("announce_salsa", ["salsa"]),
            ("announce_bachata", ["bachata"]),
            ("announce_west_coast_swing", ["west coast swing", "westcoastswing", "wcs"])
        ]
        
        // Match whole words/phrases and prefer the longest match. Plain
        // substring checks made "salsa" hit the "sa" alias of Samba, and
        // "viennese waltz" hit the plain "waltz" entry.
        var bestMatch: (file: String, keywordLength: Int)?
        for def in danceDefs {
            for keyword in def.keywords where containsPhrase(clean, keyword) {
                if keyword.count > (bestMatch?.keywordLength ?? 0) {
                    bestMatch = (def.file, keyword.count)
                }
            }
        }
        if let bestMatch, let url = findAudioURL(named: bestMatch.file) {
            urls.append(url)
        }
        
        // 2. Detect "Heat"
        if clean.contains("heat") {
            if let url = findAudioURL(named: "announce_heat") {
                urls.append(url)
            }
        }
        
        // 3. Detect Number 1 - 8
        for num in 1...8 {
            if clean.contains(" \(num)") || clean.contains("heat \(num)") || clean.contains("heat\(num)") || clean.hasSuffix("\(num)") {
                if let url = findAudioURL(named: "announce_num_\(num)") {
                    urls.append(url)
                }
                break
            }
        }
        
        return urls
    }
    
    /// Whole-word / whole-phrase match so short aliases ("sa", "sb") never
    /// match inside another dance name.
    private func containsPhrase(_ text: String, _ phrase: String) -> Bool {
        let textTokens = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let phraseTokens = phrase.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard !phraseTokens.isEmpty, phraseTokens.count <= textTokens.count else { return false }
        
        for start in 0...(textTokens.count - phraseTokens.count) {
            let slice = textTokens[start..<(start + phraseTokens.count)]
            if Array(slice) == phraseTokens {
                return true
            }
        }
        return false
    }
    
    private func findAudioURL(named filename: String) -> URL? {
        if let url = Bundle.main.url(forResource: filename, withExtension: "mp3") {
            return url
        }
        if let url = Bundle.main.url(forResource: filename, withExtension: "mp3", subdirectory: "Resources/Audio/Announcements") {
            return url
        }
        return nil
    }
}

#if DEBUG
extension AnnouncementService {
    /// Debug-only: file names the resolver would play for a given text.
    func debugAnnouncementFiles(for text: String) -> [String] {
        resolveAnnouncementSequence(for: text).map(\.lastPathComponent)
    }
}
#endif
