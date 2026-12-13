//  Tokens.swift
//  expense

import SwiftUI

/// 4-pt spacing grid.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let huge: CGFloat = 40
    static let jumbo: CGFloat = 56
    static let hero: CGFloat = 64
    static let banner: CGFloat = 96
    static let dock: CGFloat = 112
}

enum Radius {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let card: CGFloat = 28
    static let sheet: CGFloat = 40
}

extension View {
    /// Fills with a continuous rounded rectangle.
    func continuousBackground<S: ShapeStyle>(_ style: S, radius: CGFloat = Radius.card) -> some View {
        background(style, in: .rect(cornerRadius: radius, style: .continuous))
    }
}

/// Symbol roles: one weight per context.
enum IconRole {
    case control
    case inline
    case glyph

    var font: Font {
        switch self {
        case .control: .body.weight(.semibold)
        case .inline: .subheadline.weight(.medium)
        case .glyph: .title3.weight(.semibold)
        }
    }
}

extension Image {
    func iconRole(_ role: IconRole) -> some View {
        font(role.font).symbolRenderingMode(.monochrome)
    }
}

enum TouchTarget {
    static let minimum: CGFloat = 44
}
