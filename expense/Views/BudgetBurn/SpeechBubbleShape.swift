//  SpeechBubbleShape.swift
//  expense

import SwiftUI

// Rounded body with a curved tail below. Tail base is 50 pt, tip 24 pt below the body.
nonisolated struct SpeechBubbleShape: Shape {
    static let tailHeight: CGFloat = 24
    static let tailBase: CGFloat = 50
    static let radius: CGFloat = 28

    // Tip position as a fraction of width.
    var tipFraction: CGFloat = 0.78

    var animatableData: CGFloat {
        get { tipFraction }
        set { tipFraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(rect.height - Self.tailHeight, 0))
        let r = min(Self.radius, body.height / 2, body.width / 2)
        let tipX = rect.minX + rect.width * tipFraction
        let half = Self.tailBase / 2
        let left = max(tipX - half - 9, body.minX + r)
        let right = min(left + Self.tailBase, body.maxX - r)

        var p = Path()
        p.move(to: CGPoint(x: body.minX + r, y: body.minY))
        p.addLine(to: CGPoint(x: body.maxX - r, y: body.minY))
        p.addArc(center: CGPoint(x: body.maxX - r, y: body.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        p.addLine(to: CGPoint(x: body.maxX, y: body.maxY - r))
        p.addArc(center: CGPoint(x: body.maxX - r, y: body.maxY - r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: right, y: body.maxY))
        p.addQuadCurve(to: CGPoint(x: tipX, y: rect.maxY), control: CGPoint(x: right - 4, y: body.maxY + Self.tailHeight * 0.7))
        p.addQuadCurve(to: CGPoint(x: left, y: body.maxY), control: CGPoint(x: left + 2, y: body.maxY + Self.tailHeight * 0.5))
        p.addLine(to: CGPoint(x: body.minX + r, y: body.maxY))
        p.addArc(center: CGPoint(x: body.minX + r, y: body.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: body.minX, y: body.minY + r))
        p.addArc(center: CGPoint(x: body.minX + r, y: body.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

#Preview("Bubble 3 and 8 lines") {
    VStack(spacing: 24) {
        Text("three lines of text sit here comfortably inside the bubble body ok")
            .font(.subheadline).foregroundStyle(Theme.bubbleInk)
            .padding(.horizontal, Spacing.xl).padding(.vertical, Spacing.lg).padding(.bottom, SpeechBubbleShape.tailHeight)
            .background(SpeechBubbleShape().fill(.white))
            .overlay(SpeechBubbleShape().stroke(Theme.bubbleStroke, lineWidth: 3))
        Text(String(repeating: "eight lines of roast text ", count: 14))
            .font(.subheadline).foregroundStyle(Theme.bubbleInk)
            .padding(.horizontal, Spacing.xl).padding(.vertical, Spacing.lg).padding(.bottom, SpeechBubbleShape.tailHeight)
            .background(SpeechBubbleShape().fill(.white))
            .overlay(SpeechBubbleShape().stroke(Theme.bubbleStroke, lineWidth: 3))
    }
    .padding()
    .background(Color.gray.opacity(0.2))
}
