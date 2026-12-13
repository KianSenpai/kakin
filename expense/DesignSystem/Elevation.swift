//  Elevation.swift
//  expense

import SwiftUI

enum Elevation {
    case flat
    case raised
    case floating

    fileprivate var radius: CGFloat {
        switch self {
        case .flat: 0
        case .raised: 12
        case .floating: 20
        }
    }

    fileprivate var offset: CGFloat {
        switch self {
        case .flat: 0
        case .raised: 4
        case .floating: 8
        }
    }
}

private struct ElevationModifier: ViewModifier {
    let level: Elevation
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shadowAlpha = scheme == .dark ? 0.0 : 0.08
        content
            .shadow(color: .black.opacity(level == .flat ? 0 : shadowAlpha), radius: level.radius, y: level.offset)
            .overlay {
                if level != .flat, scheme == .dark || reduceTransparency {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(AppColor.hairline, lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// Elevation for new surfaces; `softShadow` stays for the card.
    func elevation(_ level: Elevation, radius: CGFloat = Radius.card) -> some View {
        modifier(ElevationModifier(level: level, radius: radius))
    }

    /// Standard card surface.
    func appCard(padding: CGFloat = Spacing.lg, radius: CGFloat = Radius.card) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tileBackground(AppColor.surface, in: .rect(cornerRadius: radius, style: .continuous))
            .elevation(.raised, radius: radius)
    }
}
