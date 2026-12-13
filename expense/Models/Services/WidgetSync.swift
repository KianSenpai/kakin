//  WidgetSync.swift
//  expense

import Foundation
import SwiftData
import WidgetKit

@MainActor
enum WidgetSync {
    static func refresh(_ context: ModelContext) {
        // Keep the last snapshot if a fetch fails.
        guard let entries = try? context.fetch(FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])),
              let budgets = try? context.fetch(FetchDescriptor<Budget>()),
              let recurring = try? context.fetch(FetchDescriptor<RecurringPayment>()) else { return }
        snapshot(from: entries, budgetMinor: Budget.overallLimit(in: budgets), recurring: recurring).save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func snapshot(from entries: [LedgerEntry], budgetMinor: Int? = nil, recurring: [RecurringPayment] = [], now: Date = .now) -> WidgetSnapshot {
        let calendar = Calendar.current
        let month = Period.month.interval(containing: now)
        let previous = Period.month.interval(containing: Period.month.shift(now, by: -1))
        let summary = PeriodSummary(entries: entries, period: .month, interval: month, recurring: recurring)
        let before = PeriodSummary(entries: entries, period: .month, interval: previous)

        let today = calendar.startOfDay(for: now)
        let spending = entries.filter(\.affectsSpending)
        let days = (0..<14).reversed().compactMap { offset -> WidgetSnapshot.Day? in
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
            let total = spending.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.spendMinor }
            return WidgetSnapshot.Day(date: start, minor: total)
        }

        let categories = summary.categorySlices.prefix(4).map { slice in
            WidgetSnapshot.Category(
                name: slice.category?.name ?? "Uncategorized",
                symbol: slice.category?.symbol ?? "questionmark",
                colorHex: slice.category?.popHex ?? "8E8E93",
                minor: slice.totalMinor
            )
        }

        let recent = entries.filter { $0.kind != .transfer }.prefix(4).map { entry in
            WidgetSnapshot.Transaction(
                id: entry.fingerprint,
                title: entry.title,
                symbol: entry.category?.symbol ?? "questionmark",
                colorHex: entry.category?.popHex ?? "8E8E93",
                minor: entry.homeMinor,
                isCredit: entry.kind == .credit,
                date: entry.date
            )
        }

        return WidgetSnapshot(
            updated: now,
            currency: summary.currency,
            monthStart: month.start,
            monthEnd: month.end,
            spentMinor: summary.spentMinor,
            previousMinor: before.spentMinor,
            receivedMinor: summary.receivedMinor,
            todayMinor: days.last?.minor ?? 0,
            days: days,
            categories: Array(categories),
            recent: Array(recent),
            budgetMinor: budgetMinor,
            committedMinor: summary.committedMinor
        )
    }
}
