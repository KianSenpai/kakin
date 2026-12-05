//
//  Components.swift
//  expense
//

import SwiftUI

extension Color {
    init(hex: String) {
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
        let pop = ["E2733D": "FF6B2C", "5E9E4A": "22C55E", "E0A526": "FFC400", "6A5ACD": "7B5CFF", "3A86C8": "2F7BFF",
                   "C2497F": "FF3D8B", "D64545": "FF3B4E", "8C6BC0": "B45CFF", "5F7480": "5B6B8C"]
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

    var body: some View {
        let fill = filled ?? tint
        let glyph = filled != nil ? tint : (tint.isLight ? Color.black : Color.white)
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
            GlyphTile(symbol: "arrow.down.left", tint: filled == nil ? Color(rgb: 0x00B86B) : Theme.positive, size: size, filled: filled)
        } else if entry.kind == .transfer {
            GlyphTile(symbol: "arrow.left.arrow.right", tint: filled == nil ? Theme.brandDeep : Theme.brand, size: size, filled: filled)
        } else {
            CategoryGlyph(category: entry.category, size: size, filled: filled)
        }
    }
}

struct CategoryChip: View {
    let category: SpendCategory?

    var body: some View {
        if let category {
            HStack(spacing: 6) {
                Circle().fill(category.color).frame(width: 8, height: 8)
                Text(category.name).foregroundStyle(Theme.ink)
            }
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Theme.fill, in: .capsule)
            .accessibilityElement(children: .combine)
        } else {
            Label("Categorize", systemImage: "plus")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accentText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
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
        HStack(spacing: 14) {
            EntryGlyph(entry: entry)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(entry.signedAmountText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(entry.kind == .credit ? Theme.positive : Theme.ink)
                // Foreign amounts show OMR too.
                if entry.isForeign {
                    Text(entry.homeAmountText ?? "No rate")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(.vertical, 2)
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
        VStack(alignment: .leading, spacing: 14) {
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
        .background(Theme.tile, in: .rect(cornerRadius: Theme.radius, style: .continuous))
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

struct HairlineDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

struct ProgressRing: View {
    let progress: Double
    var track: Color = .white.opacity(0.22)
    var fill: Color = Theme.accent
    var text: Color = .white

    var body: some View {
        let value = min(max(progress, 0), 1)
        ZStack {
            Circle().stroke(track, lineWidth: 7)
            Circle()
                .trim(from: 0, to: value)
                .stroke(fill, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int((progress * 100).rounded()))%")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((progress * 100).rounded())) percent")
    }
}
