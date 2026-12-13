//  Components.swift
//  expense

import SwiftUI

extension Color {
    nonisolated init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension SpendCategory {
    var popHex: String {
        let pop = ["E2733D": "FF6B2C", "5E9E4A": "22C55E", "E0A526": "FFC400", "6A5ACD": "00BFA6", "3A86C8": "2F7BFF",
                   "C2497F": "FF3D8B", "D64545": "FF3B4E", "8C6BC0": "A3E635", "5F7480": "00C2E0"]
        return pop[colorHex.uppercased()] ?? colorHex
    }

    var color: Color { Color(hex: popHex) }
}

enum GlyphShape {
    case circle, rounded
}

struct GlyphTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 40
    var shape: GlyphShape = .circle
    var filled: Color? = nil
    var brandFill = false
    var brandGlyph = false

    var body: some View {
        let fill = brandFill ? AnyShapeStyle(Theme.brandDeep) : AnyShapeStyle(filled ?? tint)
        let glyph = brandGlyph ? AnyShapeStyle(Theme.brand)
            : (filled != nil || brandFill ? AnyShapeStyle(tint) : AnyShapeStyle(tint.isLight ? Color.black : Color.white))
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(glyph)
            .frame(width: size, height: size)
            .background {
                switch shape {
                case .circle: Circle().fill(fill)
                case .rounded: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(fill)
                }
            }
            .accessibilityHidden(true)
    }
}

struct CategoryGlyph: View {
    let category: SpendCategory?
    var size: CGFloat = 40
    var shape: GlyphShape = .circle
    var filled: Color? = nil

    var body: some View {
        GlyphTile(
            symbol: category?.symbol ?? "questionmark",
            tint: category?.color ?? Theme.muted,
            size: size,
            shape: shape,
            filled: filled
        )
    }
}

struct EntryGlyph: View {
    let entry: LedgerEntry
    var size: CGFloat = 40
    var filled: Color? = nil

    var body: some View {
        if entry.kind == .credit {
            GlyphTile(symbol: "arrow.down.left", tint: filled == nil ? Theme.positiveDeep : Theme.positive, size: size, filled: filled)
        } else if entry.kind == .transfer {
            GlyphTile(symbol: "arrow.left.arrow.right", tint: .white, size: size, filled: filled, brandFill: filled == nil, brandGlyph: filled != nil)
        } else {
            CategoryGlyph(category: entry.category, size: size, filled: filled)
        }
    }
}

struct CategoryChip: View {
    let category: SpendCategory?

    var body: some View {
        if let category {
            HStack(spacing: Spacing.xs) {
                Circle().fill(category.color).frame(width: 8, height: 8)
                Text(category.name).foregroundStyle(Theme.ink)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(Theme.fill, in: .capsule)
            .accessibilityElement(children: .combine)
        } else {
            Label("Categorize", systemImage: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .overlay(Capsule().strokeBorder(Theme.accentText, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
        }
    }
}

struct CategoryMenu: View {
    @Bindable var merchant: Merchant
    let categories: [SpendCategory]

    var body: some View {
        Menu {
            Picker("Category", selection: $merchant.category) {
                ForEach(categories) { category in
                    Label(category.name, systemImage: category.symbol).tag(Optional(category))
                }
                Divider()
                Text("None").tag(SpendCategory?.none)
            }
        } label: {
            CategoryChip(category: merchant.category)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Category for \(merchant.displayName)")
        .accessibilityValue(merchant.category?.name ?? "None")
    }
}

struct EntryRow: View {
    let entry: LedgerEntry
    var showsDate = false

    var body: some View {
        HStack(spacing: Spacing.md) {
            EntryGlyph(entry: entry)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: Spacing.xxs) {
                Text(entry.signedAmountText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(entry.kind == .credit ? Theme.positive : Theme.ink)
                if entry.isForeign {
                    Text(entry.homeAmountText ?? "No rate")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let time = showsDate
            ? entry.date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
            : entry.date.formatted(date: .omitted, time: .shortened)
        let account = entry.account?.displayName ?? "Unknown account"
        return "\(account) · \(time)"
    }
}

struct SummaryCard<Content: View, Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.title3.weight(.regular))
                    .foregroundStyle(Theme.ink)
                Spacer()
                accessory
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
        .softShadow(radius: 14, y: 6)
    }
}

struct BarSlice: Identifiable {
    let id: String
    let valueMinor: Int
    let color: Color
}

struct SegmentBar: View {
    let slices: [BarSlice]
    var height: CGFloat = 14

    var body: some View {
        let total = max(slices.reduce(0) { $0 + $1.valueMinor }, 1)
        GeometryReader { proxy in
            let gap: CGFloat = 3
            let available = proxy.size.width - gap * CGFloat(max(slices.count - 1, 0))
            HStack(spacing: gap) {
                ForEach(slices) { slice in
                    Capsule()
                        .fill(slice.color)
                        .frame(width: max(available * CGFloat(slice.valueMinor) / CGFloat(total), 6))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Fills the proposed width by a fraction.
private struct FractionLayout: Layout {
    var fraction: Double
    var minWidth: CGFloat

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = min(max(bounds.width * min(max(fraction, 0), 1), minWidth), bounds.width)
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: bounds.height))
    }
}

struct FractionBar: View {
    let fraction: Double
    var fill: Color
    var track: Color = Theme.ink.opacity(0.1)
    var height: CGFloat = 8
    var minFill: CGFloat = 0

    var body: some View {
        Capsule().fill(track)
            .frame(height: height)
            .overlay(alignment: .leading) {
                FractionLayout(fraction: fraction, minWidth: minFill) {
                    Capsule().fill(fill)
                }
            }
            .motion(Motion.smooth, value: fraction)
    }
}

struct HairlineDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}
