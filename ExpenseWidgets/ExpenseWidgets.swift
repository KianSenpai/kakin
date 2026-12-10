//
//  ExpenseWidgets.swift
//  ExpenseWidgets
//

import SwiftUI
import WidgetKit

struct SpendEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SpendProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpendEntry {
        SpendEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SpendEntry) -> Void) {
        completion(SpendEntry(date: .now, snapshot: context.isPreview ? .sample : WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SpendEntry>) -> Void) {
        let entry = SpendEntry(date: .now, snapshot: WidgetSnapshot.load())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

extension WidgetSnapshot {
    static var sample: WidgetSnapshot {
        let today = Calendar.current.startOfDay(for: .now)
        let values = [12, 40, 8, 65, 22, 0, 30, 18, 52, 9, 27, 44, 15, 33]
        let days = values.enumerated().map { index, value in
            Day(date: Calendar.current.date(byAdding: .day, value: index - 13, to: today) ?? today, minor: value * 1000)
        }
        return WidgetSnapshot(
            updated: .now, currency: "OMR", monthStart: today,
            spentMinor: 428_500, previousMinor: 512_000, receivedMinor: 900_000, todayMinor: 33_000,
            days: days,
            categories: [
                .init(name: "Groceries", symbol: "cart.fill", colorHex: "22C55E", minor: 142_000),
                .init(name: "Dining", symbol: "fork.knife", colorHex: "FF6B2C", minor: 96_500),
                .init(name: "Transport", symbol: "car.fill", colorHex: "2F7BFF", minor: 64_000),
                .init(name: "Fun", symbol: "gamecontroller.fill", colorHex: "FF3D8B", minor: 41_000),
            ],
            recent: [
                .init(id: "1", title: "Lulu Hypermarket", symbol: "cart.fill", colorHex: "22C55E", minor: 18_250, isCredit: false, date: .now),
                .init(id: "2", title: "Salary", symbol: "banknote.fill", colorHex: "FFC400", minor: 900_000, isCredit: true, date: .now),
                .init(id: "3", title: "Shell", symbol: "car.fill", colorHex: "2F7BFF", minor: 6_400, isCredit: false, date: .now),
                .init(id: "4", title: "Talabat", symbol: "fork.knife", colorHex: "FF6B2C", minor: 4_900, isCredit: false, date: .now),
            ]
        )
    }
}

extension Color {
    init(widgetHex hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0x888888
        self.init(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

private let brand = Color(widgetHex: "2B44FF")
private let mint = Color(widgetHex: "3DEB9B")
private let pink = Color(widgetHex: "FF3D8B")

struct Amount: View {
    let minor: Int
    var size: CGFloat
    var body: some View {
        let parts = WidgetMoney.parts(minor)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(parts.whole).font(.system(size: size, weight: .heavy, design: .rounded))
            Text(parts.fraction).font(.system(size: size * 0.5, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

struct ChangePill: View {
    let change: Double?
    var body: some View {
        if let change {
            let down = change <= 0
            Label(String(format: "%.0f%%", abs(change) * 100), systemImage: down ? "arrow.down.right" : "arrow.up.right")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(down ? mint : pink, in: Capsule())
        }
    }
}

struct Header: View {
    let snapshot: WidgetSnapshot
    var size: CGFloat = 30
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.monthStart, format: .dateTime.month(.wide))
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            Amount(minor: snapshot.spentMinor, size: size)
            HStack(spacing: 6) {
                ChangePill(change: snapshot.change)
                Text("vs last month").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
    }
}

struct CategoryBars: View {
    let categories: [WidgetSnapshot.Category]
    var count: Int
    var spacing: CGFloat = 7
    var body: some View {
        let items = Array(categories.prefix(count))
        let top = max(items.map(\.minor).max() ?? 1, 1)
        VStack(spacing: spacing) {
            ForEach(items) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Color(widgetHex: item.colorHex), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(item.name).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(WidgetMoney.plain(item.minor)).font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
                        }
                        GeometryReader { proxy in
                            Capsule().fill(Color(widgetHex: item.colorHex))
                                .frame(width: max(4, proxy.size.width * CGFloat(item.minor) / CGFloat(top)))
                        }
                        .frame(height: 4)
                    }
                }
            }
        }
    }
}

struct DayBars: View {
    let days: [WidgetSnapshot.Day]
    var body: some View {
        let top = max(days.map(\.minor).max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                RoundedRectangle(cornerRadius: 3)
                    .fill(index == days.count - 1 ? brand : brand.opacity(0.35))
                    .frame(height: max(4, 54 * CGFloat(day.minor) / CGFloat(top)))
            }
        }
        .frame(height: 54, alignment: .bottom)
    }
}

struct RecentRow: View {
    let item: WidgetSnapshot.Transaction
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color(widgetHex: item.colorHex), in: Circle())
            Text(item.title).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
            Spacer(minLength: 4)
            Text((item.isCredit ? "+" : "-") + WidgetMoney.plain(item.minor))
                .font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(item.isCredit ? Color(widgetHex: "12A150") : .primary)
        }
    }
}

struct EmptyState: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "flame.fill").font(.title2).foregroundStyle(pink)
            Text("No spending yet").font(.system(.subheadline, design: .rounded, weight: .heavy))
            Text("Open Kakin to get started").font(.caption2).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

struct SpendWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SpendEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemMedium: medium(snapshot)
                case .systemLarge: large(snapshot)
                default: small(snapshot)
                }
            } else {
                EmptyState()
            }
        }
        .containerBackground(for: .widget) { Color("WidgetBackground") }
    }

    private func small(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Header(snapshot: s, size: 28)
            Spacer(minLength: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text("Today").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                Text(WidgetMoney.plain(s.todayMinor)).font(.system(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func medium(_ s: WidgetSnapshot) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading) {
                Header(snapshot: s, size: 30)
                Spacer(minLength: 0)
                DayBars(days: Array(s.days.suffix(10))).frame(height: 30).clipped()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CategoryBars(categories: s.categories, count: 3)
                .frame(maxWidth: .infinity)
        }
    }

    private func large(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Header(snapshot: s, size: 40)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Today").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                    Text(WidgetMoney.plain(s.todayMinor)).font(.system(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
                }
            }
            DayBars(days: s.days)
            CategoryBars(categories: s.categories, count: 3)
            Divider()
            VStack(spacing: 8) {
                ForEach(s.recent.prefix(3)) { RecentRow(item: $0) }
            }
            Spacer(minLength: 0)
        }
    }
}

struct SpendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SpendWidget", provider: SpendProvider()) { entry in
            SpendWidgetView(entry: entry)
        }
        .configurationDisplayName("Spending")
        .description("This month's spending, categories and latest transactions.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct ExpenseWidgetBundle: WidgetBundle {
    var body: some Widget {
        SpendWidget()
        BudgetWidget()
    }
}
