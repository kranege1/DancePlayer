//
//  AppLog.swift
//  DancePlayer
//
//  Release builds stay silent: diagnostic messages are compiled in only for
//  DEBUG so the App Store binary does not ship development logging.
//

import Foundation

nonisolated func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    print(message())
    #endif
}
