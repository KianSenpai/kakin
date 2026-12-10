//  SpendingReportWriter.swift
//  expense

import Foundation
import FoundationModels
import NaturalLanguage
import os

@Generable
nonisolated struct SpendingReport {
    @Guide(description: "Total spent and change vs baseline. One sentence.")
    var headline: String
    @Guide(description: "Top category, amount, share, change. Max two sentences.")
    var topCategoryInsight: String
    @Guide(description: "Top sellers by amount with share. Max two sentences. Empty if no sellers.")
    var topSellersInsight: String?
    @Guide(description: "Spending direction and peak. Max two sentences. Empty if no series.")
    var trendInsight: String?
}

nonisolated struct ReportDraft: Sendable, Equatable {
    var headline: String
    var topCategoryInsight: String
    var topSellersInsight: String?
    var trendInsight: String?
}

nonisolated struct ReportNarrative: Sendable, Equatable {
    var headline: String
    var topCategoryInsight: String
    var topSellersInsight: String
    var trendInsight: String?
    var insights: [ReportInsight]
    var usedModel: Bool

    var patterns: [ReportInsight] { insights.patterns }
    var attention: [ReportInsight] { insights.attention }
}

nonisolated struct ReportHeader: Sendable, Equatable {
    var accountName: String
    var periodLabel: String
    var startDate: String
    var endDate: String
}

nonisolated enum SpendingReportWriter {
    static let instructions = """
        You write a short spending report from a JSON summary. All numbers are precomputed.

        RULES:
        - Quote amounts and percentages exactly as they appear in the "...Formatted" fields and formatted strings.
        - Every sentence states: what happened, how large, and compared to what.
        - Use only fields present and non-null. Leave a field empty when the data has no signal for it.
        - If isPartialPeriod is true, describe totals as "so far" and use only the provided pace comparison.
        - Use category and seller names exactly as given.
        - Describe only what the data shows. Do not state what is absent.
        - Describe facts. Omit advice, judgment, and predictions.
        - Tone: neutral, direct, no greeting.
        """

    static let timeout: Duration = .seconds(20)
    static let maxPromptCharacters = 8_750

    static let example = """
        EXAMPLE OUTPUT (format only, never reuse its values):
        headline: You spent OMR 412.350 so far, 18% more than the same days last month.
        topCategoryInsight: Groceries led at OMR 150.200, 36% of spending, up 22% from OMR 123.100.
        topSellersInsight: Carrefour was top at OMR 98.400 (24%), then Lulu at OMR 61.250 (15%).
        trendInsight: Spending peaked on 12 Nov at OMR 64.000.
        """

    private static let log = Logger(subsystem: "expense", category: "report")

    static func prompt(for report: CurrencyReport, header: ReportHeader) -> String {
        var text = ""
        for level in 0...3 {
            text = render(report.payload.trimmed(level), header: header)
            if text.count <= maxPromptCharacters { break }
        }
        return text
    }

    private static func render(_ payload: ReportPayload, header: ReportHeader) -> String {
        """
        ACCOUNT: \(header.accountName)
        PERIOD: \(header.periodLabel) (\(header.startDate) to \(header.endDate))
        CURRENCY: \(payload.currency)

        DATA:
        \(payload.json())

        \(example)

        Write the report for the data above.
        """
    }

    static func narrative(for report: CurrencyReport, header: ReportHeader) async -> ReportNarrative {
        let fallback = template(for: report)
        guard AIEngine.isAvailable, !Task.isCancelled else { return fallback }

        let prompt = prompt(for: report, header: header)
        guard prompt.count <= maxPromptCharacters,
              let generated = await generate(prompt: prompt, options: GenerationOptions(sampling: .greedy))
        else { return fallback }

        var result = check(generated, report: report, header: header, fallback: fallback)
        if !result.rejected.isEmpty {
            log.notice("rejected fields: \(result.rejected.joined(separator: ","), privacy: .public)")
            if let retried = await generate(prompt: prompt, options: GenerationOptions(temperature: 0.2)) {
                let second = check(retried, report: report, header: header, fallback: fallback)
                log.notice("retry rejected: \(second.rejected.joined(separator: ","), privacy: .public)")
                if second.rejected.count <= result.rejected.count { result = second }
            }
        }
        return result.narrative
    }

    private static func generate(prompt: String, options: GenerationOptions) async -> ReportDraft? {
        await withTaskGroup(of: ReportDraft?.self) { group in
            group.addTask {
                let session = LanguageModelSession(instructions: instructions)
                guard let report = try? await session.respond(to: prompt, generating: SpendingReport.self, options: options).content else { return nil }
                return ReportDraft(
                    headline: report.headline,
                    topCategoryInsight: report.topCategoryInsight,
                    topSellersInsight: report.topSellersInsight,
                    trendInsight: report.trendInsight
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

    static func validated(_ generated: ReportDraft, report: CurrencyReport, header: ReportHeader, fallback: ReportNarrative) -> ReportNarrative {
        check(generated, report: report, header: header, fallback: fallback).narrative
    }

    struct Check {
        var narrative: ReportNarrative
        var rejected: [String]
    }

    static func check(_ generated: ReportDraft, report: CurrencyReport, header: ReportHeader, fallback: ReportNarrative) -> Check {
        let allowed = allowedNumbers(report: report, header: header)
        var usedModel = false
        var rejected: [String] = []
        let knownNames = report.payload.byCategory.map(\.name) + report.payload.topSellers.map(\.name)

        func pick(_ field: String, _ raw: String?, sentences: Int, names: [String] = [], _ fallback: String) -> String {
            let text = limit((raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines), sentences: sentences)
            guard !text.isEmpty else { return fallback }
            let named = names.isEmpty || names.contains { text.localizedCaseInsensitiveContains($0) }
            let clean = UIStringValidator.isClean(text, names: knownNames) && !UIStringValidator.hasFiller(text)
            guard isGrounded(text, allowed: allowed), named, clean else {
                rejected.append(field)
                return fallback
            }
            usedModel = true
            return text
        }

        let trend: String? = report.hasTrend
            ? pick("trendInsight", generated.trendInsight, sentences: 2, fallback.trendInsight ?? "")
            : nil

        let narrative = ReportNarrative(
            headline: pick("headline", generated.headline, sentences: 1, fallback.headline),
            topCategoryInsight: pick("topCategoryInsight", generated.topCategoryInsight, sentences: 2, names: report.payload.byCategory.map(\.name), fallback.topCategoryInsight),
            topSellersInsight: pick("topSellersInsight", generated.topSellersInsight, sentences: 2, names: report.payload.topSellers.map(\.name), fallback.topSellersInsight),
            trendInsight: trend,
            insights: fallback.insights,
            usedModel: usedModel
        )
        return Check(narrative: narrative, rejected: rejected)
    }

    static func allowedNumbers(report: CurrencyReport, header: ReportHeader) -> Set<String> {
        let sources = report.payload.groundingValues + [header.periodLabel, header.startDate, header.endDate, header.accountName]
        return Set(sources.flatMap(numbers(in:)))
    }

    static func isGrounded(_ text: String, allowed: Set<String>) -> Bool {
        numbers(in: text).allSatisfy(allowed.contains)
    }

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

    static func limit(_ text: String, sentences: Int) -> String {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        let ranges = tokenizer.tokens(for: text.startIndex..<text.endIndex)
        guard ranges.count > sentences, let last = ranges.prefix(sentences).last else { return text }
        return String(text[text.startIndex..<last.upperBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Templates

    static func template(for report: CurrencyReport) -> ReportNarrative {
        let p = report.payload
        let totals = p.totals
        let vs = p.vsPreviousPeriod

        let purchases = totals.txCount == 1 ? "1 purchase" : "\(totals.txCount) purchases"
        let partial = p.period.isPartialPeriod
        let baseline = vs.basis == .sameElapsedDays ? "the same days of the previous period" : "the previous period"
        var headline = "You spent \(totals.spentFormatted)\(partial ? " so far" : "") across \(purchases)"
        switch (vs.direction, vs.deltaPercent) {
        case (.flat, _):
            headline += ", the same as \(baseline)."
        case (.up, let percent?):
            headline += ", \(percent)% more than \(baseline)."
        case (.down, let percent?):
            headline += ", \(abs(percent))% less than \(baseline)."
        case (_, nil):
            headline += ", with no spending in \(baseline)."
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

        return ReportNarrative(
            headline: headline,
            topCategoryInsight: category,
            topSellersInsight: sellers,
            trendInsight: trend,
            insights: ReportInsights.build(from: p.signals, allowedNumbers: Set(p.insightValues.flatMap(numbers(in:)))),
            usedModel: false
        )
    }
}

extension ReportPayload {
    // Shrinks payload for tight prompt budgets.
    func trimmed(_ level: Int) -> ReportPayload {
        var copy = self
        if level >= 1 { copy.series?.points = [] }
        if level >= 2 {
            copy.topSellers = Array(topSellers.prefix(3))
            copy.byCategory = Array(byCategory.prefix(3))
        }
        return copy
    }
}
