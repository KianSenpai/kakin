//  RoastTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

struct RoastTests {
    private typealias F = SpendingReportAggregationTests
    private static let cal = F.calendar()
    private static let now = F.date(2026, 11, 20, 12, in: cal)
    private static let cur = "OMR"

    private static func entry(_ minor: Int, _ d: Int, _ h: Int = 12, month: Int = 11, seller: String? = nil, category: String? = nil, sensitive: Bool = false, balance: Int? = nil) -> RoastEntry {
        RoastEntry(date: F.date(2026, month, d, h, in: cal), minor: minor, seller: seller, category: category, categorySensitive: sensitive, balanceMinor: balance)
    }

    private static func build(_ entries: [RoastEntry]) -> [RoastFacts] {
        RoastFactBuilder.candidates(entries: entries, currency: cur, now: now, calendar: cal)
    }

    private static func facts(_ angle: RoastAngle, in list: [RoastFacts]) -> RoastFacts? { list.first { $0.angle == angle } }

    private static func fixture() -> [RoastEntry] {
        (1...6).map { entry(10_000, $0 + 5, 23, seller: "Talabat", category: "Food") }
            + [entry(5_000, 18, 9, seller: "Lulu", category: "Groceries")]
    }

    // MARK: Builders

    @Test func repeatPlacesFacts() throws {
        let f = try #require(Self.facts(.repeatPlaces, in: Self.build(Self.fixture())))
        #expect(f.facts["seller"] == "Talabat")
        #expect(f.facts["visitCount"] == "6")
        #expect(f.namedEntities == ["Talabat"])
    }

    @Test func peakHourFacts() throws {
        let f = try #require(Self.facts(.peakHour, in: Self.build(Self.fixture())))
        #expect(f.facts["amountFormatted"] == Money.format(60_000, currency: Self.cur))
        #expect(f.facts["hourLabel"] != nil)
    }

    @Test func emptyAndTooFewEntriesGiveNoCandidates() {
        #expect(Self.build([]).isEmpty)
        #expect(Self.build(Array(Self.fixture().prefix(3))).isEmpty)
    }

    @Test func belowThresholdIsNil() {
        let spread = (1...6).map { Self.entry(1_000, $0 + 3, $0 + 6, seller: "S\($0)", category: "C\($0)") }
        let list = Self.build(spread)
        #expect(Self.facts(.repeatPlaces, in: list) == nil)
        #expect(Self.facts(.peakHour, in: list) == nil)
    }

    @Test func zeroLastMonthOmitsComparison() {
        #expect(Self.facts(.monthComparison, in: Self.build(Self.fixture())) == nil)
    }

    @Test func partialMonthUsesSameSpanBaseline() throws {
        var items = Self.fixture()
        items += [Self.entry(30_000, 5, month: 10), Self.entry(900_000, 28, month: 10)]
        let f = try #require(Self.facts(.monthComparison, in: Self.build(items)))
        #expect(f.facts["isPartial"] == "true")
        #expect(f.facts["lastFormatted"] == Money.format(30_000, currency: Self.cur))
        #expect(f.facts["direction"] == "up")
    }

    // MARK: Picker and sensitivity

    private func stub(_ angle: RoastAngle, _ n: Double) -> RoastFacts {
        RoastFacts(angle: angle, facts: ["k": "v"], notability: n, namedEntities: [])
    }

    @Test func pickerSkipsRecentAngles() {
        let list = [stub(.peakHour, 0.9), stub(.repeatPlaces, 0.8), stub(.biggestPurchase, 0.1)]
        #expect(RoastPicker.pick(from: list, recent: [.peakHour, .repeatPlaces])?.angle == .biggestPurchase)
    }

    @Test func pickerFallsBackWhenAllRecent() {
        let list = [stub(.peakHour, 0.9), stub(.repeatPlaces, 0.8)]
        #expect(RoastPicker.pick(from: list, recent: [.peakHour, .repeatPlaces])?.angle == .peakHour)
    }

    @Test func pickerNilWithoutCandidates() {
        #expect(RoastPicker.pick(from: [], recent: []) == nil)
    }

    @Test func sensitiveEntriesAreExcluded() {
        let items = Self.fixture().map { e -> RoastEntry in
            var e = e
            if e.seller == "Talabat" { e.categorySensitive = true }
            return e
        }
        #expect(Self.build(items).isEmpty)
        let mixed = Self.fixture() + (1...5).map { Self.entry(2_000, $0 + 2, 8, seller: "Pharmacy", category: "Health", sensitive: true) }
        #expect(Self.build(mixed).allSatisfy { !$0.namedEntities.contains("Pharmacy") })
        #expect(!Self.build(mixed).isEmpty)
    }

    @Test func sharpBalanceDeclineSkipsRoast() {
        var items = Self.fixture()
        items[0].balanceMinor = 1_000_000
        items[5].balanceMinor = 300_000
        #expect(Self.build(items).isEmpty)
    }

    // MARK: Validator

    private func repeatFacts() throws -> RoastFacts {
        try #require(Self.facts(.repeatPlaces, in: Self.build(Self.fixture())))
    }

    private static let universe: Set<String> = ["Talabat", "Lulu", "Food", "Friday"]

    @Test func validatorAcceptsExactFigures() throws {
        let f = try repeatFacts()
        let text = "you ordered from Talabat 6 times for \(f.facts["totalFormatted"]!). bold."
        #expect(RoastWriter.validate(text, facts: f, universe: Self.universe).isEmpty)
    }

    @Test func validatorRejectsInventedNumber() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.validate("Talabat 7 times. wow.", facts: f, universe: Self.universe).contains("numbers"))
    }

    @Test func validatorRejectsForeignEntity() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.validate("Talabat 6 times, then Lulu. ok.", facts: f, universe: Self.universe).contains("entities"))
    }

    @Test func validatorRejectsLongBangAndEmoji() throws {
        let f = try repeatFacts()
        let long = "Talabat 6 times " + Array(repeating: "word", count: 45).joined(separator: " ")
        #expect(RoastWriter.validate(long, facts: f, universe: Self.universe).contains("words"))
        #expect(RoastWriter.validate("Talabat 6 times!", facts: f, universe: Self.universe).contains("symbols"))
        #expect(RoastWriter.validate("Talabat 6 times 😂", facts: f, universe: Self.universe).contains("symbols"))
        #expect(RoastWriter.validate("Talabat #6 times", facts: f, universe: Self.universe).contains("symbols"))
    }

    @Test func validatorRequiresQuotedFact() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.validate("you really love takeaway.", facts: f, universe: Self.universe).contains("unquoted"))
    }

    // MARK: Fallback and prompt

    @Test func fallbackPassesValidationForEveryAngle() {
        let items = Self.fixture() + [Self.entry(30_000, 5, month: 10)]
        let list = Self.build(items)
        #expect(!list.isEmpty)
        for f in list {
            let text = RoastWriter.fallback(for: f)
            #expect(RoastWriter.validate(text, facts: f, universe: Self.universe).isEmpty, "\(f.angle): \(text)")
        }
    }

    @Test func repeatPlacesFallbackText() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.fallback(for: f) == "Talabat 6 times, \(f.facts["totalFormatted"]!). wow, riveting.")
    }

    @Test func promptLayout() throws {
        let f = try repeatFacts()
        let prompt = RoastWriter.prompt(for: f, currency: Self.cur, mood: .sassy)
        #expect(prompt.hasPrefix("ANGLE: \(f.angle.label)\nMOOD: sassy\nVOICE: playful"))
        #expect(prompt.contains("FACTS:\nseller: Talabat\ntotalFormatted: "))
        #expect(prompt.hasSuffix("Write the roast for the facts above."))
        #expect(prompt.components(separatedBy: "roast: \"").count == 2)
        #expect(prompt.count < 1_500)
    }

    @Test func everyMoodHasOneExampleAndVoice() throws {
        let f = try repeatFacts()
        for mood in CatMood.allCases {
            let prompt = RoastWriter.prompt(for: f, currency: Self.cur, mood: mood)
            #expect(prompt.contains("MOOD: \(mood.rawValue)"))
            #expect(prompt.contains(RoastVoice.of(mood).example))
        }
    }

    @Test func validatorIgnoresCaseOfHoursAndNames() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.validate("talabat 6 times for \(f.facts["totalFormatted"]!)... sure.", facts: f, universe: Self.universe).isEmpty)
        #expect(RoastWriter.validate("TALABAT 6 times, then LULU.", facts: f, universe: Self.universe).contains("entities"))
    }

    @Test func ellipsisAllowedButBangStillRejected() throws {
        let f = try repeatFacts()
        #expect(RoastWriter.validate("Talabat 6 times... wow.", facts: f, universe: Self.universe).isEmpty)
        #expect(RoastWriter.validate("Talabat 6 times...!", facts: f, universe: Self.universe).contains("symbols"))
    }

    @Test func moodFallbackLinesHaveNoDigits() {
        for mood in CatMood.allCases {
            let line = mood.preset.fallback
            #expect(!line.contains { $0.isNumber }, "\(mood)")
            #expect(!line.isEmpty)
        }
    }
}
