//
//  NowPlayingService.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  System Media Integration (MPNowPlayingInfoCenter and MPRemoteCommandCenter)
//  Ensures seamless background playback, Lock Screen controls, and AirPlay metadata.
//

import Foundation
import MediaPlayer

public final class NowPlayingService: @unchecked Sendable {
    public static let shared = NowPlayingService()
    
    private init() {
        setupRemoteCommands()
    }
    
    public func setupRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()
        
        // Play command
        commandCenter.playCommand.isEnabled = true
        commandCenter.playCommand.addTarget { _ in
            Task { @MainActor in
                AudioEngineService.shared.play()
            }
            return .success
        }
        
        // Pause command
        commandCenter.pauseCommand.isEnabled = true
        commandCenter.pauseCommand.addTarget { _ in
            Task { @MainActor in
                AudioEngineService.shared.pause()
            }
            return .success
        }
        
        // Toggle Play/Pause command
        commandCenter.togglePlayPauseCommand.isEnabled = true
        commandCenter.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in
                QueueController.shared.togglePlayPause()
            }
            return .success
        }
        
        // Next Track command
        commandCenter.nextTrackCommand.isEnabled = true
        commandCenter.nextTrackCommand.addTarget { _ in
            Task { @MainActor in
                QueueController.shared.next()
            }
            return .success
        }
        
        // Previous Track command
        commandCenter.previousTrackCommand.isEnabled = true
        commandCenter.previousTrackCommand.addTarget { _ in
            Task { @MainActor in
                QueueController.shared.previous()
            }
            return .success
        }
        
        // Change Playback Position
        commandCenter.changePlaybackPositionCommand.isEnabled = true
        commandCenter.changePlaybackPositionCommand.addTarget { event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in
                AudioEngineService.shared.seek(to: positionEvent.positionTime)
            }
            return .success
        }
    }
    
    public func updateNowPlaying(
        title: String,
        artist: String,
        danceType: DanceType,
        currentTime: TimeInterval,
        duration: TimeInterval,
        playbackRate: Float
    ) {
        var nowPlayingInfo = [String: Any]()
        
        nowPlayingInfo[MPMediaItemPropertyTitle] = title.isEmpty ? "Dance Track" : title
        nowPlayingInfo[MPMediaItemPropertyArtist] = artist.isEmpty ? danceType.rawValue : "\(danceType.rawValue) • \(artist)"
        nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = "DancePlayer • \(danceType.rawValue)"
        
        nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = max(0, duration)
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = playbackRate
        nowPlayingInfo[MPNowPlayingInfoPropertyDefaultPlaybackRate] = 1.0
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }
    
    public func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
