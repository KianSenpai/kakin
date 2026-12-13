//  ReportInsights.swift
//  expense

import Foundation

nonisolated struct ReportInsight: Identifiable, Sendable, Equatable {
    enum Section: Sendable { case pattern, attention }

    let id: String
    let text: String
    let section: Section
}

nonisolated enum ReportInsights {
    static let maxPatterns = 3
    static let maxAttention = 2

    // The single place that assigns signals to sections.
    static func section(for signal: ReportSignal, thresholds t: SignalThresholds = .init()) -> ReportInsight.Section {
        switch signal.type {
        case .balanceDecline:
            return .attention
        case .categoryChange:
            let percent = Int((signal.changePercentFormatted ?? "").filter(\.isNumber)) ?? 0
            return signal.direction == .up && percent >= t.attentionCategoryIncreasePercent ? .attention : .pattern
        case .sellerConcentration, .largeTransaction, .weekendWeekdaySkew, .frequentSmallPurchases, .newSeller, .newCategory:
            return .pattern
        }
    }

    // Plain sentence from precomputed values, or nil if any are missing.
    static func text(for s: ReportSignal) -> String? {
        switch s.type {
        case .sellerConcentration:
            guard let share = s.shareFormatted, let total = s.totalFormatted, let period = s.periodTotalFormatted else { return nil }
            return "\(share) of your spending went to \(s.subject) (\(total) of \(period))."
        case .largeTransaction:
            guard let amount = s.amountFormatted, let share = s.shareOfTotalFormatted, let date = s.dateLabel else { return nil }
            return "Your largest purchase was \(amount) at \(s.subject) on \(date), \(share) of the period total."
        case .categoryChange:
            guard let current = s.currentFormatted, let previous = s.previousFormatted, let direction = s.direction, direction != .flat else { return nil }
            return "You spent \(direction == .up ? "more" : "less") on \(s.subject) than last period: \(current) versus \(previous)."
        case .newSeller:
            guard let amount = s.amountFormatted else { return nil }
            return "\(s.subject) is new this period, with \(amount) spent."
        case .newCategory:
            guard let amount = s.amountFormatted else { return nil }
            return "\(s.subject) is a new category this period, with \(amount) spent."
        case .balanceDecline:
            guard let start = s.startFormatted, let end = s.endFormatted else { return nil }
            return "Your balance went from \(start) to \(end) over this period."
        case .weekendWeekdaySkew:
            guard let period = s.higherPeriod, let high = s.avgHigherFormatted, let low = s.avgLowerFormatted else { return nil }
            return "You spend more on \(period): \(high) per day versus \(low)."
        case .frequentSmallPurchases:
            guard let count = s.count, let threshold = s.thresholdFormatted, let total = s.totalFormatted else { return nil }
            return "\(count) purchases under \(threshold) added up to \(total)."
        }
    }

    // Dedupes, sorts by magnitude, caps each section, drops unclean text.
    static func build(from signals: [ReportSignal], allowedNumbers: Set<String>? = nil, thresholds: SignalThresholds = .init()) -> [ReportInsight] {
        let ordered = signals.sorted {
            $0.magnitude != $1.magnitude ? $0.magnitude > $1.magnitude : ($0.type.rawValue, $0.subject) < ($1.type.rawValue, $1.subject)
        }
        var seen = Set<String>()
        var perSection: [ReportInsight.Section: Int] = [:]
        var result: [ReportInsight] = []
        for signal in ordered {
            let id = "\(signal.type.rawValue)|\(signal.subject)"
            let section = section(for: signal, thresholds: thresholds)
            let cap = section == .pattern ? maxPatterns : maxAttention
            guard seen.insert(id).inserted, perSection[section, default: 0] < cap,
                  let text = text(for: signal),
                  UIStringValidator.isClean(text, names: [signal.subject], allowedNumbers: allowedNumbers)
            else { continue }
            perSection[section, default: 0] += 1
            result.append(ReportInsight(id: id, text: text, section: section))
        }
        return result
    }
}

nonisolated extension Array where Element == ReportInsight {
    var patterns: [ReportInsight] { filter { $0.section == .pattern } }
    var attention: [ReportInsight] { filter { $0.section == .attention } }
}

// Guards user-facing strings against leaked data.
nonisolated enum UIStringValidator {
    private nonisolated(unsafe) static let absence = /(?i)no other|nothing else|none recorded/

    static func isClean(_ text: String, names: [String] = [], allowedNumbers: Set<String>? = nil) -> Bool {
        var visible = text
        // Proper names like "iPhone Store" are legitimate.
        for name in names.sorted(by: { $0.count > $1.count }) where !name.isEmpty {
            visible = visible.replacingOccurrences(of: name, with: " ", options: .caseInsensitive)
        }
        if visible.contains(/[a-z]+[A-Z][a-zA-Z]*/) { return false }
        if visible.contains("Formatted") || visible.contains(/\b(?:type|subject|key|value|comparison)\s*:/) { return false }
        if let allowedNumbers, !SpendingReportWriter.numbers(in: text).allSatisfy(allowedNumbers.contains) { return false }
        return true
    }

    static func hasFiller(_ text: String) -> Bool {
        text.contains(absence)
    }
}
