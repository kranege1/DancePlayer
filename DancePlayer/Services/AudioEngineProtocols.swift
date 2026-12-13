//
//  AudioEngineProtocols.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Core Audio protocols and playback states.
//

import Foundation

public enum PlaybackState: Sendable {
    case stopped
    case playing
    case paused
    case inBreak(remainingSec: TimeInterval)
}

public protocol AudioEngineServiceProtocol: AnyObject, Sendable {
    var playbackState: PlaybackState { get }
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }
    var playbackSpeed: Double { get }
    var pitchShift: Double { get }
    
    func loadTrack(from url: URL) async throws
    func play()
    func pause()
    func stop()
    func seek(to time: TimeInterval)
    func setSpeed(percentage: Double) // -30% to +30%
    func setPitch(semiTones: Double) // -6 to +6
}
