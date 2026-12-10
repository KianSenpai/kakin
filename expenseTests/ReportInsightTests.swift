//  ReportInsightTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

struct ReportInsightTests {
    private typealias F = SpendingReportAggregationTests
    private static let cal = F.calendar()
    private static func money(_ minor: Int) -> String { Money.format(minor, currency: "OMR") }

    private static func signal(_ type: ReportSignal.Kind, _ subject: String, _ magnitude: Double, _ build: (inout ReportSignal) -> Void = { _ in }) -> ReportSignal {
        var s = ReportSignal(type: type, subject: subject, magnitude: magnitude)
        build(&s)
        return s
    }

    private static func seller(_ subject: String = "Ministry Of Commerce", _ m: Double = 0.41) -> ReportSignal {
        signal(.sellerConcentration, subject, m) {
            $0.shareFormatted = "41%"; $0.totalFormatted = money(138_740); $0.periodTotalFormatted = money(338_400)
        }
    }

    private static func categoryChange(_ direction: ReportPayload.Direction, percent: Int, _ m: Double = 0.5) -> ReportSignal {
        signal(.categoryChange, "Groceries", m) {
            $0.direction = direction; $0.currentFormatted = money(150_000); $0.previousFormatted = money(100_000); $0.changePercentFormatted = "\(percent)%"
        }
    }

    private static let balance = signal(.balanceDecline, "Balance", 0.3) { $0.startFormatted = money(500_000); $0.endFormatted = money(350_000) }

    // MARK: Templates

    @Test func templatesRenderPlainSentences() {
        let cases: [(ReportSignal, String)] = [
            (Self.seller(), "41% of your spending went to Ministry Of Commerce (\(Self.money(138_740)) of \(Self.money(338_400)))."),
            (Self.signal(.largeTransaction, "Lulu", 0.3) { $0.amountFormatted = Self.money(90_500); $0.shareOfTotalFormatted = "27%"; $0.dateLabel = "3 Nov 2026" },
             "Your largest purchase was \(Self.money(90_500)) at Lulu on 3 Nov 2026, 27% of the period total."),
            (Self.categoryChange(.up, percent: 50), "You spent more on Groceries than last period: \(Self.money(150_000)) versus \(Self.money(100_000))."),
            (Self.categoryChange(.down, percent: 30), "You spent less on Groceries than last period: \(Self.money(150_000)) versus \(Self.money(100_000))."),
            (Self.signal(.newSeller, "Fresh", 0.2) { $0.amountFormatted = Self.money(12_000) }, "Fresh is new this period, with \(Self.money(12_000)) spent."),
            (Self.signal(.newCategory, "Travel", 0.2) { $0.amountFormatted = Self.money(12_000) }, "Travel is a new category this period, with \(Self.money(12_000)) spent."),
            (Self.balance, "Your balance went from \(Self.money(500_000)) to \(Self.money(350_000)) over this period."),
            (Self.signal(.weekendWeekdaySkew, "Weekend", 0.4) { $0.higherPeriod = "weekends"; $0.avgHigherFormatted = Self.money(21_500); $0.avgLowerFormatted = Self.money(12_300) },
             "You spend more on weekends: \(Self.money(21_500)) per day versus \(Self.money(12_300))."),
            (Self.signal(.frequentSmallPurchases, "Small purchases", 0.4) { $0.count = 12; $0.thresholdFormatted = Self.money(1_000); $0.totalFormatted = Self.money(9_000) },
             "12 purchases under \(Self.money(1_000)) added up to \(Self.money(9_000))."),
        ]
        for (signal, expected) in cases {
            #expect(ReportInsights.text(for: signal) == expected)
            #expect(UIStringValidator.isClean(expected, names: [signal.subject]), "\(expected)")
            #expect(expected.split(separator: " ").count < 25)
        }
    }

    @Test func incompleteSignalProducesNoText() {
        #expect(ReportInsights.text(for: Self.signal(.newSeller, "Fresh", 0.2)) == nil)
    }

    // MARK: Sections, dedup and caps

    @Test func everyTypeMapsToOneSection() {
        #expect(ReportInsights.section(for: Self.balance) == .attention)
        #expect(ReportInsights.section(for: Self.categoryChange(.up, percent: 25)) == .attention)
        #expect(ReportInsights.section(for: Self.categoryChange(.up, percent: 24)) == .pattern)
        #expect(ReportInsights.section(for: Self.categoryChange(.down, percent: 60)) == .pattern)
        for type in [ReportSignal.Kind.sellerConcentration, .largeTransaction, .weekendWeekdaySkew, .frequentSmallPurchases, .newSeller, .newCategory] {
            #expect(ReportInsights.section(for: Self.signal(type, "x", 0.1)) == .pattern)
        }
    }

    @Test func duplicateTypeAndSubjectProduceOneInsight() {
        let insights = ReportInsights.build(from: [Self.seller(), Self.seller(), Self.balance])
        #expect(insights.filter { $0.id.hasPrefix("sellerConcentration") }.count == 1)
        #expect(Set(insights.map(\.id)).count == insights.count)
    }

    @Test func capsApplyAfterSorting() {
        let patterns = (1...5).map { Self.seller("Shop \($0)", Double($0) / 10) }
        let attention = [Self.categoryChange(.up, percent: 40, 0.9), Self.balance, Self.signal(.categoryChange, "Fuel", 0.1) {
            $0.direction = .up; $0.currentFormatted = Self.money(30_000); $0.previousFormatted = Self.money(10_000); $0.changePercentFormatted = "200%"
        }]
        let insights = ReportInsights.build(from: patterns + attention)
        #expect(insights.patterns.count == 3)
        #expect(insights.attention.count == 2)
        #expect(insights.patterns.first?.id == "sellerConcentration|Shop 5")
        #expect(insights.attention.first?.id == "categoryChange|Groceries")
    }

    @Test func emptySignalsGiveNoSections() {
        let insights = ReportInsights.build(from: [])
        #expect(insights.patterns.isEmpty && insights.attention.isEmpty)
    }

    // MARK: Validator

    @Test func validatorRejectsLeakedStrings() {
        let leaks = [
            "Ministry Of Commerce: comparisonFormatted: OMR 138.740, subject: Ministry Of Commerce, type: sellerConcentration",
            "Spent 12 on comparisonFormatted",
            "type: sellerConcentration",
            "subject: Ministry Of Commerce",
            "Top seller was valueFormatted today.",
        ]
        for leak in leaks { #expect(!UIStringValidator.isClean(leak, names: ["Ministry Of Commerce"]), "\(leak)") }
    }

    @Test func validatorAllowsMixedCaseNamesAndRejectsInventedNumbers() {
        #expect(UIStringValidator.isClean("You spent more at iPhone Store.", names: ["iPhone Store"]))
        #expect(!UIStringValidator.isClean("You spent more at iPhone Store.", names: []))
        #expect(!UIStringValidator.isClean("You spent \(Self.money(1_000)).", allowedNumbers: ["5"]))
        #expect(UIStringValidator.isClean("You spent \(Self.money(1_000)).", allowedNumbers: Set(SpendingReportWriter.numbers(in: Self.money(1_000)))))
    }

    @Test func fillerSentencesAreDetected() {
        #expect(UIStringValidator.hasFiller("So far, no other peaks recorded."))
        #expect(UIStringValidator.hasFiller("Nothing else stood out."))
        #expect(UIStringValidator.hasFiller("None recorded."))
        #expect(!UIStringValidator.hasFiller("Spending peaked on 12 Nov."))
    }

    @Test func generatedFillerIsRejectedByCheck() throws {
        let report = try #require(F.build([F.tx(12_500, F.date(2026, 11, 3, in: Self.cal), seller: "Carrefour", category: "Groceries"),
                                           F.tx(3_250, F.date(2026, 11, 4, in: Self.cal), seller: "Lulu", category: "Food")],
                                          anchor: F.date(2026, 11, 10, in: Self.cal), calendar: Self.cal).first)
        let fallback = SpendingReportWriter.template(for: report)
        let header = ReportHeader(accountName: "Card", periodLabel: "November 2026", startDate: "1 Nov 2026", endDate: "30 Nov 2026")
        let draft = ReportDraft(headline: fallback.headline, topCategoryInsight: "Groceries led the spending. No other categories recorded.",
                                topSellersInsight: fallback.topSellersInsight, trendInsight: nil)
        let result = SpendingReportWriter.check(draft, report: report, header: header, fallback: fallback)
        #expect(result.rejected == ["topCategoryInsight"])
    }

    // MARK: Regression

    @Test func ministryOfCommerceRegression() throws {
        let day = { F.date(2026, 11, $0, in: Self.cal) }
        let report = try #require(F.build([
            F.tx(90_500, day(3), seller: "Ministry Of Commerce", category: nil),
            F.tx(48_240, day(4), seller: "Ministry Of Commerce", category: nil),
            F.tx(66_553, day(5), seller: "Shop A", category: nil),
            F.tx(66_553, day(6), seller: "Shop B", category: nil),
            F.tx(66_554, day(9), seller: "Shop C", category: nil),
        ], anchor: day(10), calendar: Self.cal).first)

        #expect(report.payload.signals.contains { $0.type == .sellerConcentration && $0.shareFormatted == "41%" })
        let insights = SpendingReportWriter.template(for: report).insights
        #expect(insights.attention.isEmpty)
        #expect(insights.patterns.map(\.text) == [
            "41% of your spending went to Ministry Of Commerce (\(Self.money(138_740)) of \(Self.money(338_400))).",
            "Your largest purchase was \(Self.money(90_500)) at Ministry Of Commerce on \(ReportFormat.day(day(3), calendar: Self.cal)), 27% of the period total.",
        ])
    }

    @Test func promptNoLongerContainsSignals() throws {
        let day = { F.date(2026, 11, $0, in: Self.cal) }
        let report = try #require(F.build([F.tx(90_500, day(3), seller: "A"), F.tx(10_000, day(4), seller: "A"), F.tx(5_000, day(5), seller: "B")],
                                          anchor: day(10), calendar: Self.cal).first)
        #expect(!report.payload.signals.isEmpty)
        let json = report.payload.json()
        #expect(!json.contains("signals") && !json.contains("sellerConcentration"))
    }
}
