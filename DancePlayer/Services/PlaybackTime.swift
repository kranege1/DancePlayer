//
//  PlaybackTime.swift
//  DancePlayer
//
//  Single mm:ss formatter shared by the bucket browser, the library and the
//  mini player. Both views used to carry their own private copy.
//

import Foundation

/// Formats a playback time as `mm:ss`, clamped at zero.
func formatPlaybackTime(_ time: TimeInterval) -> String {
    let clamped = max(0, time)
    let minutes = Int(clamped) / 60
    let seconds = Int(clamped) % 60
    return String(format: "%02d:%02d", minutes, seconds)
}
