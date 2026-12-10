//  ReportSignals.swift
//  expense

import Foundation

nonisolated struct ReportSignal: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable {
        case categoryChange, sellerConcentration, largeTransaction, newSeller, newCategory
        case balanceDecline, weekendWeekdaySkew, frequentSmallPurchases
    }

    var type: Kind
    var subject: String
    var magnitude: Double = 0
    var direction: ReportPayload.Direction?
    var shareFormatted: String?
    var amountFormatted: String?
    var totalFormatted: String?
    var periodTotalFormatted: String?
    var shareOfTotalFormatted: String?
    var dateLabel: String?
    var currentFormatted: String?
    var previousFormatted: String?
    var changePercentFormatted: String?
    var startFormatted: String?
    var endFormatted: String?
    var higherPeriod: String?
    var avgHigherFormatted: String?
    var avgLowerFormatted: String?
    var count: Int?
    var thresholdFormatted: String?

    // Every formatted value, for number grounding.
    var formattedValues: [String] {
        [shareFormatted, amountFormatted, totalFormatted, periodTotalFormatted, shareOfTotalFormatted, dateLabel, currentFormatted,
         previousFormatted, changePercentFormatted, startFormatted, endFormatted, avgHigherFormatted, avgLowerFormatted,
         count.map(String.init), thresholdFormatted].compactMap { $0 }
    }
}

nonisolated struct SignalThresholds: Sendable, Equatable {
    var categoryChangePercent = 20
    var categoryMinAmountMinor = 5_000
    var attentionCategoryIncreasePercent = 25
    var sellerSharePercent = 40
    var largeTransactionSharePercent = 25
    var newItemSharePercent = 10
    var smallPurchaseMinor = 1_000
    var smallPurchaseCount = 10
    var weekendSkewRatio = 1.5
    var balanceDeclineMinor = 1
    var minTransactions = 3
    var maxSignals = 12
}

nonisolated enum ReportSignals {
    private static func meets(_ part: Int, of whole: Int, percent: Int) -> Bool {
        whole > 0 && part * 100 >= percent * whole
    }

    // Priors must already use the same-span baseline.
    static func compute(
        items: [ReportTransaction],
        priorItems: [ReportTransaction],
        currency: String,
        weekdayAvgMinor: Int?,
        weekendAvgMinor: Int?,
        balanceStartMinor: Int?,
        balanceEndMinor: Int?,
        calendar: Calendar,
        thresholds t: SignalThresholds
    ) -> [ReportSignal] {
        func fmt(_ minor: Int) -> String { Money.format(minor, currency: currency) }
        func percentText(_ value: Int) -> String { "\(abs(value))%" }

        let total = items.reduce(0) { $0 + $1.amountMinor }
        guard !items.isEmpty, total > 0 else { return [] }
        var found: [(signal: ReportSignal, magnitude: Double)] = []

        let categories = Dictionary(grouping: items, by: ReportAggregator.categoryName).mapValues { $0.reduce(0) { $0 + $1.amountMinor } }
        let priorCategories = Dictionary(grouping: priorItems, by: ReportAggregator.categoryName).mapValues { $0.reduce(0) { $0 + $1.amountMinor } }
        for (name, amount) in categories where name != ReportAggregator.uncategorized {
            let prior = priorCategories[name] ?? 0
            if prior > 0 {
                let delta = amount - prior
                guard amount >= t.categoryMinAmountMinor, abs(delta) * 100 >= t.categoryChangePercent * prior,
                      let percent = ReportFormat.percent(delta, of: prior) else { continue }
                let magnitude = min(Double(abs(percent)) / 100, 1)
                found.append((
                    ReportSignal(
                        type: .categoryChange, subject: name, magnitude: magnitude, direction: delta > 0 ? .up : .down,
                        currentFormatted: fmt(amount), previousFormatted: fmt(prior), changePercentFormatted: percentText(percent)
                    ),
                    magnitude
                ))
            } else if !priorItems.isEmpty, meets(amount, of: total, percent: t.newItemSharePercent) {
                let magnitude = Double(amount) / Double(total)
                found.append((
                    ReportSignal(type: .newCategory, subject: name, magnitude: magnitude, amountFormatted: fmt(amount)),
                    magnitude
                ))
            }
        }

        var sellers: [String: (amount: Int, count: Int)] = [:]
        for item in items {
            guard let name = item.seller else { continue }
            sellers[name, default: (0, 0)].amount += item.amountMinor
            sellers[name]?.count += 1
        }
        let priorSellers = Set(priorItems.compactMap(\.seller))
        if items.count >= t.minTransactions,
           let top = sellers.max(by: { $0.value.amount != $1.value.amount ? $0.value.amount < $1.value.amount : $0.key > $1.key }),
           meets(top.value.amount, of: total, percent: t.sellerSharePercent) {
            let magnitude = Double(top.value.amount) / Double(total)
            found.append((
                ReportSignal(
                    type: .sellerConcentration, subject: top.key, magnitude: magnitude,
                    shareFormatted: percentText(ReportFormat.percent(top.value.amount, of: total) ?? 0),
                    totalFormatted: fmt(top.value.amount), periodTotalFormatted: fmt(total)
                ),
                magnitude
            ))
        }
        if !priorItems.isEmpty {
            for (name, entry) in sellers where !priorSellers.contains(name) && meets(entry.amount, of: total, percent: t.newItemSharePercent) {
                let magnitude = Double(entry.amount) / Double(total)
                found.append((
                    ReportSignal(type: .newSeller, subject: name, magnitude: magnitude, amountFormatted: fmt(entry.amount)),
                    magnitude
                ))
            }
        }

        if items.count >= t.minTransactions,
           let largest = items.min(by: { $0.amountMinor != $1.amountMinor ? $0.amountMinor > $1.amountMinor : $0.date < $1.date }),
           meets(largest.amountMinor, of: total, percent: t.largeTransactionSharePercent) {
            let magnitude = Double(largest.amountMinor) / Double(total)
            found.append((
                ReportSignal(
                    type: .largeTransaction, subject: largest.seller ?? ReportAggregator.uncategorizedSeller, magnitude: magnitude,
                    amountFormatted: fmt(largest.amountMinor),
                    shareOfTotalFormatted: percentText(ReportFormat.percent(largest.amountMinor, of: total) ?? 0),
                    dateLabel: ReportFormat.day(largest.date, calendar: calendar)
                ),
                magnitude
            ))
        }

        if let start = balanceStartMinor, let end = balanceEndMinor, start > end, start - end >= t.balanceDeclineMinor {
            let magnitude = start > 0 ? Double(start - end) / Double(start) : 1
            found.append((
                ReportSignal(type: .balanceDecline, subject: "Balance", magnitude: magnitude, startFormatted: fmt(start), endFormatted: fmt(end)),
                magnitude
            ))
        }

        if let weekday = weekdayAvgMinor, let weekend = weekendAvgMinor, weekday > 0, weekend > 0 {
            let high = max(weekday, weekend), low = min(weekday, weekend)
            if Double(high) >= t.weekendSkewRatio * Double(low) {
                let magnitude = min((Double(high) / Double(low) - 1) / 2, 1)
                found.append((
                    ReportSignal(
                        type: .weekendWeekdaySkew, subject: weekend > weekday ? "Weekend" : "Weekday", magnitude: magnitude,
                        higherPeriod: weekend > weekday ? "weekends" : "weekdays",
                        avgHigherFormatted: fmt(high), avgLowerFormatted: fmt(low)
                    ),
                    magnitude
                ))
            }
        }

        let small = items.filter { $0.amountMinor <= t.smallPurchaseMinor }
        if small.count >= t.smallPurchaseCount {
            let magnitude = Double(small.count) / Double(items.count)
            found.append((
                ReportSignal(
                    type: .frequentSmallPurchases, subject: "Small purchases", magnitude: magnitude,
                    totalFormatted: fmt(small.reduce(0) { $0 + $1.amountMinor }), count: small.count, thresholdFormatted: fmt(t.smallPurchaseMinor)
                ),
                magnitude
            ))
        }

        return found
            .sorted { $0.magnitude != $1.magnitude ? $0.magnitude > $1.magnitude : ($0.signal.type.rawValue, $0.signal.subject) < ($1.signal.type.rawValue, $1.signal.subject) }
            .prefix(t.maxSignals)
            .map(\.signal)
    }
}
