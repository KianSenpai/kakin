//
//  SpendingReportWriter.swift
//  expense
//

import Foundation
import FoundationModels
import NaturalLanguage

@Generable
nonisolated struct SpendingReport {
    @Guide(description: "1 sentence")
    var headline: String
    @Guide(description: "max 2 sentences")
    var topCategoryInsight: String
    @Guide(description: "max 2 sentences")
    var topSellersInsight: String
    @Guide(description: "max 2 sentences")
    var trendInsight: String
    @Guide(.maximumCount(3))
    var behaviourNotes: [String]
    @Guide(.maximumCount(2))
    var attentionPoints: [String]
}

/// The model's raw output as plain values, before validation.
nonisolated struct ReportDraft: Sendable, Equatable {
    var headline: String
    var topCategoryInsight: String
    var topSellersInsight: String
    var trendInsight: String
    var behaviourNotes: [String]
    var attentionPoints: [String]
}

/// The text shown in a report section, from the model or from templates.
nonisolated struct ReportNarrative: Sendable, Equatable {
    var headline: String
    var topCategoryInsight: String
    var topSellersInsight: String
    /// Nil when there are too few transactions for a trend.
    var trendInsight: String?
    var behaviourNotes: [String]
    var attentionPoints: [String]
    /// True when at least one field came from the on-device model.
    var usedModel: Bool
}

/// Header details shared by the prompt and the report screen.
nonisolated struct ReportHeader: Sendable, Equatable {
    var accountName: String
    var periodLabel: String
    var startDate: String
    var endDate: String
}

nonisolated enum SpendingReportWriter {
    static let instructions = """
        You are a personal finance analyst writing a short spending report for one user.

        RULES:
        - Use ONLY the figures in the provided JSON. Never calculate, estimate, round differently, or invent numbers.
        - Copy amounts exactly as given in the "formatted" fields.
        - Never mix currencies. Discuss each currency separately.
        - If a field is null or missing, skip it. Do not speculate.
        - State observations. Do not give moral judgment, financial products, or investment advice.
        - Tone: neutral, direct, concise. No greetings, no emojis, no filler.
        - Each text field must stay within its stated sentence limit.
        - Refer to categories and sellers exactly as named in the data.
        """

    static let timeout: Duration = .seconds(20)
    /// Roughly 2,500 tokens at about 3.5 characters per token.
    static let maxPromptCharacters = 8_750

    static func prompt(for report: CurrencyReport, header: ReportHeader) -> String {
        """
        Write a spending report from this data.

        ACCOUNT: \(header.accountName)
        PERIOD: \(header.periodLabel) (\(header.startDate) to \(header.endDate))
        CURRENCY: \(report.currency)

        DATA:
        \(report.payload.json())

        Produce:
        1. headline: 1 sentence. Total spent and comparison to previous period.
        2. topCategoryInsight: 2 sentences. Highest category, its amount and share.
        3. topSellersInsight: 2 sentences. Top sellers by amount.
        4. trendInsight: 2 sentences. Direction of spending over the period, with the peak day/week/month.
        5. behaviourNotes: up to 3 short observations. Examples: weekday vs weekend pattern, a largest single transaction, frequent small purchases, balance movement.
        6. attentionPoints: up to 2 items. Only factual flags from the data, such as a category up sharply versus the previous period or a balance trending down.
        """
    }

    /// Writes the narrative for one section. Uses the model when available and falls back to templates field by field.
    static func narrative(for report: CurrencyReport, header: ReportHeader) async -> ReportNarrative {
        let fallback = template(for: report)
        guard AIEngine.isAvailable, !Task.isCancelled else { return fallback }

        let prompt = prompt(for: report, header: header)
        guard prompt.count <= maxPromptCharacters,
              let generated = await generate(prompt: prompt)
        else { return fallback }

        return validated(generated, report: report, header: header, fallback: fallback)
    }

    /// Runs one guided generation with a timeout. Any error, including cancellation, returns nil.
    private static func generate(prompt: String) async -> ReportDraft? {
        await withTaskGroup(of: ReportDraft?.self) { group in
            group.addTask {
                let session = LanguageModelSession(instructions: instructions)
                guard let report = try? await session.respond(to: prompt, generating: SpendingReport.self).content else { return nil }
                return ReportDraft(
                    headline: report.headline,
                    topCategoryInsight: report.topCategoryInsight,
                    topSellersInsight: report.topSellersInsight,
                    trendInsight: report.trendInsight,
                    behaviourNotes: report.behaviourNotes,
                    attentionPoints: report.attentionPoints
                )
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // MARK: Validation

    /// Keeps a model field only if every number in it appears in the input data. Otherwise uses the template.
    static func validated(_ generated: ReportDraft, report: CurrencyReport, header: ReportHeader, fallback: ReportNarrative) -> ReportNarrative {
        let allowed = allowedNumbers(report: report, header: header)
        var usedModel = false

        func pick(_ text: String, sentences: Int, _ fallback: String) -> String {
            let text = limit(text.trimmingCharacters(in: .whitespacesAndNewlines), sentences: sentences)
            guard !text.isEmpty, isGrounded(text, allowed: allowed) else { return fallback }
            usedModel = true
            return text
        }

        func pick(_ items: [String], max: Int, _ fallback: [String]) -> [String] {
            let items = items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(max)
            guard !items.isEmpty, items.allSatisfy({ isGrounded($0, allowed: allowed) }) else { return fallback }
            usedModel = true
            return Array(items)
        }

        let trend: String? = report.hasTrend
            ? pick(generated.trendInsight, sentences: 2, fallback.trendInsight ?? "")
            : nil

        return ReportNarrative(
            headline: pick(generated.headline, sentences: 1, fallback.headline),
            topCategoryInsight: pick(generated.topCategoryInsight, sentences: 2, fallback.topCategoryInsight),
            topSellersInsight: pick(generated.topSellersInsight, sentences: 2, fallback.topSellersInsight),
            trendInsight: trend,
            behaviourNotes: pick(generated.behaviourNotes, max: 3, fallback.behaviourNotes),
            attentionPoints: pick(generated.attentionPoints, max: 2, fallback.attentionPoints),
            usedModel: usedModel
        )
    }

    /// Numbers that may appear in model text: every number inside the formatted fields and the header.
    static func allowedNumbers(report: CurrencyReport, header: ReportHeader) -> Set<String> {
        let sources = report.payload.groundingValues + [header.periodLabel, header.startDate, header.endDate, header.accountName]
        return Set(sources.flatMap(numbers(in:)))
    }

    static func isGrounded(_ text: String, allowed: Set<String>) -> Bool {
        numbers(in: text).allSatisfy(allowed.contains)
    }

    /// Numeric tokens with grouping separators removed, e.g. "OMR 1,250.500" → ["1250.500"].
    static func numbers(in text: String) -> [String] {
        let grouping = Locale.current.groupingSeparator ?? ","
        return text.matches(of: /\d+(?:[.,\u{066B}\u{066C}\u{00A0}\u{202F}]\d+)*/).map { match in
            var token = String(match.output)
            for separator in Set([grouping, ",", "\u{066C}", "\u{00A0}", "\u{202F}"]) where separator != (Locale.current.decimalSeparator ?? ".") {
                token = token.replacingOccurrences(of: separator, with: "")
            }
            return token
        }
    }

    /// Keeps at most `sentences` sentences. Uses NaturalLanguage so "OMR 3.250" isn't split.
    static func limit(_ text: String, sentences: Int) -> String {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        let ranges = tokenizer.tokens(for: text.startIndex..<text.endIndex)
        guard ranges.count > sentences, let last = ranges.prefix(sentences).last else { return text }
        return String(text[text.startIndex..<last.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Templates

    /// Deterministic sentences built from the same data, so the report is complete without the model.
    static func template(for report: CurrencyReport) -> ReportNarrative {
        let p = report.payload
        let totals = p.totals
        let vs = p.vsPreviousPeriod

        let purchases = totals.txCount == 1 ? "1 purchase" : "\(totals.txCount) purchases"
        var headline = "You spent \(totals.spentFormatted) across \(purchases)"
        switch (vs.direction, vs.deltaPercent) {
        case (.flat, _):
            headline += ", the same as the previous period."
        case (.up, let percent?):
            headline += ", \(percent)% more than the previous period."
        case (.down, let percent?):
            headline += ", \(abs(percent))% less than the previous period."
        case (_, nil):
            headline += ", with no spending in the previous period."
        }

        var category = "No category stood out."
        if let top = p.byCategory.first {
            category = "\(top.name) was the largest category at \(top.amount), \(top.sharePercent)% of spending."
            if p.byCategory.count > 1 {
                let next = p.byCategory[1]
                category += " \(next.name) followed at \(next.amount)."
            }
        }

        var sellers = "No seller names were recorded in this period."
        if let first = p.topSellers.first {
            sellers = "\(first.name) was the top seller at \(first.amount) over \(first.count == 1 ? "1 purchase" : "\(first.count) purchases")."
            let others = p.topSellers.dropFirst().prefix(2).map { "\($0.name) (\($0.amount))" }
            if !others.isEmpty {
                sellers += " Next were \(ListFormatter.localizedString(byJoining: others))."
            }
        }

        var trend: String?
        if report.hasTrend, let series = p.series {
            let points = report.chart.trend
            let half = points.count / 2
            let early = points.prefix(half).reduce(0) { $0 + $1.amountMinor }
            let late = points.dropFirst(half).reduce(0) { $0 + $1.amountMinor }
            let direction = late > early
                ? "Spending was higher in the second half of the period than in the first."
                : late < early
                    ? "Spending was lower in the second half of the period than in the first."
                    : "Spending was even across the period."
            trend = series.peak.map { "Spending peaked on \($0.label) at \($0.amount). " + direction } ?? direction
        }

        var notes: [String] = []
        if let largest = totals.largestTx, totals.txCount > 1 {
            notes.append("The largest single purchase was \(largest.amount) at \(largest.seller) on \(largest.date).")
        }
        if let weekday = p.weekdayVsWeekend.weekdayAvg, let weekend = p.weekdayVsWeekend.weekendAvg {
            notes.append("Daily spending averaged \(weekday) on weekdays and \(weekend) on weekends.")
        }
        if let balance = p.balance {
            notes.append("The balance moved from \(balance.start) to \(balance.end).")
        }
        if notes.count < 3 {
            notes.append("The average purchase was \(totals.avgTx).")
        }

        var attention: [String] = []
        for item in p.byCategory where attention.count < 2 {
            if let delta = item.deltaPercentVsPrev, delta >= 25, item.sharePercent >= 10 {
                attention.append("\(item.name) is up \(delta)% versus the previous period.")
            }
        }
        if p.balance != nil, let end = report.chart.balanceEndMinor, let start = report.chart.balanceStartMinor, end < start, attention.count < 2 {
            attention.append("The balance went down by \(Money.format(start - end, currency: p.currency)) over the period.")
        }

        return ReportNarrative(
            headline: headline,
            topCategoryInsight: category,
            topSellersInsight: sellers,
            trendInsight: trend,
            behaviourNotes: Array(notes.prefix(3)),
            attentionPoints: attention,
            usedModel: false
        )
    }
}
