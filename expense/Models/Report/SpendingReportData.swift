//  SpendingReportData.swift
//  expense

import Foundation

// MARK: - Period

nonisolated enum ReportPeriodKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case week, month, year

    var id: Self { self }

    var title: String {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    var granularity: ReportPayload.Granularity {
        switch self {
        case .week, .month: .day
        case .year: .month
        }
    }

    func interval(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 1)
    }

    func previous(_ interval: DateInterval, calendar: Calendar) -> DateInterval {
        let date = calendar.date(byAdding: component, value: -1, to: interval.start) ?? interval.start
        return self.interval(containing: date, calendar: calendar)
    }

    func shift(_ date: Date, by value: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: component, value: value, to: date) ?? date
    }

    func label(for interval: DateInterval, calendar: Calendar) -> String {
        let style = ReportFormat.dateStyle(calendar)
        switch self {
        case .week:
            return ReportFormat.range(interval, calendar: calendar)
        case .month:
            return interval.start.formatted(style.month(.wide).year())
        case .year:
            return interval.start.formatted(style.year())
        }
    }
}

nonisolated enum ReportFormat {
    static func dateStyle(_ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(date: nil, time: nil, locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar, timeZone: calendar.timeZone)
    }

    static func day(_ date: Date, calendar: Calendar) -> String {
        date.formatted(dateStyle(calendar).day().month(.abbreviated).year())
    }

    static func range(_ interval: DateInterval, calendar: Calendar) -> String {
        let last = interval.end.addingTimeInterval(-1)
        let style = Date.IntervalFormatStyle(date: .abbreviated, time: .omitted, locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar, timeZone: calendar.timeZone)
        return style.format(interval.start..<last)
    }

    static func signed(_ minor: Int, currency: String) -> String {
        minor > 0 ? "+" + Money.format(minor, currency: currency) : Money.format(minor, currency: currency)
    }

    static func rounded(_ value: Decimal) -> Int {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, 0, .plain)
        return NSDecimalNumber(decimal: result).intValue
    }

    static func percent(_ part: Int, of whole: Int) -> Int? {
        guard whole != 0 else { return nil }
        return rounded(Decimal(part) * 100 / Decimal(whole))
    }
}

// MARK: - Input

nonisolated struct ReportTransaction: Sendable, Equatable {
    var amountMinor: Int
    var currency: String
    var date: Date
    var kind: EntryKind
    var accountNumber: String?
    var seller: String?
    var category: String?
    var balanceMinor: Int?
    var balanceCurrency: String?

    init(
        amountMinor: Int, currency: String, date: Date, kind: EntryKind = .debit,
        accountNumber: String? = nil, seller: String? = nil, category: String? = nil,
        balanceMinor: Int? = nil, balanceCurrency: String? = nil
    ) {
        self.amountMinor = amountMinor
        self.currency = currency
        self.date = date
        self.kind = kind
        self.accountNumber = accountNumber
        self.seller = seller
        self.category = category
        self.balanceMinor = balanceMinor
        self.balanceCurrency = balanceCurrency
    }
}

nonisolated struct ReportRequest: Hashable, Sendable {
    var accountNumber: String?
    var accountName: String
    var isCard: Bool
    var kind: ReportPeriodKind
    var interval: DateInterval
    var previous: DateInterval
}

// MARK: - Aggregated JSON

nonisolated struct ReportPayload: Codable, Sendable, Equatable {
    enum Granularity: String, Codable, Sendable { case day, week, month }
    enum Direction: String, Codable, Sendable { case up, down, flat }

    struct LargestTx: Codable, Sendable, Equatable {
        var amount: String
        var seller: String
        var date: String
    }

    struct Totals: Codable, Sendable, Equatable {
        var spent: Decimal
        var spentFormatted: String
        var txCount: Int
        var avgTx: String
        var largestTx: LargestTx?
    }

    enum Basis: String, Codable, Sendable { case fullPeriod, sameElapsedDays }

    struct Period: Codable, Sendable, Equatable {
        var isPartialPeriod: Bool
        var daysElapsed: Int
        var daysInPeriod: Int
    }

    struct SmallPurchases: Codable, Sendable, Equatable {
        var count: Int
        var thresholdFormatted: String
        var totalFormatted: String
    }

    struct Comparison: Codable, Sendable, Equatable {
        var previousTotal: String
        var basis: Basis
        var deltaAmount: String
        var deltaPercent: Int?
        var direction: Direction
    }

    struct Category: Codable, Sendable, Equatable {
        var name: String
        var amount: String
        var sharePercent: Int
        var count: Int
        var previousAmount: String?
        var deltaPercentVsPrev: Int?
    }

    struct Seller: Codable, Sendable, Equatable {
        var name: String
        var amount: String
        var sharePercent: Int
        var count: Int
    }

    struct Point: Codable, Sendable, Equatable {
        var label: String
        var amount: String
    }

    struct Series: Codable, Sendable, Equatable {
        var granularity: Granularity
        var points: [Point]
        var peak: Point?
    }

    struct WeekdayWeekend: Codable, Sendable, Equatable {
        var weekdayAvg: String?
        var weekendAvg: String?
    }

    struct Balance: Codable, Sendable, Equatable {
        var start: String
        var end: String
        var change: String
    }

    var currency: String
    var period: Period
    var totals: Totals
    var vsPreviousPeriod: Comparison
    var byCategory: [Category]
    var topSellers: [Seller]
    var series: Series?
    var weekdayVsWeekend: WeekdayWeekend
    var balance: Balance?
    var smallPurchases: SmallPurchases?
    // Rendered by Swift only; never sent to the model.
    var signals: [ReportSignal] = []

    private enum CodingKeys: String, CodingKey {
        case currency, period, totals, vsPreviousPeriod, byCategory, topSellers, series, weekdayVsWeekend, balance, smallPurchases
    }

    func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    // Values the templated insights may quote.
    var insightValues: [String] {
        groundingValues + signals.flatMap { [$0.subject] + $0.formattedValues }
    }

    var groundingValues: [String] {
        var values = [currency, totals.spentFormatted, "\(totals.txCount)", totals.avgTx]
        values += ["\(period.daysElapsed)", "\(period.daysInPeriod)", vsPreviousPeriod.previousTotal]
        if let largest = totals.largestTx { values += [largest.amount, largest.seller, largest.date] }
        values.append(vsPreviousPeriod.deltaAmount)
        if let percent = vsPreviousPeriod.deltaPercent { values.append("\(abs(percent))") }
        for category in byCategory {
            values += [category.name, category.amount, "\(category.sharePercent)", "\(category.count)"]
            if let previous = category.previousAmount { values.append(previous) }
            if let delta = category.deltaPercentVsPrev { values.append("\(abs(delta))") }
        }
        for seller in topSellers { values += [seller.name, seller.amount, "\(seller.sharePercent)", "\(seller.count)"] }
        if let small = smallPurchases { values += ["\(small.count)", small.thresholdFormatted, small.totalFormatted] }
        if let series {
            for point in series.points { values += [point.label, point.amount] }
            if let peak = series.peak { values += [peak.label, peak.amount] }
        }
        values += [weekdayVsWeekend.weekdayAvg, weekdayVsWeekend.weekendAvg].compactMap { $0 }
        if let balance { values += [balance.start, balance.end, balance.change] }
        return values
    }
}

// MARK: - Chart data

nonisolated struct ReportChartData: Sendable, Equatable {
    struct TrendPoint: Sendable, Equatable, Identifiable {
        var date: Date
        var label: String
        var amountMinor: Int
        var amountText: String
        var id: Date { date }
    }

    struct Share: Sendable, Equatable, Identifiable {
        var name: String
        var amountMinor: Int
        var amountText: String
        var sharePercent: Int
        var count: Int
        var id: String { name }
    }

    var trend: [TrendPoint]
    var peakDate: Date?
    var categories: [Share]
    var sellers: [Share]
    var balanceStartMinor: Int?
    var balanceEndMinor: Int?
}

nonisolated struct CurrencyReport: Sendable, Equatable, Identifiable {
    var payload: ReportPayload
    var chart: ReportChartData
    var spentMinor: Int
    var previousSpentMinor: Int
    var txCount: Int

    var id: String { payload.currency }
    var currency: String { payload.currency }
    var hasTrend: Bool { payload.series != nil }
}

// MARK: - Aggregation
