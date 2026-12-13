//  RoastFacts.swift
//  expense

import Foundation

nonisolated enum RoastAngle: String, CaseIterable, Sendable {
    case peakHour, favouriteDay, repeatPlaces, topCategories, monthComparison, biggestPurchase, upcomingBill, quietSpending, budgetPace

    var label: String {
        switch self {
        case .peakHour: "the time of day they spend most"
        case .favouriteDay: "their favourite day to spend"
        case .repeatPlaces: "the places they keep going back to"
        case .topCategories: "what their top categories say about them"
        case .monthComparison: "how this month compares with last month"
        case .biggestPurchase: "their biggest single purchase"
        case .upcomingBill: "whether they can afford a bill that is due soon"
        case .quietSpending: "how little they have spent lately"
        case .budgetPace: "how their budget is holding up this month"
        }
    }
}

nonisolated struct RoastThresholds: Sendable, Equatable {
    var minTransactions = 5
    var windowDays = 30
    var repeatVisits = 3
    var monthChangePercent = 10
    var peakHourSharePercent = 20
    var favouriteDaySharePercent = 25
    var biggestPurchaseSharePercent = 15
    var topCategorySharePercent = 30
    var balanceDropPercent = 40
    var balanceWindowDays = 14
    var recentAngleCount = 2
}

nonisolated struct RoastEntry: Sendable, Equatable {
    var date: Date
    var minor: Int
    var seller: String?
    var category: String?
    var categorySensitive: Bool
    var balanceMinor: Int?
}

extension RoastEntry {
    init?(_ entry: LedgerEntry, currency: String) {
        guard entry.kind == .debit else { return nil }
        self.init(
            date: entry.date,
            minor: entry.homeMinor,
            seller: entry.merchant?.displayName,
            category: entry.category?.name,
            categorySensitive: entry.category?.isSensitive ?? false,
            balanceMinor: entry.balanceCurrency == currency ? entry.balanceMinor : nil
        )
    }
}

nonisolated struct VibeSituation: Sendable, Equatable {
    var hasBudget: Bool
    var leftMinor: Int
    var perDayMinor: Int
    var daysLeft: Int
    var balanceMinor: Int?
    var billName: String?
    var billMinor: Int
    var billDays: Int
    var idleDays: Int
    var hasDebits: Bool
}

nonisolated struct RoastFacts: Sendable, Equatable {
    let angle: RoastAngle
    let facts: [String: String]
    let notability: Double
    var namedEntities: Set<String>

    // Flags are context, never quotable.
    static let flagKeys: Set<String> = ["direction", "isPartial"]

    var quotableValues: [String] {
        facts.filter { !Self.flagKeys.contains($0.key) }.map(\.value)
    }

    func numericTokens() -> Set<String> {
        Set(facts.values.flatMap(SpendingReportWriter.numbers(in:)))
    }
}

nonisolated enum RoastFactBuilder {
    private static func meets(_ part: Int, of whole: Int, percent: Int) -> Bool {
        whole > 0 && part * 100 >= percent * whole
    }

    // 0 at the threshold, 1 at three times it.
    private static func exceed(_ value: Double, _ threshold: Double) -> Double {
        guard threshold > 0 else { return 0 }
        return min(max((value - threshold) / (2 * threshold), 0), 1)
    }

    static func balanceDeclinedSharply(_ entries: [RoastEntry], now: Date, calendar: Calendar, thresholds t: RoastThresholds) -> Bool {
        let from = calendar.date(byAdding: .day, value: -t.balanceWindowDays, to: now) ?? now
        let readings = entries.filter { $0.balanceMinor != nil && $0.date >= from && $0.date <= now }.sorted { $0.date < $1.date }
        guard let first = readings.first?.balanceMinor, let last = readings.last?.balanceMinor, first > 0 else { return false }
        return meets(first - last, of: first, percent: t.balanceDropPercent)
    }

    // Sensitive spending is removed before any fact is computed.
    static func candidates(
        entries: [RoastEntry],
        currency: String,
        now: Date = .now,
        calendar: Calendar = .current,
        thresholds t: RoastThresholds = .init(),
        cycle: DateInterval? = nil,
        lastCycle: DateInterval? = nil
    ) -> [RoastFacts] {
        guard !balanceDeclinedSharply(entries, now: now, calendar: calendar, thresholds: t) else { return [] }

        let visible = entries.filter { !$0.categorySensitive && $0.minor > 0 }
        let from = calendar.date(byAdding: .day, value: -t.windowDays, to: now) ?? now
        let window = visible.filter { $0.date > from && $0.date <= now }
        guard window.count >= t.minTransactions else { return [] }

        let thisCycle = cycle ?? Period.month.interval(containing: now, calendar: calendar)
        let previousCycle = lastCycle ?? Period.month.interval(containing: Period.month.shift(now, by: -1, calendar: calendar), calendar: calendar)
        let money = { (minor: Int) in Money.format(minor, currency: currency) }

        return [
            peakHour(window, calendar: calendar, t: t, money: money),
            favouriteDay(window, calendar: calendar, t: t, money: money),
            repeatPlaces(window, t: t, money: money),
            topCategories(window, t: t),
            monthComparison(visible, now: now, calendar: calendar, cycle: thisCycle, lastCycle: previousCycle, t: t, money: money),
            biggestPurchase(window, calendar: calendar, t: t, money: money),
        ].compactMap { $0 }
    }

    // Situational facts: no sample-size gate, so there is always something to say.
    static func situation(_ s: VibeSituation, currency: String) -> [RoastFacts] {
        let money = { (minor: Int) in Money.format(minor, currency: currency) }
        var result: [RoastFacts] = []
        if let name = s.billName, s.billDays <= 14 {
            let available = s.balanceMinor ?? (s.hasBudget ? s.leftMinor : nil)
            let when = s.billDays == 0 ? "today" : s.billDays == 1 ? "tomorrow" : "in \(s.billDays) days"
            var facts = ["who": name, "amountFormatted": money(s.billMinor), "due": when]
            if let available {
                let covered = available >= s.billMinor
                facts["verdict"] = covered ? "covered" : "short"
                facts["availableFormatted"] = money(max(available, 0))
                if !covered { facts["shortfallFormatted"] = money(s.billMinor - max(available, 0)) }
            }
            result.append(RoastFacts(angle: .upcomingBill, facts: facts, notability: 2, namedEntities: [name]))
        }
        if s.hasDebits, s.idleDays >= 3 {
            result.append(RoastFacts(angle: .quietSpending, facts: ["idleDays": "\(s.idleDays) days"], notability: 1.2, namedEntities: []))
        }
        if s.hasBudget {
            let over = s.leftMinor < 0
            var facts = ["leftFormatted": money(abs(s.leftMinor)), "direction": over ? "over" : "left", "daysLeft": "\(s.daysLeft) \(s.daysLeft == 1 ? "day" : "days")"]
            if !over { facts["perDayFormatted"] = money(s.perDayMinor) }
            result.append(RoastFacts(angle: .budgetPace, facts: facts, notability: over ? 1.5 : 0.1, namedEntities: []))
        }
        return result
    }

    private static func percentText(_ part: Int, _ whole: Int) -> String {
        "\(ReportFormat.percent(part, of: whole) ?? 0)%"
    }

    private static func peakHour(_ items: [RoastEntry], calendar: Calendar, t: RoastThresholds, money: (Int) -> String) -> RoastFacts? {
        let total = items.reduce(0) { $0 + $1.minor }
        let byHour = Dictionary(grouping: items) { calendar.component(.hour, from: $0.date) }.mapValues { $0.reduce(0) { $0 + $1.minor } }
        guard let top = byHour.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }),
              meets(top.value, of: total, percent: t.peakHourSharePercent),
              let moment = calendar.date(bySettingHour: top.key, minute: 0, second: 0, of: items[0].date) else { return nil }
        let label = moment.formatted(ReportFormat.dateStyle(calendar).hour())
        return RoastFacts(
            angle: .peakHour,
            facts: ["hourLabel": label, "shareFormatted": percentText(top.value, total), "amountFormatted": money(top.value)],
            notability: exceed(Double(top.value) * 100 / Double(total), Double(t.peakHourSharePercent)),
            namedEntities: [label]
        )
    }

    private static func favouriteDay(_ items: [RoastEntry], calendar: Calendar, t: RoastThresholds, money: (Int) -> String) -> RoastFacts? {
        let total = items.reduce(0) { $0 + $1.minor }
        let byDay = Dictionary(grouping: items) { calendar.component(.weekday, from: $0.date) }
        let sums = byDay.mapValues { $0.reduce(0) { $0 + $1.minor } }
        guard let top = sums.max(by: { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }),
              meets(top.value, of: total, percent: t.favouriteDaySharePercent) else { return nil }
        let name = calendar.weekdaySymbols[top.key - 1]
        return RoastFacts(
            angle: .favouriteDay,
            facts: [
                "weekday": name, "amountFormatted": money(top.value),
                "transactionCount": "\(byDay[top.key]?.count ?? 0)", "shareFormatted": percentText(top.value, total),
            ],
            notability: exceed(Double(top.value) * 100 / Double(total), Double(t.favouriteDaySharePercent)),
            namedEntities: [name]
        )
    }

    private static func repeatPlaces(_ items: [RoastEntry], t: RoastThresholds, money: (Int) -> String) -> RoastFacts? {
        var places: [String: (count: Int, total: Int)] = [:]
        for item in items {
            guard let seller = item.seller else { continue }
            places[seller, default: (0, 0)].count += 1
            places[seller]?.total += item.minor
        }
        guard let top = places.max(by: {
            $0.value.count != $1.value.count ? $0.value.count < $1.value.count
                : $0.value.total != $1.value.total ? $0.value.total < $1.value.total : $0.key > $1.key
        }), top.value.count >= t.repeatVisits else { return nil }
        return RoastFacts(
            angle: .repeatPlaces,
            facts: ["seller": top.key, "visitCount": "\(top.value.count)", "totalFormatted": money(top.value.total)],
            notability: exceed(Double(top.value.count), Double(t.repeatVisits)),
            namedEntities: [top.key]
        )
    }

    private static func topCategories(_ items: [RoastEntry], t: RoastThresholds) -> RoastFacts? {
        let total = items.reduce(0) { $0 + $1.minor }
        var sums: [String: Int] = [:]
        for item in items {
            guard let name = item.category else { continue }
            sums[name, default: 0] += item.minor
        }
        let ranked = sums.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        guard ranked.count >= 2, meets(ranked[0].value, of: total, percent: t.topCategorySharePercent) else { return nil }
        return RoastFacts(
            angle: .topCategories,
            facts: [
                "firstCategory": ranked[0].key, "firstShareFormatted": percentText(ranked[0].value, total),
                "secondCategory": ranked[1].key, "secondShareFormatted": percentText(ranked[1].value, total),
            ],
            notability: exceed(Double(ranked[0].value) * 100 / Double(total), Double(t.topCategorySharePercent)),
            namedEntities: [ranked[0].key, ranked[1].key]
        )
    }

    private static func monthComparison(
        _ items: [RoastEntry], now: Date, calendar: Calendar, cycle: DateInterval, lastCycle: DateInterval,
        t: RoastThresholds, money: (Int) -> String
    ) -> RoastFacts? {
        let partial = now >= cycle.start && now < cycle.end
        var baseline = lastCycle
        if partial {
            let elapsed = (calendar.dateComponents([.day], from: calendar.startOfDay(for: cycle.start), to: calendar.startOfDay(for: now)).day ?? 0) + 1
            let end = calendar.date(byAdding: .day, value: elapsed, to: lastCycle.start) ?? lastCycle.end
            baseline = DateInterval(start: lastCycle.start, end: min(lastCycle.end, end))
        }
        let current = items.filter { cycle.contains($0.date) && $0.date <= now }.reduce(0) { $0 + $1.minor }
        let last = items.filter { baseline.contains($0.date) }.reduce(0) { $0 + $1.minor }
        let change = current - last
        guard last > 0, meets(abs(change), of: last, percent: t.monthChangePercent), let percent = ReportFormat.percent(change, of: last) else { return nil }
        return RoastFacts(
            angle: .monthComparison,
            facts: [
                "thisFormatted": money(current), "lastFormatted": money(last),
                "changePercentFormatted": (change > 0 ? "+" : "-") + "\(abs(percent))%",
                "direction": change > 0 ? "up" : "down", "isPartial": partial ? "true" : "false",
            ],
            notability: exceed(Double(abs(change)) * 100 / Double(last), Double(t.monthChangePercent)),
            namedEntities: []
        )
    }

    private static func biggestPurchase(_ items: [RoastEntry], calendar: Calendar, t: RoastThresholds, money: (Int) -> String) -> RoastFacts? {
        let total = items.reduce(0) { $0 + $1.minor }
        guard let top = items.max(by: { $0.minor != $1.minor ? $0.minor < $1.minor : $0.date > $1.date }),
              meets(top.minor, of: total, percent: t.biggestPurchaseSharePercent) else { return nil }
        var facts = ["amountFormatted": money(top.minor), "date": top.date.formatted(ReportFormat.dateStyle(calendar).day().month(.abbreviated))]
        var entities: Set<String> = []
        if let seller = top.seller { facts["seller"] = seller; entities.insert(seller) }
        if let category = top.category { facts["category"] = category; entities.insert(category) }
        return RoastFacts(
            angle: .biggestPurchase,
            facts: facts,
            notability: exceed(Double(top.minor) * 100 / Double(total), Double(t.biggestPurchaseSharePercent)),
            namedEntities: entities
        )
    }
}

nonisolated enum RoastPicker {
    static func pick(from candidates: [RoastFacts], recent: [RoastAngle], thresholds t: RoastThresholds = .init()) -> RoastFacts? {
        let skipped = Set(recent.prefix(t.recentAngleCount))
        func best(_ list: [RoastFacts]) -> RoastFacts? {
            list.max { a, b in
                a.notability != b.notability ? a.notability < b.notability
                    : (RoastAngle.allCases.firstIndex(of: a.angle) ?? 0) > (RoastAngle.allCases.firstIndex(of: b.angle) ?? 0)
            }
        }
        return best(candidates.filter { !skipped.contains($0.angle) }) ?? best(candidates)
    }
}

nonisolated enum RoastHistory {
    static let key = "roastRecentAngles"
    private static let kept = 4

    // Newest first.
    static func recent(_ defaults: UserDefaults = .standard) -> [RoastAngle] {
        (defaults.stringArray(forKey: key) ?? []).compactMap(RoastAngle.init(rawValue:))
    }

    static func record(_ angle: RoastAngle, _ defaults: UserDefaults = .standard) {
        defaults.set(Array(([angle.rawValue] + (defaults.stringArray(forKey: key) ?? [])).prefix(kept)), forKey: key)
    }
}
