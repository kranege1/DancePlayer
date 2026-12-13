//
//  DanceBadgeView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Apple HIG compliant semantic dance badges with text abbreviations.
//

import SwiftUI

public struct DanceBadgeView: View {
    public let danceType: DanceType
    public var isCompact: Bool = false
    
    public init(danceType: DanceType, isCompact: Bool = false) {
        self.danceType = danceType
        self.isCompact = isCompact
    }
    
    public var body: some View {
        HStack(spacing: 4) {
            Text(danceType.abbreviation)
                .font(.system(size: isCompact ? 10 : 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            
            if !isCompact {
                Text(danceType.rawValue)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.95))
            }
        }
        .padding(.horizontal, isCompact ? 6 : 8)
        .padding(.vertical, isCompact ? 2 : 4)
        .background(danceType.accentColor)
        .cornerRadius(6)
        .accessibilityLabel("\(danceType.rawValue), \(danceType.abbreviation)")
    }
}

#Preview {
    HStack {
        DanceBadgeView(danceType: .waltz)
        DanceBadgeView(danceType: .chacha)
        DanceBadgeView(danceType: .samba, isCompact: true)
        DanceBadgeView(danceType: .pasoDoble)
    }
    .padding()
}
