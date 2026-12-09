//
//  SpendingReportTests.swift
//  expenseTests
//

import Foundation
import PDFKit
import SwiftUI
import Testing
@testable import expense

/// Fixed fixtures for the spending report aggregation and validation.
struct SpendingReportAggregationTests {

    // MARK: Fixtures

    static func calendar(_ zone: String = "Asia/Muscat", locale: String = "en_US", firstWeekday: Int? = nil) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        calendar.locale = Locale(identifier: locale)
        if let firstWeekday { calendar.firstWeekday = firstWeekday }
        return calendar
    }

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func tx(_ minor: Int, _ date: Date, currency: String = "OMR", seller: String? = "Shop", category: String? = "Food",
                   account: String? = "ACC1", kind: EntryKind = .debit, balance: Int? = nil) -> ReportTransaction {
        ReportTransaction(amountMinor: minor, currency: currency, date: date, kind: kind, accountNumber: account,
                          seller: seller, category: category, balanceMinor: balance)
    }

    static func build(_ transactions: [ReportTransaction], kind: ReportPeriodKind = .month, anchor: Date, account: String? = nil,
                      calendar: Calendar, now: Date? = nil) -> [CurrencyReport] {
        let interval = kind.interval(containing: anchor, calendar: calendar)
        return ReportAggregator.build(
            transactions: transactions,
            accountNumber: account,
            kind: kind,
            interval: interval,
            previous: kind.previous(interval, calendar: calendar),
            homeCurrency: "OMR",
            calendar: calendar,
            now: now ?? interval.end
        )
    }

    // MARK: Totals

    @Test func emptyPeriodHasNoSections() {
        let cal = Self.calendar()
        let anchor = Self.date(2026, 11, 15, in: cal)
        // Only spending in the previous month, and income in this one.
        let reports = Self.build([
            Self.tx(5000, Self.date(2026, 10, 3, in: cal)),
            Self.tx(9000, Self.date(2026, 11, 3, in: cal), kind: .credit),
            Self.tx(9000, Self.date(2026, 11, 4, in: cal), kind: .transfer),
        ], anchor: anchor, calendar: cal)
        #expect(reports.isEmpty)
    }

    @Test func singleTransaction() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 15, in: cal)
        let report = try #require(Self.build([Self.tx(3250, day, seller: "Royal Food Court LLC")], anchor: day, calendar: cal).first)
        let p = report.payload
        #expect(report.spentMinor == 3250)
        #expect(p.totals.spent == Decimal(string: "3.25"))
        #expect(p.totals.spentFormatted == Money.format(3250, currency: "OMR"))
        #expect(p.totals.txCount == 1)
        #expect(p.totals.avgTx == Money.format(3250, currency: "OMR"))
        #expect(p.totals.largestTx?.seller == "Royal Food Court LLC")
        #expect(p.vsPreviousPeriod.direction == .up)
        #expect(p.vsPreviousPeriod.deltaPercent == nil)
        #expect(p.byCategory.first?.sharePercent == 100)
        // Fewer than three purchases: no trend.
        #expect(p.series == nil)
        #expect(!report.hasTrend)
        let narrative = SpendingReportWriter.template(for: report)
        #expect(narrative.trendInsight == nil)
    }

    @Test func averageUsesExactRounding() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 15, in: cal)
        // 1000 / 3 = 333.33… → 333; 2000 / 3 = 666.66… → 667.
        let a = try #require(Self.build([Self.tx(400, day), Self.tx(300, day), Self.tx(300, day)], anchor: day, calendar: cal).first)
        #expect(a.payload.totals.avgTx == Money.format(333, currency: "OMR"))
        let b = try #require(Self.build([Self.tx(1000, day), Self.tx(500, day), Self.tx(500, day)], anchor: day, calendar: cal).first)
        #expect(b.payload.totals.avgTx == Money.format(667, currency: "OMR"))
    }

    @Test func multiCurrencyNeverSums() {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 10, in: cal)
        let reports = Self.build([
            Self.tx(100_000, day, currency: "USD"),
            Self.tx(2_000, day, currency: "OMR"),
            Self.tx(50_000, day, currency: "USD"),
        ], anchor: day, calendar: cal)
        #expect(reports.map(\.currency) == ["OMR", "USD"])
        #expect(reports[0].spentMinor == 2_000)
        #expect(reports[1].spentMinor == 150_000)
        #expect(reports[1].payload.totals.spentFormatted == Money.format(150_000, currency: "USD"))
    }

    @Test func comparesWithPreviousPeriod() throws {
        let cal = Self.calendar()
        let report = try #require(Self.build([
            Self.tx(10_000, Self.date(2026, 10, 5, in: cal), category: "Food"),
            Self.tx(15_000, Self.date(2026, 11, 5, in: cal), category: "Food"),
        ], anchor: Self.date(2026, 11, 20, in: cal), calendar: cal).first)
        #expect(report.previousSpentMinor == 10_000)
        #expect(report.payload.vsPreviousPeriod.direction == .up)
        #expect(report.payload.vsPreviousPeriod.deltaPercent == 50)
        #expect(report.payload.vsPreviousPeriod.deltaAmount == "+" + Money.format(5_000, currency: "OMR"))
        #expect(report.payload.byCategory.first?.deltaPercentVsPrev == 50)
    }

    // MARK: Boundaries

    @Test func periodBoundariesAreHalfOpen() throws {
        let cal = Self.calendar()
        let anchor = Self.date(2026, 11, 15, in: cal)
        let interval = ReportPeriodKind.month.interval(containing: anchor, calendar: cal)
        let reports = Self.build([
            Self.tx(1_000, interval.start),                          // first instant: included
            Self.tx(2_000, interval.end.addingTimeInterval(-1)),     // last second: included
            Self.tx(4_000, interval.end),                            // next month: excluded
            Self.tx(8_000, interval.start.addingTimeInterval(-1)),   // previous month
        ], anchor: anchor, calendar: cal)
        let report = try #require(reports.first)
        #expect(report.spentMinor == 3_000)
        #expect(report.previousSpentMinor == 8_000)
    }

    @Test func weekStartFollowsLocale() {
        let anchor = Self.date(2026, 12, 9, in: Self.calendar()) // Wednesday
        let sunday = Self.calendar(firstWeekday: 1)
        let monday = Self.calendar(firstWeekday: 2)
        let saturday = Self.calendar(firstWeekday: 7)
        #expect(sunday.component(.weekday, from: ReportPeriodKind.week.interval(containing: anchor, calendar: sunday).start) == 1)
        #expect(monday.component(.weekday, from: ReportPeriodKind.week.interval(containing: anchor, calendar: monday).start) == 2)
        #expect(saturday.component(.weekday, from: ReportPeriodKind.week.interval(containing: anchor, calendar: saturday).start) == 7)

        // A Sunday purchase belongs to this week when weeks start on Sunday, and to last week when they start on Monday.
        let sundayPurchase = Self.date(2026, 12, 6, in: sunday)
        #expect(Self.build([Self.tx(1_000, sundayPurchase)], kind: .week, anchor: anchor, calendar: sunday).first?.spentMinor == 1_000)
        #expect(Self.build([Self.tx(1_000, sundayPurchase)], kind: .week, anchor: anchor, calendar: monday).isEmpty)
    }

    @Test func dstMonthHasOneBucketPerCalendarDay() throws {
        // US daylight saving starts on 8 March 2026, so that day is 23 hours long.
        let cal = Self.calendar("America/New_York")
        let anchor = Self.date(2026, 3, 15, in: cal)
        let report = try #require(Self.build([
            Self.tx(1_000, Self.date(2026, 3, 8, 23, 30, in: cal)),
            Self.tx(2_000, Self.date(2026, 3, 9, 0, 30, in: cal)),
            Self.tx(3_000, Self.date(2026, 3, 31, 23, 59, in: cal)),
        ], anchor: anchor, calendar: cal).first)
        let trend = report.chart.trend
        #expect(trend.count == 31)
        #expect(trend.allSatisfy { cal.component(.hour, from: $0.date) == 0 })
        #expect(trend[7].amountMinor == 1_000)  // 8 March
        #expect(trend[8].amountMinor == 2_000)  // 9 March
        #expect(trend[30].amountMinor == 3_000) // 31 March
        #expect(report.payload.series?.peak?.amount == Money.format(3_000, currency: "OMR"))
        #expect(report.payload.series?.granularity == .day)
    }

    @Test func yearSeriesIsMonthly() throws {
        let cal = Self.calendar()
        let anchor = Self.date(2026, 6, 1, in: cal)
        let report = try #require(Self.build([
            Self.tx(1_000, Self.date(2026, 1, 2, in: cal)),
            Self.tx(1_000, Self.date(2026, 6, 2, in: cal)),
            Self.tx(5_000, Self.date(2026, 6, 20, in: cal)),
        ], kind: .year, anchor: anchor, calendar: cal).first)
        #expect(report.payload.series?.granularity == .month)
        #expect(report.chart.trend.count == 12)
        #expect(report.chart.trend[5].amountMinor == 6_000)
        #expect(report.chart.peakDate == report.chart.trend[5].date)
    }

    @Test func weekdayAndWeekendAveragesUseLocaleWeekend() throws {
        // Week of Sun 6 – Sat 12 Dec 2026, weeks starting Sunday.
        let us = Self.calendar(locale: "en_US", firstWeekday: 1)
        let anchor = Self.date(2026, 12, 9, in: us)
        let items = [
            Self.tx(7_000, Self.date(2026, 12, 6, in: us)),  // Sunday
            Self.tx(5_000, Self.date(2026, 12, 7, in: us)),  // Monday
            Self.tx(3_000, Self.date(2026, 12, 11, in: us)), // Friday
        ]
        let usReport = try #require(Self.build(items, kind: .week, anchor: anchor, calendar: us).first)
        // US weekend is Sat–Sun: 7.000 over 2 days, 8.000 over 5 weekdays.
        #expect(usReport.payload.weekdayVsWeekend.weekendAvg == Money.format(3_500, currency: "OMR"))
        #expect(usReport.payload.weekdayVsWeekend.weekdayAvg == Money.format(1_600, currency: "OMR"))

        // Oman's weekend is Fri–Sat: 3.000 over 2 days, 12.000 over 5 weekdays.
        let om = Self.calendar(locale: "en_OM", firstWeekday: 1)
        let omReport = try #require(Self.build(items, kind: .week, anchor: anchor, calendar: om).first)
        #expect(omReport.payload.weekdayVsWeekend.weekendAvg == Money.format(1_500, currency: "OMR"))
        #expect(omReport.payload.weekdayVsWeekend.weekdayAvg == Money.format(2_400, currency: "OMR"))
    }

    @Test func currentPeriodOnlyCountsElapsedDays() {
        let cal = Self.calendar(locale: "en_US", firstWeekday: 1)
        let interval = ReportPeriodKind.week.interval(containing: Self.date(2026, 12, 9, in: cal), calendar: cal)
        // Wednesday: Sun (weekend), Mon, Tue, Wed.
        let counts = ReportAggregator.dayCounts(in: interval, calendar: cal, now: Self.date(2026, 12, 9, 10, in: cal))
        #expect(counts.weekdays == 3)
        #expect(counts.weekends == 1)
    }

    // MARK: Categories and sellers

    @Test func categoriesTruncateToEightWithOther() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 10, in: cal)
        var items = (1...10).map { Self.tx($0 * 1_000, day, category: "C\($0)") }
        items.append(Self.tx(500, day, category: nil))
        let report = try #require(Self.build(items, anchor: day, calendar: cal).first)
        let categories = report.payload.byCategory
        #expect(categories.count == 8)
        #expect(categories.first?.name == "C10")
        #expect(categories.last?.name == "Other")
        // C3 + C2 + C1 + Uncategorized
        #expect(categories.last?.amount == Money.format(6_500, currency: "OMR"))
        #expect(categories.last?.count == 4)
        #expect(report.chart.categories.reduce(0) { $0 + $1.amountMinor } == report.spentMinor)
    }

    @Test func uncategorizedGroupsTogether() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 10, in: cal)
        let report = try #require(Self.build([
            Self.tx(1_000, day, category: nil),
            Self.tx(2_000, day, category: "  "),
            Self.tx(500, day, category: "Food"),
        ], anchor: day, calendar: cal).first)
        #expect(report.payload.byCategory.map(\.name) == ["Uncategorized", "Food"])
        #expect(report.payload.byCategory.first?.count == 2)
        #expect(report.payload.byCategory.first?.sharePercent == 86)
    }

    @Test func topFiveSellersSkipUnnamed() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 10, in: cal)
        var items = (1...7).map { Self.tx($0 * 1_000, day, seller: "S\($0)") }
        items.append(Self.tx(99_000, day, seller: nil))
        items.append(Self.tx(1_000, day, seller: "S7"))
        let report = try #require(Self.build(items, anchor: day, calendar: cal).first)
        #expect(report.payload.topSellers.map(\.name) == ["S7", "S6", "S5", "S4", "S3"])
        #expect(report.payload.topSellers.first?.count == 2)
        #expect(report.payload.topSellers.first?.amount == Money.format(8_000, currency: "OMR"))
    }

    // MARK: Accounts and balance

    @Test func accountFilterAndBalance() throws {
        let cal = Self.calendar()
        let anchor = Self.date(2026, 11, 15, in: cal)
        let items = [
            Self.tx(1_000, Self.date(2026, 10, 30, in: cal), account: "A", balance: 100_000), // before: start
            Self.tx(2_000, Self.date(2026, 11, 3, in: cal), account: "A", balance: 98_000),
            Self.tx(3_000, Self.date(2026, 11, 9, in: cal), account: "A", balance: 95_000),  // last: end
            Self.tx(9_000, Self.date(2026, 11, 9, in: cal), account: "B", balance: 1_000),
        ]
        let single = try #require(Self.build(items, anchor: anchor, account: "A", calendar: cal).first)
        #expect(single.spentMinor == 5_000)
        #expect(single.payload.balance?.start == Money.format(100_000, currency: "OMR"))
        #expect(single.payload.balance?.end == Money.format(95_000, currency: "OMR"))
        #expect(single.payload.balance?.change == Money.format(-5_000, currency: "OMR"))

        let all = try #require(Self.build(items, anchor: anchor, calendar: cal).first)
        #expect(all.spentMinor == 14_000)
        #expect(all.payload.balance == nil)
    }

    // MARK: JSON

    @Test func jsonMatchesSchema() throws {
        let cal = Self.calendar()
        let day = Self.date(2026, 11, 10, in: cal)
        let report = try #require(Self.build([Self.tx(1_000, day), Self.tx(2_000, day), Self.tx(3_000, day)], anchor: day, account: "ACC1", calendar: cal).first)
        let object = try #require(try JSONSerialization.jsonObject(with: Data(report.payload.json().utf8)) as? [String: Any])
        #expect(Set(object.keys).isSuperset(of: ["currency", "totals", "vsPreviousPeriod", "byCategory", "topSellers", "series", "weekdayVsWeekend"]))
        let totals = try #require(object["totals"] as? [String: Any])
        #expect(Set(totals.keys) == ["spent", "spentFormatted", "txCount", "avgTx", "largestTx"])
        let series = try #require(object["series"] as? [String: Any])
        #expect(Set(series.keys) == ["granularity", "points", "peak"])
        #expect((series["points"] as? [Any])?.count == 30)
        let decoded = try JSONDecoder().decode(ReportPayload.self, from: Data(report.payload.json().utf8))
        #expect(decoded == report.payload)
    }
}

struct SpendingReportValidationTests {
    private static let cal = SpendingReportAggregationTests.calendar()

    private static var report: CurrencyReport {
        let day = SpendingReportAggregationTests.date(2026, 11, 10, in: cal)
        return SpendingReportAggregationTests.build([
            SpendingReportAggregationTests.tx(12_500, day, seller: "Carrefour", category: "Groceries"),
            SpendingReportAggregationTests.tx(3_250, day, seller: "Royal Food Court LLC", category: "Food"),
            SpendingReportAggregationTests.tx(1_000, day, seller: "Royal Food Court LLC", category: "Food"),
        ], anchor: day, calendar: cal).first!
    }

    private static let header = ReportHeader(accountName: "Card ••7985", periodLabel: "November 2026", startDate: "1 Nov 2026", endDate: "30 Nov 2026")

    @Test func extractsNumbers() {
        #expect(SpendingReportWriter.numbers(in: "OMR 1,250.500 and 45% in 2026") == ["1250.500", "45", "2026"])
        #expect(SpendingReportWriter.numbers(in: "No numbers here.").isEmpty)
    }

    @Test func keepsGroundedTextAndReplacesInventedNumbers() {
        let report = Self.report
        let p = report.payload
        let fallback = SpendingReportWriter.template(for: report)
        let draft = ReportDraft(
            headline: "You spent \(p.totals.spentFormatted) in November 2026.",
            topCategoryInsight: "Groceries led at 99.999 OMR.",                     // invented
            topSellersInsight: "Carrefour was the top seller at \(p.topSellers[0].amount).",
            trendInsight: "Spending peaked on \(p.series!.peak!.label).",
            behaviourNotes: ["You made \(p.totals.txCount) purchases.", "About 47 small buys."], // one invented
            attentionPoints: []
        )
        let result = SpendingReportWriter.validated(draft, report: report, header: Self.header, fallback: fallback)
        #expect(result.headline == draft.headline)
        #expect(result.topCategoryInsight == fallback.topCategoryInsight)
        #expect(result.topSellersInsight == draft.topSellersInsight)
        #expect(result.trendInsight == draft.trendInsight)
        #expect(result.behaviourNotes == fallback.behaviourNotes)
        #expect(result.attentionPoints == fallback.attentionPoints)
        #expect(result.usedModel)
    }

    @Test func trimsToSentenceLimitWithoutSplittingAmounts() {
        let text = "You spent OMR 3.250 at the shop. That is all. Extra sentence."
        #expect(SpendingReportWriter.limit(text, sentences: 1) == "You spent OMR 3.250 at the shop.")
        #expect(SpendingReportWriter.limit(text, sentences: 2) == "You spent OMR 3.250 at the shop. That is all.")
    }

    @Test func templateIsCompleteAndGrounded() {
        let report = Self.report
        let narrative = SpendingReportWriter.template(for: report)
        let allowed = SpendingReportWriter.allowedNumbers(report: report, header: Self.header)
        #expect(!narrative.headline.isEmpty)
        #expect(narrative.topCategoryInsight.contains("Groceries"))
        #expect(narrative.topSellersInsight.contains("Carrefour"))
        #expect(narrative.trendInsight != nil)
        #expect(!narrative.behaviourNotes.isEmpty && narrative.behaviourNotes.count <= 3)
        #expect(narrative.attentionPoints.count <= 2)
        #expect(!narrative.usedModel)
        for text in [narrative.headline, narrative.topCategoryInsight, narrative.topSellersInsight] + narrative.behaviourNotes {
            #expect(SpendingReportWriter.isGrounded(text, allowed: allowed), "\(text)")
        }
    }

    @Test func promptStaysWithinBudget() {
        let cal = Self.cal
        let anchor = SpendingReportAggregationTests.date(2026, 12, 15, in: cal)
        // Many categories and sellers across a 31-day month.
        let items = (0..<2_000).map { i in
            SpendingReportAggregationTests.tx(1_000 + i, cal.date(byAdding: .hour, value: i % 740, to: SpendingReportAggregationTests.date(2026, 12, 1, 0, in: cal))!,
                                              seller: "Seller number \(i % 60)", category: "Category \(i % 25)")
        }
        let report = SpendingReportAggregationTests.build(items, anchor: anchor, calendar: cal).first!
        #expect(report.payload.byCategory.count == 8)
        #expect(report.payload.topSellers.count == 5)
        #expect((report.payload.series?.points.count ?? 0) <= 31)
        #expect(SpendingReportWriter.prompt(for: report, header: Self.header).count <= SpendingReportWriter.maxPromptCharacters)
    }

    @Test func fallsBackWithoutModel() async {
        // Without Apple Intelligence (e.g. most simulators) the narrative is the template.
        guard !AIEngine.isAvailable else { return }
        let report = Self.report
        let narrative = await SpendingReportWriter.narrative(for: report, header: Self.header)
        #expect(narrative == SpendingReportWriter.template(for: report))
    }

    @Test @MainActor func pdfFileNameIsSlugged() {
        #expect(ReportPDF.slug("Card ••\u{2009}7985") == "card-7985")
        #expect(ReportPDF.slug("7–13 Dec 2026") == "7-13-dec-2026")
        #expect(ReportPDF.slug("•••") == "report")
    }

    @Test @MainActor func pdfHasSelectableTextAndPageNumbers() throws {
        let cal = Self.cal
        let anchor = SpendingReportAggregationTests.date(2026, 11, 10, in: cal)
        let interval = ReportPeriodKind.month.interval(containing: anchor, calendar: cal)
        // Two currencies make the report long enough to need more than one page.
        let report = Self.report
        let usd = SpendingReportAggregationTests.build([
            SpendingReportAggregationTests.tx(10_000, anchor, currency: "USD", seller: "Amazon Retail", category: "Shopping"),
            SpendingReportAggregationTests.tx(20_000, anchor, currency: "USD", seller: "Apple", category: "Shopping"),
            SpendingReportAggregationTests.tx(5_000, anchor, currency: "USD", seller: "Apple", category: "Fun"),
        ], anchor: anchor, calendar: cal).first!
        let result = SpendingReportResult(
            request: ReportRequest(accountNumber: nil, accountName: "All accounts", isCard: false, kind: .month,
                                   interval: interval, previous: ReportPeriodKind.month.previous(interval, calendar: cal)),
            header: Self.header,
            sections: [report, usd].map { .init(report: $0, narrative: SpendingReportWriter.template(for: $0)) },
            generatedAt: SpendingReportAggregationTests.date(2026, 12, 10, in: cal)
        )

        let url = try ReportPDF.render(result, layoutDirection: .leftToRight)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent == "spending-report_card-7985_november-2026_2026-12-10.pdf")

        let document = try #require(PDFDocument(url: url))
        #expect(document.pageCount >= 2)
        let page = try #require(document.page(at: 0))
        #expect(page.bounds(for: .mediaBox).size == ReportPDF.pageSize)
        // Text extraction wraps lines, so compare without whitespace.
        func squeezed(_ s: String) -> String { s.filter { !$0.isWhitespace } }
        let text = squeezed(try #require(document.string))
        #expect(text.contains(squeezed(result.sections[0].narrative.headline)))
        #expect(text.contains(squeezed(result.sections[1].narrative.headline)))
        #expect(text.contains(squeezed("Page 1 of \(document.pageCount)")))
        #expect(text.contains("Generatedondevice"))
    }
}
