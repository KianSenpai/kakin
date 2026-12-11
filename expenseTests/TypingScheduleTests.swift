//  TypingScheduleTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

struct TypingScheduleTests {
    private let fixture = Array(repeating: "word", count: 45).joined(separator: " ")

    @Test func timesAreMonotonicAndStartAtFirstDelay() {
        let s = TypingSchedule.make(text: "hello there. how are you, friend?", cps: 30, seed: 1)
        #expect(s.first == TypingSchedule.firstDelay)
        #expect(zip(s, s.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func sameSeedSameSchedule() {
        #expect(TypingSchedule.make(text: fixture, cps: 38, seed: 7) == TypingSchedule.make(text: fixture, cps: 38, seed: 7))
        #expect(TypingSchedule.make(text: fixture, cps: 38, seed: 7) != TypingSchedule.make(text: fixture, cps: 38, seed: 8))
    }

    @Test func emptyStringIsEmpty() {
        #expect(TypingSchedule.make(text: "", cps: 30, seed: 1).isEmpty)
    }

    @Test func graphemeClustersCountOnce() {
        #expect(TypingSchedule.make(text: "a👨‍👩‍👧e\u{0301}", cps: 30, seed: 1).count == 3)
    }

    @Test func totalDurationStaysNearBase() {
        for mood in CatMood.allCases {
            let cps = mood.preset.charsPerSecond
            let total = TypingSchedule.make(text: fixture, cps: cps, seed: 3).last ?? 0
            let base = Double(fixture.count - 1) / cps
            #expect(total > base * 0.75 && total < base * 1.25 + 0.2, "\(mood)")
        }
    }

    @Test func pausesFollowPunctuation() {
        let s = TypingSchedule.make(text: "a. b, c... d", cps: 1000, seed: 1)
        let gapAfterPeriod = s[3] - s[1]
        let gapAfterComma = s[6] - s[4]
        let gapAfterEllipsis = s[12 - 1] - s[8]
        #expect(gapAfterPeriod > 0.27)
        #expect(gapAfterComma > 0.13 && gapAfterComma < 0.2)
        #expect(gapAfterEllipsis > 0.44)
    }

    @Test func sleepyPausesLonger() {
        let a = TypingSchedule.make(text: "a. b", cps: 1000, seed: 1)
        let b = TypingSchedule.make(text: "a. b", cps: 1000, seed: 1, sleepy: true)
        #expect(b.last! - a.last! > 0.13)
    }

    @Test func visibleCountUsesBinarySearch() {
        let s: [TimeInterval] = [0.1, 0.2, 0.3]
        #expect(TypingSchedule.visibleCount(s, at: 0) == 0)
        #expect(TypingSchedule.visibleCount(s, at: 0.2) == 2)
        #expect(TypingSchedule.visibleCount(s, at: 9) == 3)
    }
}
