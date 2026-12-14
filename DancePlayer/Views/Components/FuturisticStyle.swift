//
//  FuturisticStyle.swift
//  DancePlayer
//
//  Central design system: Liquid Glass surfaces, neon accent glow and a
//  glass segmented control. Every screen takes its look from here, so the
//  whole app can be re-themed in one place.
//

import SwiftUI

// MARK: - Background

/// Deep navy backdrop with a soft glow in the current dance colour. The glass
/// surfaces on top need something colourful to refract, otherwise they look flat.
struct FuturisticBackground: View {
    var accent: Color = .blue
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.02, green: 0.03, blue: 0.08), Color(red: 0.05, green: 0.04, blue: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [accent.opacity(0.30), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 520
            )
            RadialGradient(
                colors: [Color.purple.opacity(0.16), .clear],
                center: .bottomLeading,
                startRadius: 0,
                endRadius: 480
            )
        }
        .animation(.easeInOut(duration: 0.8), value: accent)
        .ignoresSafeArea()
    }
}

// MARK: - Card

/// Liquid Glass card with a hairline light edge. Replaces the flat grey boxes.
struct FuturisticCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    
    func body(content: Content) -> some View {
        content
            .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.02)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            )
    }
}

extension View {
    /// Shared surface for every module card in the app.
    func playerDetailBubble(cornerRadius: CGFloat = 20) -> some View {
        modifier(FuturisticCardModifier(cornerRadius: cornerRadius))
    }
    
    func playerModuleHeader(fontScale: CGFloat = 1.0) -> some View {
        self
            .font(.system(size: 12 * fontScale, weight: .semibold, design: .rounded))
            .tracking(0.8)
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

// MARK: - Button

/// Glass capsule button. When active or prominent it is tinted and glows in
/// the accent colour. Callers supply label and size.
struct GlowButtonStyle: ButtonStyle {
    var tint: Color
    var isActive: Bool = false
    var prominent: Bool = false
    
    func makeBody(configuration: Configuration) -> some View {
        let lit = isActive || prominent
        
        configuration.label
            .foregroundStyle(lit ? Color.white : Color.white.opacity(0.85))
            .glassEffect(
                lit
                    ? .regular.tint(tint.opacity(prominent ? 0.7 : 0.45)).interactive()
                    : .regular.interactive(),
                in: .capsule
            )
            .shadow(color: lit ? tint.opacity(0.5) : .clear, radius: 9)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Segmented control

/// Glass segmented control with a glowing, sliding selection pill.
struct GlassSegmentedPicker<Value: Hashable, Content: View>: View {
    @Binding var selection: Value
    let options: [Value]
    var tint: Color
    var isOptionDisabled: (Value) -> Bool = { _ in false }
    @ViewBuilder var content: (Value, Bool) -> Content
    
    @Namespace private var pillNamespace
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selection = option
                    }
                } label: {
                    content(option, isSelected)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isOptionDisabled(option))
                .background {
                    if isSelected {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint, tint.opacity(0.65)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .shadow(color: tint.opacity(0.6), radius: 8)
                            .matchedGeometryEffect(id: "pill", in: pillNamespace)
                    }
                }
            }
        }
        .padding(3)
        .glassEffect(.regular, in: .capsule)
    }
}
