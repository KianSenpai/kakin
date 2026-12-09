//
//  PeriodSummary.swift
//  expense
//

import Foundation
import SwiftData

enum Period: String, CaseIterable, Identifiable {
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

    /// Day of month the cycle begins, e.g. payday.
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

struct PlaceSlice: Identifiable {
    let merchant: Merchant
    let totalMinor: Int
    let entries: [LedgerEntry]
    var id: PersistentIdentifier { merchant.persistentModelID }
}

struct Bucket: Identifiable {
    let start: Date
    let totalMinor: Int
    var id: Date { start }
}

struct PeriodSummary {
    let period: Period
    let interval: DateInterval
    let entries: [LedgerEntry]
    let debits: [LedgerEntry]
    let spentMinor: Int
    let receivedMinor: Int
    let currency: String

    init(entries all: [LedgerEntry], period: Period, interval: DateInterval) {
        self.period = period
        self.interval = interval
        let inRange = all.filter { $0.date >= interval.start && $0.date < interval.end }
        entries = inRange
        debits = inRange.filter { $0.kind == .debit }
        spentMinor = debits.reduce(0) { $0 + $1.homeMinor }
        receivedMinor = inRange.filter { $0.kind == .credit }.reduce(0) { $0 + $1.homeMinor }

        // Foreign amounts converted to home.
        currency = ExchangeRates.home
    }

    var categorySlices: [CategorySlice] {
        Dictionary(grouping: debits) { $0.category?.persistentModelID }
            .values
            .map { group in
                CategorySlice(category: group.first?.category, totalMinor: group.reduce(0) { $0 + $1.homeMinor }, entries: group)
            }
            .sorted { $0.totalMinor > $1.totalMinor }
    }

    var placeSlices: [PlaceSlice] {
        Dictionary(grouping: debits.filter { $0.merchant != nil }) { $0.merchant!.persistentModelID }
            .values
            .compactMap { group in
                guard let merchant = group.first?.merchant else { return nil }
                return PlaceSlice(merchant: merchant, totalMinor: group.reduce(0) { $0 + $1.homeMinor }, entries: group)
            }
            .sorted { $0.totalMinor > $1.totalMinor }
    }

    var buckets: [Bucket] {
        buckets(for: .spent)
    }

    func items(for flow: Flow) -> [LedgerEntry] {
        switch flow {
        case .spent: debits
        case .received: entries.filter { $0.kind == .credit }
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
        let items = items(for: flow)
        var result: [Bucket] = []
        var cursor = interval.start
        while cursor < interval.end {
            guard let next = calendar.date(byAdding: period.bucket, value: 1, to: cursor) else { break }
            let total = items
                .filter { $0.date >= cursor && $0.date < next }
                .reduce(0) { $0 + $1.homeMinor }
            result.append(Bucket(start: cursor, totalMinor: total))
            cursor = next
        }
        return result
    }

    /// Stops at cutoff, not future.
    func runningTotals(for flow: Flow, cutoff: Date? = nil) -> [Bucket] {
        var sum = 0
        var result: [Bucket] = []
        for bucket in buckets(for: flow) {
            if let cutoff, bucket.start > cutoff { break }
            sum += bucket.totalMinor
            result.append(Bucket(start: bucket.start, totalMinor: sum))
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
