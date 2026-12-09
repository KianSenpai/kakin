//
//  SpendingReportData.swift
//  expense
//

import Foundation

// MARK: - Period

/// The span of time a spending report covers.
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

    /// Size of one point in the trend series.
    var granularity: ReportPayload.Granularity {
        switch self {
        case .week, .month: .day
        case .year: .month
        }
    }

    /// The week, month, or year containing `date`. Weeks start on the calendar's `firstWeekday`.
    func interval(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 1)
    }

    /// The equivalent period just before `interval`.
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

    /// Long-form date like "7 Dec 2026".
    static func day(_ date: Date, calendar: Calendar) -> String {
        date.formatted(dateStyle(calendar).day().month(.abbreviated).year())
    }

    /// "7–13 Dec 2026", in the locale's own order.
    static func range(_ interval: DateInterval, calendar: Calendar) -> String {
        let last = interval.end.addingTimeInterval(-1)
        let style = Date.IntervalFormatStyle(date: .abbreviated, time: .omitted, locale: calendar.locale ?? .autoupdatingCurrent, calendar: calendar, timeZone: calendar.timeZone)
        return style.format(interval.start..<last)
    }

    /// "+OMR 4.000", "-OMR 4.000", or "OMR 0.000".
    static func signed(_ minor: Int, currency: String) -> String {
        minor > 0 ? "+" + Money.format(minor, currency: currency) : Money.format(minor, currency: currency)
    }

    /// Rounds half away from zero to a whole number.
    static func rounded(_ value: Decimal) -> Int {
        var value = value
        var result = Decimal()
        NSDecimalRound(&result, &value, 0, .plain)
        return NSDecimalNumber(decimal: result).intValue
    }

    /// Whole-number percentage of `part` in `whole`. Nil when `whole` is zero.
    static func percent(_ part: Int, of whole: Int) -> Int? {
        guard whole != 0 else { return nil }
        return rounded(Decimal(part) * 100 / Decimal(whole))
    }
}

// MARK: - Input

/// A value copy of one `LedgerEntry`, so aggregation can run off the main actor.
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

/// What the user picked: an account (nil means all) and a period.
nonisolated struct ReportRequest: Hashable, Sendable {
    var accountNumber: String?
    var accountName: String
    var isCard: Bool
    var kind: ReportPeriodKind
    var interval: DateInterval
    var previous: DateInterval
}

// MARK: - Aggregated JSON

/// The aggregated data given to the model. Every amount is pre-formatted, so the model never formats numbers.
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

    struct Comparison: Codable, Sendable, Equatable {
        var deltaAmount: String
        /// Nil when the previous period had no spending.
        var deltaPercent: Int?
        var direction: Direction
    }

    struct Category: Codable, Sendable, Equatable {
        var name: String
        var amount: String
        var sharePercent: Int
        var count: Int
        var deltaPercentVsPrev: Int?
    }

    struct Seller: Codable, Sendable, Equatable {
        var name: String
        var amount: String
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
    var totals: Totals
    var vsPreviousPeriod: Comparison
    var byCategory: [Category]
    var topSellers: [Seller]
    /// Nil with fewer than three transactions.
    var series: Series?
    var weekdayVsWeekend: WeekdayWeekend
    /// Only for a single account with balance readings.
    var balance: Balance?

    func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(self) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Every pre-formatted value and count in the payload. Model text may only use numbers found here.
    var groundingValues: [String] {
        var values = [currency, totals.spentFormatted, "\(totals.txCount)", totals.avgTx]
        if let largest = totals.largestTx { values += [largest.amount, largest.seller, largest.date] }
        values.append(vsPreviousPeriod.deltaAmount)
        if let percent = vsPreviousPeriod.deltaPercent { values.append("\(abs(percent))") }
        for category in byCategory {
            values += [category.name, category.amount, "\(category.sharePercent)", "\(category.count)"]
            if let delta = category.deltaPercentVsPrev { values.append("\(abs(delta))") }
        }
        for seller in topSellers { values += [seller.name, seller.amount, "\(seller.count)"] }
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

/// Numeric values behind the charts. Kept apart from the JSON so the model only sees formatted text.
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

/// One report section. Each currency gets its own; amounts are never summed across currencies.
nonisolated struct CurrencyReport: Sendable, Equatable, Identifiable {
    var payload: ReportPayload
    var chart: ReportChartData
    var spentMinor: Int
    var previousSpentMinor: Int
    var txCount: Int

    var id: String { payload.currency }
    var currency: String { payload.currency }
    /// Trend insight and chart need at least three purchases.
    var hasTrend: Bool { payload.series != nil }
}

// MARK: - Aggregation

nonisolated enum ReportAggregator {
    static let maxCategories = 8
    static let maxSellers = 5
    static let maxPoints = 31
    static let uncategorized = "Uncategorized"
    static let other = "Other"
    static let minimumForTrend = 3

    /// Builds one report per currency spent in the period. Empty when nothing was spent.
    static func build(
        transactions: [ReportTransaction],
        accountNumber: String?,
        kind: ReportPeriodKind,
        interval: DateInterval,
        previous: DateInterval,
        homeCurrency: String,
        calendar: Calendar,
        now: Date = .now
    ) -> [CurrencyReport] {
        let scoped = accountNumber.map { number in transactions.filter { $0.accountNumber == number } } ?? transactions
        let current = scoped.filter { contains(interval, $0.date) }
        let prior = scoped.filter { contains(previous, $0.date) }
        let spends = current.filter { $0.kind == .debit }
        let priorSpends = prior.filter { $0.kind == .debit }

        let byCurrency = Dictionary(grouping: spends, by: \.currency)
        let priorByCurrency = Dictionary(grouping: priorSpends, by: \.currency)

        let order = byCurrency.keys.sorted { a, b in
            if (a == homeCurrency) != (b == homeCurrency) { return a == homeCurrency }
            let countA = byCurrency[a]?.count ?? 0, countB = byCurrency[b]?.count ?? 0
            return countA != countB ? countA > countB : a < b
        }

        return order.map { currency in
            section(
                currency: currency,
                items: byCurrency[currency] ?? [],
                priorItems: priorByCurrency[currency] ?? [],
                balanceReadings: accountNumber == nil ? [] : (prior + current).filter {
                    $0.balanceMinor != nil && ($0.balanceCurrency ?? $0.currency) == currency
                },
                kind: kind,
                interval: interval,
                calendar: calendar,
                now: now
            )
        }
    }

    private static func contains(_ interval: DateInterval, _ date: Date) -> Bool {
        date >= interval.start && date < interval.end
    }

    private static func section(
        currency: String,
        items: [ReportTransaction],
        priorItems: [ReportTransaction],
        balanceReadings: [ReportTransaction],
        kind: ReportPeriodKind,
        interval: DateInterval,
        calendar: Calendar,
        now: Date
    ) -> CurrencyReport {
        func fmt(_ minor: Int) -> String { Money.format(minor, currency: currency) }

        // Totals
        let total = items.reduce(0) { $0 + $1.amountMinor }
        let count = items.count
        let average = count > 0 ? ReportFormat.rounded(Decimal(total) / Decimal(count)) : 0
        let largest = items.min { a, b in a.amountMinor != b.amountMinor ? a.amountMinor > b.amountMinor : a.date < b.date }
        let totals = ReportPayload.Totals(
            spent: Money.decimal(total),
            spentFormatted: fmt(total),
            txCount: count,
            avgTx: fmt(average),
            largestTx: largest.map {
                .init(amount: fmt($0.amountMinor), seller: $0.seller ?? uncategorizedSeller, date: ReportFormat.day($0.date, calendar: calendar))
            }
        )

        // Previous period
        let priorTotal = priorItems.reduce(0) { $0 + $1.amountMinor }
        let delta = total - priorTotal
        let comparison = ReportPayload.Comparison(
            deltaAmount: ReportFormat.signed(delta, currency: currency),
            deltaPercent: ReportFormat.percent(delta, of: priorTotal),
            direction: delta > 0 ? .up : (delta < 0 ? .down : .flat)
        )

        // Categories
        let categoryShares = categories(items: items, priorItems: priorItems, total: total, currency: currency)

        // Sellers
        let sellerShares = topSellers(items)

        // Series
        var trend: [ReportChartData.TrendPoint] = []
        var series: ReportPayload.Series?
        var peakDate: Date?
        if count >= minimumForTrend {
            trend = trendPoints(items: items, kind: kind, interval: interval, calendar: calendar, currency: currency)
            let peak = trend.min { a, b in a.amountMinor != b.amountMinor ? a.amountMinor > b.amountMinor : a.date < b.date }
            peakDate = peak.flatMap { $0.amountMinor > 0 ? $0.date : nil }
            series = .init(
                granularity: kind.granularity,
                points: trend.map { .init(label: $0.label, amount: $0.amountText) },
                peak: peak.flatMap { $0.amountMinor > 0 ? .init(label: $0.label, amount: $0.amountText) : nil }
            )
        }

        // Weekday vs weekend, as average spending per day.
        let days = dayCounts(in: interval, calendar: calendar, now: now)
        let weekendTotal = items.filter { calendar.isDateInWeekend($0.date) }.reduce(0) { $0 + $1.amountMinor }
        let weekdayTotal = total - weekendTotal
        let split = ReportPayload.WeekdayWeekend(
            weekdayAvg: days.weekdays > 0 ? fmt(ReportFormat.rounded(Decimal(weekdayTotal) / Decimal(days.weekdays))) : nil,
            weekendAvg: days.weekends > 0 ? fmt(ReportFormat.rounded(Decimal(weekendTotal) / Decimal(days.weekends))) : nil
        )

        // Balance: the last reading before the period, or else the first inside it, to the last inside it.
        var balance: ReportPayload.Balance?
        var balanceStart: Int?, balanceEnd: Int?
        let sortedReadings = balanceReadings.sorted { $0.date < $1.date }
        let inside = sortedReadings.filter { contains(interval, $0.date) }
        if let last = inside.last?.balanceMinor,
           let first = (sortedReadings.last { $0.date < interval.start } ?? inside.first)?.balanceMinor {
            balanceStart = first
            balanceEnd = last
            balance = .init(start: fmt(first), end: fmt(last), change: ReportFormat.signed(last - first, currency: currency))
        }

        let payload = ReportPayload(
            currency: currency,
            totals: totals,
            vsPreviousPeriod: comparison,
            byCategory: categoryShares.map {
                .init(name: $0.name, amount: fmt($0.amount), sharePercent: $0.share, count: $0.count, deltaPercentVsPrev: $0.delta)
            },
            topSellers: sellerShares.map { ReportPayload.Seller(name: $0.name, amount: fmt($0.amount), count: $0.count) },
            series: series,
            weekdayVsWeekend: split,
            balance: balance
        )

        let chart = ReportChartData(
            trend: trend,
            peakDate: peakDate,
            categories: categoryShares.map {
                .init(name: $0.name, amountMinor: $0.amount, amountText: fmt($0.amount), sharePercent: $0.share, count: $0.count)
            },
            sellers: sellerShares.map { (seller: SellerTotal) -> ReportChartData.Share in
                ReportChartData.Share(name: seller.name, amountMinor: seller.amount, amountText: fmt(seller.amount), sharePercent: ReportFormat.percent(seller.amount, of: total) ?? 0, count: seller.count)
            },
            balanceStartMinor: balanceStart,
            balanceEndMinor: balanceEnd
        )

        return CurrencyReport(payload: payload, chart: chart, spentMinor: total, previousSpentMinor: priorTotal, txCount: count)
    }

    /// Label for purchases with no place name.
    static let uncategorizedSeller = "Unnamed seller"

    private struct SellerTotal {
        var name: String
        var amount: Int
        var count: Int
    }

    /// Top sellers by amount. Purchases with no place name are left out.
    private static func topSellers(_ items: [ReportTransaction]) -> [SellerTotal] {
        var totals: [String: SellerTotal] = [:]
        for item in items {
            guard let name = item.seller else { continue }
            totals[name, default: SellerTotal(name: name, amount: 0, count: 0)].amount += item.amountMinor
            totals[name]?.count += 1
        }
        let sorted = totals.values.sorted { (a: SellerTotal, b: SellerTotal) -> Bool in
            a.amount != b.amount ? a.amount > b.amount : a.name < b.name
        }
        return Array(sorted.prefix(maxSellers))
    }

    private struct CategoryTotal {
        var name: String
        var amount: Int
        var count: Int
        var share: Int
        var delta: Int?
    }

    /// Top categories by amount. Past `maxCategories`, the rest merge into "Other".
    private static func categories(items: [ReportTransaction], priorItems: [ReportTransaction], total: Int, currency: String) -> [CategoryTotal] {
        func name(_ t: ReportTransaction) -> String {
            guard let category = t.category?.trimmingCharacters(in: .whitespaces), !category.isEmpty else { return uncategorized }
            return category
        }
        let groups = Dictionary(grouping: items, by: name)
            .map { (name: $0.key, amount: $0.value.reduce(0) { $0 + $1.amountMinor }, count: $0.value.count) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.name < $1.name }
        var priorTotals: [String: Int] = [:]
        for item in priorItems { priorTotals[name(item), default: 0] += item.amountMinor }

        var kept = groups.map { (name: $0.name, amount: $0.amount, count: $0.count, members: [$0.name]) }
        if groups.count > maxCategories {
            let head = groups.filter { $0.name != other }.prefix(maxCategories - 1)
            let headNames = Set(head.map(\.name))
            let rest = groups.filter { !headNames.contains($0.name) }
            kept = head.map { (name: $0.name, amount: $0.amount, count: $0.count, members: [$0.name]) }
            kept.append((
                name: other,
                amount: rest.reduce(0) { $0 + $1.amount },
                count: rest.reduce(0) { $0 + $1.count },
                members: rest.map(\.name)
            ))
        }

        return kept.map { group in
            let prior = group.members.reduce(0) { $0 + (priorTotals[$1] ?? 0) }
            return CategoryTotal(
                name: group.name,
                amount: group.amount,
                count: group.count,
                share: ReportFormat.percent(group.amount, of: total) ?? 0,
                delta: ReportFormat.percent(group.amount - prior, of: prior)
            )
        }
    }

    private static func trendPoints(items: [ReportTransaction], kind: ReportPeriodKind, interval: DateInterval, calendar: Calendar, currency: String) -> [ReportChartData.TrendPoint] {
        let unit: Calendar.Component = kind.granularity == .month ? .month : .day
        let style = ReportFormat.dateStyle(calendar)
        let labelStyle = unit == .month
            ? style.month(.abbreviated)
            : (kind == .week ? style.weekday(.abbreviated).day() : style.day().month(.abbreviated))

        var points: [ReportChartData.TrendPoint] = []
        var cursor = interval.start
        while cursor < interval.end, points.count < maxPoints {
            guard let next = calendar.date(byAdding: unit, value: 1, to: cursor) else { break }
            let amount = items.filter { $0.date >= cursor && $0.date < next }.reduce(0) { $0 + $1.amountMinor }
            points.append(.init(date: cursor, label: cursor.formatted(labelStyle), amountMinor: amount, amountText: Money.format(amount, currency: currency)))
            cursor = next
        }
        return points
    }

    /// Weekday and weekend days elapsed in the period, up to and including today. Weekend days follow the calendar's locale.
    static func dayCounts(in interval: DateInterval, calendar: Calendar, now: Date) -> (weekdays: Int, weekends: Int) {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let limit = min(interval.end, tomorrow)
        var weekdays = 0, weekends = 0
        var cursor = interval.start
        while cursor < limit {
            if calendar.isDateInWeekend(cursor) { weekends += 1 } else { weekdays += 1 }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return (weekdays, weekends)
    }
}
