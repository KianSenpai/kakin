//  CatMoodTests.swift
//  expenseTests

import Testing
@testable import expense

struct CatMoodTests {
    private func mood(_ state: BudgetState, _ intensity: Double = 0, hour: Int = 12, days: Int = 0, regen: Int = 0) -> CatMood {
        CatMood.resolve(state: state, intensity: intensity, localHour: hour, daysSinceLastTransaction: days, regenCount: regen)
    }

    @Test func lifeSupportIsAlwaysDead() {
        #expect(mood(.lifeSupport, 0, hour: 3, days: 9, regen: 9) == .dead)
    }

    @Test func dangerSplitsAtPoint35() {
        #expect(mood(.danger, 0.34) == .shocked)
        #expect(mood(.danger, 0.35) == .cursed)
        #expect(mood(.danger, 0.35, days: 5, regen: 5) == .cursed)
    }

    @Test func alertSplitsAtHalf() {
        #expect(mood(.alert, 0.49) == .suspicious)
        #expect(mood(.alert, 0.5) == .sassy)
    }

    @Test func alertGoesBoredWhenRestless() {
        #expect(mood(.alert, 0.9, regen: 3) == .bored)
        #expect(mood(.alert, 0.9, days: 3) == .bored)
        #expect(mood(.alert, 0.9, days: 2, regen: 2) == .sassy)
    }

    @Test func calmNightBoundaries() {
        #expect(mood(.calm, hour: 22) == .smug)
        #expect(mood(.calm, hour: 23) == .sleepy)
        #expect(mood(.calm, hour: 5) == .sleepy)
        #expect(mood(.calm, hour: 6) == .smug)
        #expect(mood(.calm, hour: 0, regen: 3) == .sleepy)
    }

    @Test func calmGoesBoredWhenRestless() {
        #expect(mood(.calm, regen: 2) == .smug)
        #expect(mood(.calm, regen: 3) == .bored)
        #expect(mood(.calm, days: 2) == .smug)
        #expect(mood(.calm, days: 3) == .bored)
    }

    @Test func noBudgetResolvesAsCalm() {
        #expect(mood(.calm, 0) == .smug)
    }
}
