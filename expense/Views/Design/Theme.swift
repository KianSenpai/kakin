//  Theme.swift
//  expense

import SwiftUI
import UIKit

/// One brand colour, resolved per tab.
nonisolated enum BrandPage: Int {
    case overview, activity, plan, settings

    var light: UInt32 {
        switch self {
        case .overview: 0x8B2CF5
        case .activity: 0x2F6BFF
        case .plan: 0x0A9F5B
        case .settings: 0xFF4F3D
        }
    }

    var dark: UInt32 {
        switch self {
        case .overview: 0xB98BFF
        case .activity: 0x7FA6FF
        case .plan: 0x3DDC8E
        case .settings: 0xFF8A7A
        }
    }

    var deeper: UInt32 {
        switch self {
        case .overview: 0x5B12B8
        case .activity: 0x1743C7
        case .plan: 0x06683A
        case .settings: 0xC02A1B
        }
    }
}

private nonisolated struct BrandPageKey: EnvironmentKey {
    static let defaultValue = BrandPage.overview
}

extension EnvironmentValues {
    nonisolated var brandPage: BrandPage {
        get { self[BrandPageKey.self] }
        set { self[BrandPageKey.self] = newValue }
    }
}

nonisolated struct BrandStyle: ShapeStyle {
    var deep = false
    var deeper = false

    nonisolated func resolve(in environment: EnvironmentValues) -> Color {
        let page = environment.brandPage
        if deeper { return Color(uiColor: UIColor(rgb: page.deeper)) }
        if deep { return Color(uiColor: UIColor(rgb: page.light)) }
        return Color(uiColor: UIColor(rgb: environment.colorScheme == .dark ? page.dark : page.light))
    }
}

nonisolated struct BrandGradient: ShapeStyle {
    var start: UnitPoint
    var end: UnitPoint

    nonisolated func resolve(in environment: EnvironmentValues) -> LinearGradient {
        let page = environment.brandPage
        return LinearGradient(
            colors: [Color(uiColor: UIColor(rgb: page.light)), Color(uiColor: UIColor(rgb: page.deeper))],
            startPoint: start,
            endPoint: end
        )
    }
}

enum Theme {
    static let brand = BrandStyle()
    static let onBrand = Color.dynamic(light: 0xFFFFFF, dark: 0x101114)
    static let brandDeep = BrandStyle(deep: true)
    static let brandDeeper = BrandStyle(deeper: true)
    static let surface = Color.dynamic(light: 0xFFFFFF, dark: 0x1C1D20)
    static let accent = Color(rgb: 0xFFD60A)
    static let blue = Color(rgb: 0x3D7BFF)
    static let mint = Color(rgb: 0x3DEB9B)
    static let pale = Color(rgb: 0xD3DAE5)
    static let radius = Radius.card
    static let accentText = Color.dynamic(light: 0xD91E36, dark: 0xFF5D73)

    static let background = AppColor.canvas
    static let drawer = AppColor.sheet
    static let tile = AppColor.surface
    static let fill = AppColor.fill
    static let pink = Color(rgb: 0xFF3D8B)
    static let rose = Color(rgb: 0xE0599B)
    static let positiveDeep = Color(rgb: 0x00B86B)
    static let bubbleInk = Color(rgb: 0x2B2536)
    static let bubbleStroke = Color(rgb: 0xB6AED6)
    static let bubbleMuted = Color(rgb: 0x9A93B5)
    static let vibeCalm = Color(rgb: 0x16A34A)
    static let vibeAlert = Color(rgb: 0xD97706)
    static let vibeDanger = Color(rgb: 0xEA580C)
    static let vibeLifeSupport = Color(rgb: 0xE11D48)
    static let orange = Color(rgb: 0xFF7A1A)
    static let ink = AppColor.ink
    static let muted = AppColor.inkMuted
    static let positive = AppColor.positive
    static let hairline = AppColor.hairline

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

extension EnvironmentValues {
    @Entry var inDrawer = false
}

struct ThemedList: ViewModifier {
    @Environment(\.inDrawer) private var inDrawer
    @Environment(\.drawerFull) private var full

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(inDrawer ? (full ? Theme.drawer : Color.clear) : Theme.background)
    }
}

extension View {
    func themedList() -> some View { modifier(ThemedList()) }
}

struct ShrinkToFit<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var natural: CGSize = .zero
    @State private var available: CGFloat = 0

    private var scale: CGFloat {
        natural.width > 0 && available > 0 ? min(1, available / natural.width) : 1
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: natural.height * scale)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            .overlay {
                content
                    .fixedSize()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
                    .scaleEffect(scale)
            }
    }
}

struct MoneyHero: View {
    let text: String
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight

    init(text: String, size: CGFloat = 56, weight: Font.Weight = .light) {
        self.text = text
        self.weight = weight
        _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle)
    }

    var body: some View {
        let split = Self.split(text)
        let small = Font.system(size: size * 0.5, weight: weight, design: .rounded)
        let large = Font.system(size: size, weight: weight, design: .rounded)
        Text("\(Text(split.prefix).font(small))\(Text(split.whole).font(large))\(Text(split.fraction).font(small))")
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

    @Namespace private var indicator
    @Environment(\.motion) private var motion

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    motion.perform(Motion.snappy) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(selected ? Color.black : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: TouchTarget.minimum)
                        .background {
                            if selected {
                                Capsule().fill(Theme.mint)
                                    .matchedGeometryEffect(id: "pill", in: indicator)
                            } else {
                                Capsule().fill(Theme.tile)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.pressable)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .selectionHaptic(selection)
    }
}

extension View {
    func softShadow(radius: CGFloat = 18, y: CGFloat = 8) -> some View {
        shadow(color: .black.opacity(0.10), radius: radius, x: 0, y: y)
    }
}
