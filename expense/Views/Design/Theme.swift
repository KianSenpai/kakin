//
//  Theme.swift
//  expense
//

import SwiftUI
import UIKit

enum Theme {
    static let brand = Color.dynamic(light: 0x2B44FF, dark: 0x7B8CFF)
    static let brandDeep = Color(rgb: 0x2B44FF)
    static let brandDeeper = Color(rgb: 0x1A2FB8)
    static let surface = Color.dynamic(light: 0xFFFFFF, dark: 0x1C1D20)
    /// Fills only; text always black.
    static let accent = Color(rgb: 0xFFD60A)
    static let blue = Color(rgb: 0x3D7BFF)
    static let mint = Color(rgb: 0x3DEB9B)
    static let pale = Color(rgb: 0xD3DAE5)
    static let radius: CGFloat = 28
    static let accentText = Color.dynamic(light: 0xD91E36, dark: 0xFF5D73)

    static let background = Color.dynamic(light: 0xF1F2F8, dark: 0x000000)
    static let drawer = Color.dynamic(light: 0xF6F5F2, dark: 0x141416)
    static let tile = Color.dynamic(light: 0xFFFFFF, dark: 0x1C1D21)
    static let fill = Color.dynamic(light: 0xE9EBF4, dark: 0x2A2B31)
    static let pink = Color(rgb: 0xFF3D8B)
    static let orange = Color(rgb: 0xFF7A1A)
    static let violet = Color(rgb: 0x8A5CFF)
    static let ink = Color.dynamic(light: 0x000000, dark: 0xFFFFFF)
    static let muted = Color.dynamic(light: 0x5C5C61, dark: 0x9A9AA0)
    static let positive = Color.dynamic(light: 0x008A52, dark: 0x2EE59D)
    static let hairline = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.2)

    static let art: [UInt32] = [0x3D7BFF, 0xFF3D8B, 0xFFD60A, 0x3DEB9B, 0xFF7A1A, 0x8A5CFF]

    static func chart(_ index: Int) -> Color {
        let color = Color(rgb: art[index % art.count])
        return index < art.count ? color : color.opacity(0.55)
    }

    static func onChart(_ index: Int) -> Color {
        Color(rgb: art[index % art.count]).isLight ? .black : .white
    }

    static func figure(_ style: Font.TextStyle = .largeTitle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .default, weight: weight)
    }
}

nonisolated enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appAppearance"

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    nonisolated static func dynamic(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(rgb: dark, alpha: darkAlpha)
                : UIColor(rgb: light, alpha: lightAlpha)
        })
    }

    init(rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }

    var isLight: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: nil)
        return (0.299 * r + 0.587 * g + 0.114 * b) > 0.58
    }
}

extension UIColor {
    nonisolated convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

struct ThemedList: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(Theme.background)
    }
}

extension View {
    func themedList() -> some View { modifier(ThemedList()) }
}

struct MoneyHero: View {
    let text: String
    var size: CGFloat = 56
    var weight: Font.Weight = .light

    var body: some View {
        let split = Self.split(text)
        (Text(split.prefix).font(.system(size: size * 0.5, weight: weight, design: .rounded))
            + Text(split.whole).font(.system(size: size, weight: weight, design: .rounded))
            + Text(split.fraction).font(.system(size: size * 0.5, weight: weight, design: .rounded)))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private static func split(_ text: String) -> (prefix: String, whole: String, fraction: String) {
        guard let start = text.firstIndex(where: \.isNumber) else { return ("", text, "") }
        let prefix = String(text[..<start])
        let rest = text[start...]
        if let dot = rest.lastIndex(where: { $0 == "." || $0 == "," }), rest.distance(from: dot, to: rest.endIndex) <= 4 {
            return (prefix, String(rest[..<dot]), String(rest[dot...]))
        }
        return (prefix, String(rest), "")
    }
}

struct PillPicker<Value: Hashable>: View {
    let options: [(title: String, value: Value)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 8) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(selected ? Color.black : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Theme.mint : Theme.tile, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

extension View {
    func softShadow(radius: CGFloat = 18, y: CGFloat = 8) -> some View {
        shadow(color: .black.opacity(0.10), radius: radius, x: 0, y: y)
    }
}
