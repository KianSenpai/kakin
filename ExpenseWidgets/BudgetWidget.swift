//
//  BudgetWidget.swift
//  ExpenseWidgets
//

import SwiftUI
import WidgetKit

struct BudgetEntry: TimelineEntry {
    let date: Date
    let state: BudgetState
    let intensity: Double
    let remainingMinor: Int
    let currency: String
    /// Budget used, 0...1.
    let spentFraction: Double
    let hasBudget: Bool
    var categories: [WidgetSnapshot.Category] = []
    var spentMinor = 0

    var remainingText: String {
        hasBudget ? "\(currency) \(WidgetMoney.plain(remainingMinor))" : "Set a budget"
    }

    static func make(snapshot: WidgetSnapshot?, now: Date) -> BudgetEntry {
        guard let snapshot, let budget = snapshot.budgetMinor, budget > 0 else {
            return BudgetEntry(date: now, state: .calm, intensity: 0, remainingMinor: 0, currency: snapshot?.currency ?? "", spentFraction: 0, hasBudget: false)
        }
        let (day, days) = snapshot.monthEnd.map { BudgetStatus.cycleInputs(start: snapshot.monthStart, end: $0, now: now) }
            ?? BudgetStatus.calendarInputs(now: now)
        let result = BudgetStatus.evaluate(monthlyBudget: budget, spent: snapshot.spentMinor, day: day, daysInMonth: days)
        return BudgetEntry(
            date: now, state: result.state, intensity: result.intensity,
            remainingMinor: BudgetStatus.remainingPerDay(monthlyBudget: budget, spent: snapshot.spentMinor, day: day, daysInMonth: days),
            currency: snapshot.currency,
            spentFraction: min(max(Double(snapshot.spentMinor) / Double(budget), 0), 1),
            hasBudget: true,
            categories: snapshot.categories,
            spentMinor: snapshot.spentMinor
        )
    }

    static func preview(_ state: BudgetState, _ intensity: Double) -> BudgetEntry {
        BudgetEntry(date: .now, state: state, intensity: intensity, remainingMinor: 12_500, currency: "OMR", spentFraction: 0.2 + 0.25 * Double(state.rawValue) + 0.1 * intensity, hasBudget: true, categories: sampleCategories, spentMinor: 190_000)
    }
}

private let sampleCategories: [WidgetSnapshot.Category] = [
    .init(name: "Groceries", symbol: "cart.fill", colorHex: "34C759", minor: 85_000),
    .init(name: "Dining", symbol: "fork.knife", colorHex: "FF9500", minor: 52_000),
    .init(name: "Transport", symbol: "car.fill", colorHex: "5856D6", minor: 31_000),
    .init(name: "Shopping", symbol: "bag.fill", colorHex: "FF2D55", minor: 22_000),
]

struct BudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetEntry { .preview(.alert, 0.5) }

    func getSnapshot(in context: Context, completion: @escaping (BudgetEntry) -> Void) {
        completion(context.isPreview ? .preview(.danger, 0.5) : .make(snapshot: WidgetSnapshot.load(), now: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetEntry>) -> Void) {
        let now = Date.now
        let entry = BudgetEntry.make(snapshot: WidgetSnapshot.load(), now: now)
        // Allowance changes daily.
        let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(midnight)))
    }
}

private struct SceneFill: View {
    let entry: BudgetEntry
    var body: some View {
        GeometryReader { geo in
            let s = max(geo.size.width / Scenery.room.width, geo.size.height / Scenery.room.height)
            BudgetSceneStatic(state: entry.state, intensity: entry.intensity)
                .scaleEffect(s)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
    }
}

private struct AmountPill: View {
    let entry: BudgetEntry
    var body: some View {
        Text(entry.hasBudget ? "\(entry.remainingText) / day" : entry.remainingText)
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.black.opacity(0.6), in: Capsule())
    }
}

struct BudgetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: BudgetEntry

    var body: some View {
        Group {
            switch family {
            case .systemLarge: large
            case .systemMedium: medium
            default:
                SceneFill(entry: entry)
                    .overlay(alignment: .bottom) { AmountPill(entry: entry).padding(.bottom, 10) }
            }
        }
        .containerBackground(for: .widget) { Scenery.wallColor(progress: Scenery.progress(state: entry.state, intensity: entry.intensity)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        guard entry.hasBudget else { return "Budget status: no budget set." }
        var text = "Budget status: \(entry.state.label). You can spend \(entry.remainingText) per day to stay within budget."
        if let top = entry.categories.first { text += " Top category: \(top.name)." }
        return text
    }

    private static let panel = Color(white: 0.1)
    private static let fade = Gradient(stops: [.init(color: panel.opacity(0), location: 0), .init(color: panel.opacity(0.3), location: 0.55), .init(color: panel, location: 1)])

    private var total: some View {
        HStack {
            Text("Total spent")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .opacity(0.7)
            Spacer(minLength: 4)
            Text(WidgetMoney.plain(entry.spentMinor))
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .monospacedDigit()
        }
    }

    private var bubble: some View {
        Text(entry.state.bubbleText)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white, in: Capsule())
            .foregroundStyle(.black)
            .padding(10)
    }

    private var medium: some View {
        HStack(spacing: 0) {
            SceneFill(entry: entry)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) { AmountPill(entry: entry).padding(.bottom, 10) }
                .overlay(alignment: .topLeading) { bubble }
                .overlay(alignment: .trailing) {
                    LinearGradient(gradient: Self.fade, startPoint: .leading, endPoint: .trailing)
                        .frame(width: 22)
                }
            VStack(spacing: 8) {
                CategoryBars(categories: entry.categories, count: 3, spacing: 7)
                Divider().overlay(.white.opacity(0.2))
                total
            }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .background(Self.panel)
        }
    }

    private var large: some View {
        VStack(spacing: 0) {
            SceneFill(entry: entry)
                .frame(height: 170)
                .overlay(alignment: .bottom) { AmountPill(entry: entry).padding(.bottom, 10) }
                .overlay(alignment: .topLeading) { bubble }
                .overlay(alignment: .bottom) {
                    LinearGradient(gradient: Self.fade, startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                }
            VStack(spacing: 10) {
                CategoryBars(categories: entry.categories, count: 4, spacing: 11)
                Divider().overlay(.white.opacity(0.2))
                total
            }
                .foregroundStyle(.white)
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .background(Self.panel)
        }
    }
}

struct BudgetWidget: Widget {
    static let kind = "BudgetBurnWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: BudgetProvider()) { entry in
            BudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Budget Burn")
        .description("Budget status, safe daily spend and top categories.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

#Preview("Small", as: .systemSmall) {
    BudgetWidget()
} timeline: {
    for s in BudgetState.allCases { for i in [0.0, 0.5, 1.0] { BudgetEntry.preview(s, i) } }
}

#Preview("Medium", as: .systemMedium) {
    BudgetWidget()
} timeline: {
    for s in BudgetState.allCases { for i in [0.0, 0.5, 1.0] { BudgetEntry.preview(s, i) } }
}

#Preview("Large", as: .systemLarge) {
    BudgetWidget()
} timeline: {
    for s in BudgetState.allCases { for i in [0.0, 0.5, 1.0] { BudgetEntry.preview(s, i) } }
}
