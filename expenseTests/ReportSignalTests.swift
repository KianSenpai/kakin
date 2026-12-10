//  ReportSignalTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

struct ReportSignalTests {
    private typealias F = SpendingReportAggregationTests
    private static let cal = F.calendar()
    private static let header = ReportHeader(accountName: "Card", periodLabel: "November 2026", startDate: "1 Nov 2026", endDate: "30 Nov 2026")

    private static func day(_ d: Int, month: Int = 11) -> Date { F.date(2026, month, d, in: cal) }

    private static func report(_ items: [ReportTransaction], now: Date? = nil) -> CurrencyReport? {
        F.build(items, anchor: day(10), calendar: cal, now: now).first
    }

    private static func types(_ report: CurrencyReport?) -> [ReportSignal.Kind] {
        report?.payload.signals.map(\.type) ?? []
    }

    @Test func partialPeriodUsesSameSpanBaseline() throws {
        let report = try #require(Self.report([
            F.tx(5_000, Self.day(3, month: 10)),
            F.tx(9_000, Self.day(20, month: 10)),
            F.tx(6_000, Self.day(3)),
        ], now: F.date(2026, 11, 10, 12, in: Self.cal)))
        let p = report.payload
        #expect(p.period == .init(isPartialPeriod: true, daysElapsed: 10, daysInPeriod: 30))
        #expect(p.vsPreviousPeriod.basis == .sameElapsedDays)
        #expect(p.vsPreviousPeriod.previousTotal == Money.format(5_000, currency: "OMR"))
        #expect(p.vsPreviousPeriod.deltaPercent == 20)
        #expect(report.previousSpentMinor == 5_000)
    }

    @Test func completedPeriodUsesFullBaseline() throws {
        let report = try #require(Self.report([F.tx(5_000, Self.day(3, month: 10)), F.tx(9_000, Self.day(20, month: 10)), F.tx(6_000, Self.day(3))]))
        #expect(!report.payload.period.isPartialPeriod)
        #expect(report.payload.period.daysElapsed == 30)
        #expect(report.payload.vsPreviousPeriod.basis == .fullPeriod)
        #expect(report.payload.vsPreviousPeriod.previousTotal == Money.format(14_000, currency: "OMR"))
    }

    @Test func zeroPreviousOmitsPercentAndChangeSignals() throws {
        let report = try #require(Self.report([F.tx(30_000, Self.day(3))]))
        #expect(report.payload.vsPreviousPeriod.deltaPercent == nil)
        #expect(report.payload.byCategory.first?.previousAmount == nil)
        #expect(report.payload.signals.isEmpty)
        let json = report.payload.json()
        #expect(!json.contains("deltaPercent\""))
    }

    @Test func categoryChangeBoundary() {
        func signals(_ current: Int) -> [ReportSignal.Kind] {
            Self.types(Self.report([F.tx(25_000, Self.day(3, month: 10)), F.tx(current, Self.day(3))]))
        }
        #expect(signals(30_000) == [.categoryChange])
        #expect(signals(29_750).isEmpty)
        #expect(signals(20_000) == [.categoryChange])
    }

    @Test func categoryChangeNeedsMinimumAmount() {
        let report = Self.report([F.tx(1_000, Self.day(3, month: 10)), F.tx(4_000, Self.day(3))])
        #expect(report?.payload.signals.isEmpty == true)
    }

    @Test func sellerConcentrationBoundary() {
        func signals(_ a: Int, _ b: Int, _ c: Int) -> [ReportSignal.Kind] {
            Self.types(Self.report([
                F.tx(a, Self.day(3), seller: "A"), F.tx(b, Self.day(4), seller: "B"), F.tx(c, Self.day(5), seller: "C"),
            ])).filter { $0 == .sellerConcentration }
        }
        #expect(signals(40_000, 30_000, 30_000) == [.sellerConcentration])
        #expect(signals(39_000, 31_000, 30_000).isEmpty)
    }

    @Test func largeTransactionBoundary() {
        let below = Self.report((0..<5).map { F.tx(20_000, Self.day(3 + $0), seller: "S\($0)") })
        #expect(!Self.types(below).contains(.largeTransaction))
        let at = Self.report([F.tx(25_000, Self.day(3), seller: "A")] + (0..<3).map { F.tx(25_000, Self.day(4 + $0), seller: "S\($0)") })
        #expect(Self.types(at).contains(.largeTransaction))
    }

    @Test func frequentSmallPurchasesBoundary() {
        func signals(_ count: Int) -> [ReportSignal.Kind] {
            Self.types(Self.report((0..<count).map { F.tx(1_000, Self.day(3 + $0 % 20), seller: "S\($0)") })).filter { $0 == .frequentSmallPurchases }
        }
        #expect(signals(10) == [.frequentSmallPurchases])
        #expect(signals(9).isEmpty)
        let small = Self.report((0..<10).map { F.tx(1_000, Self.day(3 + $0), seller: "S\($0)") })?.payload.smallPurchases
        #expect(small?.count == 10)
        #expect(small?.thresholdFormatted == Money.format(1_000, currency: "OMR"))
        #expect(small?.totalFormatted == Money.format(10_000, currency: "OMR"))
    }

    @Test func newSellerAndBalanceDecline() throws {
        let report = try #require(Self.report([
            F.tx(10_000, Self.day(3, month: 10), seller: "Old", category: "Food", balance: 100_000),
            F.tx(10_000, Self.day(3), seller: "Old", category: "Food"),
            F.tx(10_000, Self.day(4), seller: "Fresh", category: "Food", balance: 80_000),
        ]))
        let kinds = report.payload.signals.map(\.type)
        #expect(kinds.contains(.newSeller))
        #expect(report.payload.signals.first { $0.type == .newSeller }?.subject == "Fresh")
        #expect(!kinds.contains(.newCategory))
    }

    @Test func signalsAreCappedAndSortedByMagnitude() throws {
        var thresholds = SignalThresholds()
        thresholds.maxSignals = 1
        let interval = ReportPeriodKind.month.interval(containing: Self.day(10), calendar: Self.cal)
        let reports = ReportAggregator.build(
            transactions: [F.tx(25_000, Self.day(3, month: 10)), F.tx(50_000, Self.day(3)), F.tx(1_000, Self.day(4))],
            accountNumber: nil, kind: .month, interval: interval,
            previous: ReportPeriodKind.month.previous(interval, calendar: Self.cal),
            homeCurrency: "OMR", calendar: Self.cal, now: interval.end, thresholds: thresholds
        )
        #expect(reports.first?.payload.signals.count == 1)
        #expect(reports.first?.payload.signals.first?.type == .categoryChange)
    }

    @Test func seriesIsDownsampled() throws {
        let report = try #require(Self.report((0..<30).map { F.tx(1_000 + $0, Self.day(1 + $0), seller: "S\($0)") }))
        #expect((report.payload.series?.points.count ?? 0) <= ReportAggregator.maxPayloadPoints)
        #expect(report.chart.trend.count == 30)
    }

    // MARK: Prompt and validation

    @Test func promptIsComplete() throws {
        let report = try #require(Self.report((0..<12).map { F.tx(1_000 + $0, Self.day(1 + $0), seller: "S\($0)") }))
        let prompt = SpendingReportWriter.prompt(for: report, header: Self.header)
        #expect(prompt.hasPrefix("ACCOUNT: Card\nPERIOD: November 2026 (1 Nov 2026 to 30 Nov 2026)\nCURRENCY: OMR\n\nDATA:\n{"))
        #expect(prompt.hasSuffix("Write the report for the data above."))
        #expect(prompt.contains("EXAMPLE OUTPUT"))
        #expect(!prompt.contains("Produce:"))
        #expect(prompt.count < SpendingReportWriter.maxPromptCharacters)
        #expect(SpendingReportWriter.example.count < 600)
    }

    @Test func promptTrimsWhenOverBudget() throws {
        let items = (0..<400).map { F.tx(1_000 + $0, Self.day(1 + $0 % 28), seller: "A long seller name number \($0 % 40)", category: "Category with a long name \($0 % 20)") }
        let report = try #require(Self.report(items))
        #expect(SpendingReportWriter.prompt(for: report, header: Self.header).count < SpendingReportWriter.maxPromptCharacters)
        #expect(report.payload.trimmed(3).topSellers.count == 3)
    }

    @Test func validatorAcceptsPayloadNumbersAndRejectsInvented() throws {
        let report = try #require(Self.report([F.tx(12_500, Self.day(3), seller: "Carrefour", category: "Groceries"), F.tx(3_250, Self.day(4), seller: "Lulu", category: "Food")]))
        let p = report.payload
        let allowed = SpendingReportWriter.allowedNumbers(report: report, header: Self.header)
        #expect(SpendingReportWriter.isGrounded("Groceries was \(p.byCategory[0].amount), \(p.byCategory[0].sharePercent)% of spending.", allowed: allowed))
        #expect(!SpendingReportWriter.isGrounded("Groceries was OMR 99.999.", allowed: allowed))
        #expect(!SpendingReportWriter.isGrounded("That is 73% of spending.", allowed: allowed))
    }

    @Test func numbersHandleSeparatorsAndSuffixes() {
        #expect(SpendingReportWriter.numbers(in: "1,250.500 OMR") == ["1250.500"])
        #expect(SpendingReportWriter.numbers(in: "OMR 3.250, up 22%.") == ["3.250", "22"])
        #expect(SpendingReportWriter.numbers(in: "OMR\u{00A0}12.500") == ["12.500"])
    }

    @Test func unknownNamesAreRejected() throws {
        let report = try #require(Self.report([F.tx(12_500, Self.day(3), seller: "Carrefour", category: "Groceries"), F.tx(3_250, Self.day(4), seller: "Lulu", category: "Food")]))
        let fallback = SpendingReportWriter.template(for: report)
        let draft = ReportDraft(
            headline: fallback.headline,
            topCategoryInsight: "Fuel led the spending.",
            topSellersInsight: "Carrefour was the top seller.",
            trendInsight: nil
        )
        let result = SpendingReportWriter.check(draft, report: report, header: Self.header, fallback: fallback)
        #expect(result.rejected == ["topCategoryInsight"])
        #expect(result.narrative.topCategoryInsight == fallback.topCategoryInsight)
        #expect(result.narrative.topSellersInsight == "Carrefour was the top seller.")
    }
}
