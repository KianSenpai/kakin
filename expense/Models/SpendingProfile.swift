//
//  SpendingProfile.swift
//  expense
//

import Foundation

/// Plain-text digest of spending habits, fed to the on-device model.
struct SpendingProfile {
    let text: String
    let transactionCount: Int

    static let minimumTransactions = 5

    init?(entries: [LedgerEntry], calendar: Calendar = .current, now: Date = .now) {
        let debits = entries.filter { $0.kind == .debit }
        guard debits.count >= Self.minimumTransactions else { return nil }
        transactionCount = debits.count

        let currency = ExchangeRates.home
        func money(_ minor: Int) -> String { Money.format(minor, currency: currency) }
        func share(_ part: Int, _ whole: Int) -> Int { whole > 0 ? Int((Double(part) / Double(whole) * 100).rounded()) : 0 }

        let total = debits.reduce(0) { $0 + $1.homeMinor }
        let first = debits.map(\.date).min() ?? now
        let spanDays = max(1, calendar.dateComponents([.day], from: first, to: now).day ?? 1)
        var lines: [String] = []

        lines.append("History: \(debits.count) purchases over \(spanDays) days, \(money(total)) in total.")
        lines.append("Average purchase: \(money(total / debits.count)). Average per day: \(money(total / spanDays)).")

        let weekdays = calendar.weekdaySymbols
        let byWeekday = Dictionary(grouping: debits) { calendar.component(.weekday, from: $0.date) }
        if let top = byWeekday.max(by: { $0.value.reduce(0) { $0 + $1.homeMinor } < $1.value.reduce(0) { $0 + $1.homeMinor } }) {
            let sum = top.value.reduce(0) { $0 + $1.homeMinor }
            lines.append("Biggest spending day of the week: \(weekdays[top.key - 1]) (\(share(sum, total))% of all spending).")
        }
        if let quiet = byWeekday.min(by: { $0.value.reduce(0) { $0 + $1.homeMinor } < $1.value.reduce(0) { $0 + $1.homeMinor } }), byWeekday.count > 1 {
            lines.append("Quietest day: \(weekdays[quiet.key - 1]).")
        }

        let byPart = Dictionary(grouping: debits) { Self.dayPart(calendar.component(.hour, from: $0.date)) }
        let parts = byPart.map { ($0.key, $0.value.reduce(0) { $0 + $1.homeMinor }) }.sorted { $0.1 > $1.1 }
        if let top = parts.first {
            lines.append("Spends most in the \(top.0) (\(share(top.1, total))% of money, \(byPart[top.0]?.count ?? 0) purchases).")
        }

        let weekend = debits.filter { [1, 6, 7].contains(calendar.component(.weekday, from: $0.date)) }
        lines.append("Weekend share of spending: \(share(weekend.reduce(0) { $0 + $1.homeMinor }, total))%.")

        let byCategory = Dictionary(grouping: debits) { $0.category?.name ?? "Uncategorised" }
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.homeMinor }, $0.value.count) }
            .sorted { $0.1 > $1.1 }
        let cats = byCategory.prefix(3).map { "\($0.0) \(share($0.1, total))% (\($0.2) purchases)" }
        lines.append("Top categories: \(cats.joined(separator: ", ")).")

        let byMerchant = Dictionary(grouping: debits.filter { $0.merchant != nil }) { $0.merchant!.displayName }
            .map { ($0.key, $0.value.count, $0.value.reduce(0) { $0 + $1.homeMinor }) }
        let frequent = byMerchant.sorted { $0.1 > $1.1 }.prefix(3).filter { $0.1 > 1 }
        if !frequent.isEmpty {
            lines.append("Most visited places: \(frequent.map { "\($0.0) (\($0.1) times)" }.joined(separator: ", ")).")
        }
        if let big = byMerchant.max(by: { $0.2 < $1.2 }) {
            lines.append("Place that costs the most overall: \(big.0) (\(money(big.2))).")
        }
        if let biggest = debits.max(by: { $0.homeMinor < $1.homeMinor }) {
            lines.append("Largest single purchase: \(money(biggest.homeMinor)) at \(biggest.title) on \(biggest.date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))).")
        }

        let cycle = Period.month.interval(containing: now)
        let lastCycle = Period.month.interval(containing: Period.month.shift(now, by: -1))
        let current = debits.filter { cycle.contains($0.date) }.reduce(0) { $0 + $1.homeMinor }
        let previous = debits.filter { lastCycle.contains($0.date) }.reduce(0) { $0 + $1.homeMinor }
        lines.append("This month so far: \(money(current)). Last month: \(money(previous)).")

        if let latest = debits.max(by: { $0.date < $1.date }) {
            lines.append("Most recent purchase: \(latest.title), \(money(latest.homeMinor)).")
        }
        lines.append(spanDays < 30 ? "Data is still thin (under a month), so keep claims modest." : "There is enough data to spot real patterns.")

        text = lines.joined(separator: "\n")
    }

    private static func dayPart(_ hour: Int) -> String {
        switch hour {
        case 5..<12: "morning"
        case 12..<17: "afternoon"
        case 17..<21: "evening"
        default: "late night"
        }
    }
}
