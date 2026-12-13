//  PeriodSummary.swift
//  expense

import Foundation
import SwiftData

nonisolated enum Period: String, CaseIterable, Identifiable {
    case day, week, month, year

    var id: Self { self }

    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }

    var unitName: String { rawValue }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    var bucket: Calendar.Component {
        switch self {
        case .day: .hour
        case .week, .month: .day
        case .year: .month
        }
    }

    var axisStride: Int {
        switch self {
        case .day: 6
        case .week: 1
        case .month: 7
        case .year: 1
        }
    }

    var axisFormat: Date.FormatStyle {
        switch self {
        case .day: .dateTime.hour()
        case .week: .dateTime.weekday(.abbreviated)
        case .month: .dateTime.day()
        case .year: .dateTime.month(.narrow)
        }
    }

    static let monthStartKey = "monthStartDay"

    static var monthStartDay: Int {
        let stored = UserDefaults.standard.integer(forKey: monthStartKey)
        return min(max(stored, 1), 31)
    }

    private static func cycleStart(in month: Date, day: Int, calendar: Calendar) -> Date {
        let first = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let length = calendar.range(of: .day, in: .month, for: first)?.count ?? 28
        return calendar.date(byAdding: .day, value: min(day, length) - 1, to: first) ?? first
    }

    func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        if self == .month, Self.monthStartDay > 1 {
            let day = Self.monthStartDay
            var start = Self.cycleStart(in: date, day: day, calendar: calendar)
            if start > date {
                start = Self.cycleStart(in: calendar.date(byAdding: .month, value: -1, to: date) ?? date, day: day, calendar: calendar)
            }
            let next = Self.cycleStart(in: calendar.date(byAdding: .month, value: 1, to: start) ?? start, day: day, calendar: calendar)
            return DateInterval(start: start, end: next)
        }
        return calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 1)
    }

    func shift(_ date: Date, by value: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: component, value: value, to: date) ?? date
    }

    func label(for interval: DateInterval, calendar: Calendar = .current) -> String {
        let start = interval.start
        let last = interval.end.addingTimeInterval(-1)
        switch self {
        case .day:
            if calendar.isDateInToday(start) { return "Today" }
            if calendar.isDateInYesterday(start) { return "Yesterday" }
            return start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
        case .week:
            let sameMonth = calendar.isDate(start, equalTo: last, toGranularity: .month)
            let from = sameMonth
                ? start.formatted(.dateTime.day())
                : start.formatted(.dateTime.day().month(.abbreviated))
            return "\(from)–\(last.formatted(.dateTime.day().month(.abbreviated).year()))"
        case .month:
            if Self.monthStartDay > 1 {
                return "\(start.formatted(.dateTime.day().month(.abbreviated)))–\(last.formatted(.dateTime.day().month(.abbreviated).year()))"
            }
            return start.formatted(.dateTime.month(.wide).year())
        case .year:
            return start.formatted(.dateTime.year())
        }
    }

    func isCurrent(_ interval: DateInterval) -> Bool {
        interval.contains(.now)
    }
}

struct CategorySlice: Identifiable {
    let category: SpendCategory?
    let totalMinor: Int
    let entries: [LedgerEntry]
    var id: PersistentIdentifier? { category?.persistentModelID }
}

struct Bucket: Identifiable {
    let start: Date
    var totalMinor: Int
    var id: Date { start }
}

struct PeriodSummary {
    let period: Period
    let interval: DateInterval
    let entries: [LedgerEntry]
    let spending: [LedgerEntry]
    let spentMinor: Int
    let receivedMinor: Int
    let currency: String
    let commitments: [Commitment]

    init(entries all: [LedgerEntry], period: Period, interval: DateInterval, recurring: [RecurringPayment] = []) {
        self.period = period
        commitments = RecurringPayment.commitments(recurring, entries: all, interval: interval)
        self.interval = interval
        let inRange = all.filter { $0.date >= interval.start && $0.date < interval.end }
        entries = inRange
        spending = inRange.filter(\.affectsSpending)
        spentMinor = spending.reduce(0) { $0 + $1.spendMinor }
        receivedMinor = inRange.filter { $0.kind == .credit && !$0.isRefund }.reduce(0) { $0 + $1.homeMinor }

        currency = ExchangeRates.home
    }

    var committedMinor: Int { commitments.reduce(0) { $0 + $1.homeMinor } }

    /// Spending plus recurring payments still due; what budgets measure.
    var budgetSpentMinor: Int { spentMinor + committedMinor }

    func budgetSpent(in category: SpendCategory) -> Int {
        let id = category.persistentModelID
        return spending.filter { $0.category?.persistentModelID == id }.reduce(0) { $0 + $1.spendMinor }
            + commitments.filter { $0.payment.category?.persistentModelID == id }.reduce(0) { $0 + $1.homeMinor }
    }

    var categorySlices: [CategorySlice] {
        Dictionary(grouping: spending) { $0.category?.persistentModelID }
            .values
            .map { group in
                CategorySlice(category: group.first?.category, totalMinor: group.reduce(0) { $0 + $1.spendMinor }, entries: group)
            }
            .filter { $0.totalMinor > 0 }
            .sorted { $0.totalMinor > $1.totalMinor }
    }

    func items(for flow: Flow) -> [LedgerEntry] {
        switch flow {
        case .spent: spending
        case .received: entries.filter { $0.kind == .credit && !$0.isRefund }
        }
    }

    func total(for flow: Flow) -> Int {
        switch flow {
        case .spent: spentMinor
        case .received: receivedMinor
        }
    }

    func buckets(for flow: Flow) -> [Bucket] {
        let calendar = Calendar.current
        var result: [Bucket] = []
        var cursor = interval.start
        while cursor < interval.end {
            guard let next = calendar.date(byAdding: period.bucket, value: 1, to: cursor) else { break }
            result.append(Bucket(start: cursor, totalMinor: 0))
            cursor = next
        }
        for item in items(for: flow) {
            var low = 0, high = result.count
            while low < high {
                let mid = (low + high) / 2
                if result[mid].start <= item.date { low = mid + 1 } else { high = mid }
            }
            if low > 0, item.date < interval.end { result[low - 1].totalMinor += flow == .spent ? item.spendMinor : item.homeMinor }
        }
        return result
    }
}

enum Flow: String, CaseIterable, Identifiable {
    case spent = "Expenses"
    case received = "Income"
    var id: Self { self }
}

extension Money {
    nonisolated static func plain(_ minor: Int) -> String {
        decimal(minor).formatted(.number.precision(.fractionLength(3)))
    }
}

extension PeriodSummary {
    /// Mean per bucket across every other period; nil without entries.
    func averagePerBucket(
        in all: [LedgerEntry],
        flow: Flow,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> (periods: Int, value: Int)? {
        guard let earliest = all.map(\.date).min() else { return nil }
        let first = period.interval(containing: earliest, calendar: calendar).start
        let periods = (calendar.dateComponents([period.component], from: first, to: now).value(for: period.component) ?? 0) + 1
        guard interval.start >= first else { return (periods, 0) }
        let elapsed = buckets(for: flow).filter { $0.start <= now }.count
        let span = (calendar.dateComponents([period.bucket], from: first, to: now).value(for: period.bucket) ?? 0) + 1
        let units = span - elapsed
        guard units > 0 else { return (periods, 0) }
        let total = all
            .filter { $0.date <= now && !interval.contains($0.date) }
            .reduce(0) { sum, entry in
                switch flow {
                case .spent: sum + (entry.affectsSpending ? entry.spendMinor : 0)
                case .received: sum + (entry.kind == .credit && !entry.isRefund ? entry.homeMinor : 0)
                }
            }
        return (periods, total / units)
    }
}

extension PeriodSummary {
    /// Mean of each bucket position across all other periods.
    func averageSeries(
        in all: [LedgerEntry],
        flow: Flow,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Int] {
        let count = buckets(for: flow).count
        guard count > 0, let earliest = all.map(\.date).min() else { return [] }
        var cursor = period.interval(containing: earliest, calendar: calendar).start
        var periods = 0
        while cursor <= now {
            let other = period.interval(containing: cursor, calendar: calendar)
            if other.start != interval.start { periods += 1 }
            guard other.end > cursor else { break }
            cursor = other.end
        }
        guard periods > 0 else { return Array(repeating: 0, count: count) }
        var sums = Array(repeating: 0, count: count)
        for entry in all where entry.date <= now && !interval.contains(entry.date) {
            let amount: Int
            switch flow {
            case .spent: amount = entry.affectsSpending ? entry.spendMinor : 0
            case .received: amount = entry.kind == .credit && !entry.isRefund ? entry.homeMinor : 0
            }
            guard amount != 0 else { continue }
            let start = period.interval(containing: entry.date, calendar: calendar).start
            let index = calendar.dateComponents([period.bucket], from: start, to: entry.date).value(for: period.bucket) ?? 0
            if index >= 0, index < count { sums[index] += amount }
        }
        return sums.map { $0 / periods }
    }
}
