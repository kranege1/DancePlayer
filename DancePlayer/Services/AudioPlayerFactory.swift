//
//  AudioPlayerFactory.swift
//  DancePlayer
//
//  Creates and prepares AVAudioPlayers off the main thread. `prepareToPlay()`
//  activates the shared audio session, which iOS flags as a main-thread hang
//  risk when it happens during a tap or other UI work.
//

import Foundation
import AVFoundation

public enum AudioPlayerFactory {
    /// Creates an `AVAudioPlayer` and prepares it on a background queue.
    public static func preparedPlayer(contentsOf url: URL) async -> AVAudioPlayer? {
        await Task.detached(priority: .userInitiated) {
            guard let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
            player.prepareToPlay()
            return player
        }.value
    }
    
    /// Creates an `AVAudioPlayer` from in-memory audio data and prepares it off-main.
    public static func preparedPlayer(data: Data) async -> AVAudioPlayer? {
        await Task.detached(priority: .userInitiated) {
            guard let player = try? AVAudioPlayer(data: data) else { return nil }
            player.prepareToPlay()
            return player
        }.value
    }
}
