//
//  MarqueeText.swift
//  DancePlayer
//
//  Single-line text that scrolls back and forth when it does not fit its
//  container — used by the compact Apple-Music-style player banner.
//

import SwiftUI

public struct MarqueeText: View {
    public let text: String
    public let font: Font
    public let color: Color
    public var speed: CGFloat = 28
    
    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @State private var isAnimating = false
    
    public init(text: String, font: Font, color: Color, speed: CGFloat = 28) {
        self.text = text
        self.font = font
        self.color = color
        self.speed = speed
    }
    
    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .background(
                        GeometryReader { textGeometry in
                            Color.clear
                                .onAppear {
                                    textWidth = textGeometry.size.width
                                    containerWidth = geometry.size.width
                                    startIfNeeded()
                                }
                                .onChange(of: textGeometry.size.width) { _, newValue in
                                    textWidth = newValue
                                    restart()
                                }
                        }
                    )
                    .offset(x: offset)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .onChange(of: geometry.size.width) { _, newValue in
                containerWidth = newValue
                restart()
            }
            .onChange(of: text) { _, _ in
                restart()
            }
        }
        .clipped()
    }
    
    private func startIfNeeded() {
        guard textWidth > 0, containerWidth > 0 else { return }
        
        let distance = textWidth - containerWidth
        guard distance > 2 else {
            offset = 0
            isAnimating = false
            return
        }
        guard !isAnimating else { return }
        
        isAnimating = true
        offset = 0
        let duration = max(1.6, Double(distance) / Double(speed))
        
        withAnimation(
            .linear(duration: duration)
            .delay(1.1)
            .repeatForever(autoreverses: true)
        ) {
            offset = -distance
        }
    }
    
    private func restart() {
        isAnimating = false
        withAnimation(.none) {
            offset = 0
        }
        DispatchQueue.main.async {
            startIfNeeded()
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 10) {
        MarqueeText(
            text: "Bizet: Carmen, WD 31, Act 1: Choeur des cigarieres",
            font: .system(size: 16, weight: .semibold),
            color: .white
        )
        .frame(width: 300, height: 20)
        
        MarqueeText(text: "Short", font: .system(size: 16), color: .white)
            .frame(width: 300, height: 20)
    }
    .padding()
    .background(Color.black)
}
