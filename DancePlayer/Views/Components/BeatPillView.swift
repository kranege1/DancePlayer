//
//  BeatPillView.swift
//  DancePlayer
//
//  Created for DancePlayer (Apple Multiplatform).
//  Dynamic rhythmic beat counting pills with monospaced digits and smooth visual feedback.
//

import SwiftUI

public struct BeatPillView: View {
    public let tokens: [String]
    public let beatLengths: [Double]
    public let activeIndex: Int
    public let focusIndices: Set<Int>
    public let accentColor: Color
    public var isLarge: Bool = false
    
    public init(
        tokens: [String],
        beatLengths: [Double] = [],
        activeIndex: Int,
        focusIndices: Set<Int> = [],
        accentColor: Color = Color.orange,
        isLarge: Bool = false
    ) {
        self.tokens = tokens
        self.beatLengths = beatLengths.isEmpty ? Array(repeating: 1.0, count: tokens.count) : beatLengths
        self.activeIndex = activeIndex
        self.focusIndices = focusIndices
        self.accentColor = accentColor
        self.isLarge = isLarge
    }
    
    public var body: some View {
        HStack(spacing: isLarge ? 10 : 6) {
            ForEach(0..<tokens.count, id: \.self) { index in
                let isActive = (index == activeIndex)
                let isFocus = focusIndices.contains(index)
                let length = index < beatLengths.count ? beatLengths[index] : 1.0
                let lengthInfo = formatBeatLength(length)
                let badgeColor = colorForBeatLength(length, isActive: isActive)
                
                VStack(spacing: 3) {
                    Text(tokens[index])
                        .font(.system(
                            size: isLarge ? (isFocus ? 28 : 24) : (isFocus ? 16 : 14),
                            weight: isActive ? .black : (isFocus ? .heavy : .semibold),
                            design: .rounded
                        ))
                        .foregroundColor(
                            isActive
                            ? .white
                            : (isFocus ? accentColor.opacity(0.95) : Color.white.opacity(0.85))
                        )
                    
                    // Beat Length Diagram directly below the number
                    HStack(spacing: 2) {
                        // Mini duration bar indicator
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(badgeColor)
                            .frame(
                                width: max(6, CGFloat(min(2.0, length) / 1.0) * (isLarge ? 16 : 12)),
                                height: isLarge ? 3 : 2.5
                            )
                        
                        Text(lengthInfo)
                            .font(.system(size: isLarge ? 10 : 8.5, weight: .bold, design: .rounded))
                            .foregroundColor(badgeColor)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule()
                            .fill(badgeColor.opacity(isActive ? 0.28 : 0.14))
                    )
                    
                    // Subtle focus dot below WDSF primary accent beats
                    if isFocus {
                        Circle()
                            .fill(isActive ? Color.white : accentColor)
                            .frame(width: isLarge ? 4 : 3, height: isLarge ? 4 : 3)
                    } else {
                        Spacer()
                            .frame(height: isLarge ? 4 : 3)
                    }
                }
                .padding(.horizontal, isLarge ? 8 : 4)
                .padding(.vertical, isLarge ? 6 : 4)
                .frame(minWidth: isLarge ? 62 : 42, minHeight: isLarge ? 58 : 42)
                .background {
                    let radius: CGFloat = isLarge ? 14 : 9
                    if isActive {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(accentColor)
                            .shadow(color: accentColor.opacity(0.65), radius: isLarge ? 10 : 5)
                    } else {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(isFocus ? accentColor.opacity(0.14) : Color.white.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: radius, style: .continuous)
                                    .stroke(isFocus ? accentColor.opacity(0.55) : Color.white.opacity(0.08), lineWidth: isFocus ? 1.5 : 0.75)
                            )
                    }
                }
                .scaleEffect(isActive ? (isLarge ? 1.06 : 1.04) : (isFocus ? 1.02 : 1.0))
                .animation(.easeOut(duration: 0.08), value: activeIndex)
            }
        }
    }
    
    private func formatBeatLength(_ length: Double) -> String {
        if abs(length - 0.75) < 0.05 { return "3/4" }
        if abs(length - 0.5) < 0.05 { return "1/2" }
        if abs(length - 0.25) < 0.05 { return "1/4" }
        if abs(length - 1.0) < 0.05 { return "1" }
        if abs(length - 1.5) < 0.05 { return "1½" }
        if abs(length - 2.0) < 0.05 { return "2" }
        if length.truncatingRemainder(dividingBy: 1.0) == 0 {
            return "\(Int(length))"
        }
        return String(format: "%.1f", length)
    }
    
    private func colorForBeatLength(_ length: Double, isActive: Bool) -> Color {
        if isActive {
            return .white
        }
        if abs(length - 0.75) < 0.05 {
            // 3/4 beat: Gold / Amber
            return Color(red: 1.0, green: 0.78, blue: 0.2)
        } else if abs(length - 0.5) < 0.05 {
            // 1/2 beat: Cyan / Sky Blue
            return Color(red: 0.25, green: 0.85, blue: 1.0)
        } else if abs(length - 0.25) < 0.05 {
            // 1/4 beat: Neon Green / Mint
            return Color(red: 0.35, green: 0.95, blue: 0.6)
        } else if abs(length - 2.0) < 0.05 {
            // 2 beats (Slow): Warm Coral / Orange
            return Color(red: 1.0, green: 0.5, blue: 0.3)
        } else {
            // 1 beat: Electric Blue / Crisp White
            return Color(red: 0.85, green: 0.9, blue: 1.0)
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        BeatPillView(tokens: ["2", "3", "4", "&", "1"], activeIndex: 4, accentColor: .red)
        BeatPillView(tokens: ["1", "a", "2", "3", "a", "4"], activeIndex: 0, accentColor: .orange)
        BeatPillView(tokens: ["1", "2", "3"], activeIndex: 1, accentColor: .blue, isLarge: true)
    }
    .padding()
    .background(Color.black)
}
