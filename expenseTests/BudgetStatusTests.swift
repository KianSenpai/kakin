//
//  BudgetStatusTests.swift
//  expenseTests
//

import Foundation
import Testing
@testable import expense

struct BudgetStatusTests {
    // Ratio is spent / 1000.
    private func eval(spent: Int, day: Int = 10, budget: Int = 3000, days: Int = 30, previous: BudgetState? = nil) -> (state: BudgetState, intensity: Double) {
        BudgetStatus.evaluate(monthlyBudget: budget, spent: spent, day: day, daysInMonth: days, previous: previous)
    }

    @Test func thresholds() {
        #expect(eval(spent: 999).state == .calm)
        #expect(eval(spent: 1000).state == .alert)
        #expect(eval(spent: 1200).state == .alert)
        #expect(eval(spent: 1201).state == .danger)
        #expect(eval(spent: 1500).state == .danger)
        #expect(eval(spent: 1501).state == .lifeSupport)
    }

    @Test func intensityIsContinuousWithinState() {
        #expect(eval(spent: 0).intensity == 0)
        #expect(abs(eval(spent: 500).intensity - 0.5) < 1e-9)
        #expect(abs(eval(spent: 1100).intensity - 0.5) < 1e-9)
        #expect(abs(eval(spent: 1350).intensity - 0.5) < 1e-9)
        #expect(abs(eval(spent: 1850).intensity - 0.5) < 1e-9)
        #expect(eval(spent: 1200).intensity == 1)
        #expect(eval(spent: 2200).intensity == 1)
        #expect(eval(spent: 9000).intensity == 1)
    }

    @Test func hysteresisHoldsStateUntilClearOfThreshold() {
        #expect(eval(spent: 1190, previous: .danger).state == .danger)
        #expect(eval(spent: 1171, previous: .danger).state == .danger)
        #expect(eval(spent: 1169, previous: .danger).state == .alert)
        #expect(eval(spent: 1480, previous: .lifeSupport).state == .lifeSupport)
        #expect(eval(spent: 1460, previous: .lifeSupport).state == .danger)
        #expect(eval(spent: 980, previous: .alert).state == .alert)
        #expect(eval(spent: 969, previous: .alert).state == .calm)
    }

    @Test func hysteresisNeverBlocksUpgrade() {
        #expect(eval(spent: 1600, previous: .calm).state == .lifeSupport)
        #expect(eval(spent: 1201, previous: .alert).state == .danger)
    }

    @Test func hysteresisCanDropSeveralStates() {
        #expect(eval(spent: 100, previous: .lifeSupport).state == .calm)
    }

    @Test func heldStateHasZeroIntensityBelowItsRange() {
        let held = eval(spent: 1190, previous: .danger)
        #expect(held.state == .danger)
        #expect(held.intensity == 0)
    }

    @Test func firstDay() {
        // Exactly on pace.
        #expect(eval(spent: 100, day: 1).state == .alert)
        #expect(eval(spent: 160, day: 1).state == .lifeSupport)
        #expect(eval(spent: 0, day: 1).state == .calm)
    }

    @Test func zeroSpend() {
        let result = eval(spent: 0, day: 15)
        #expect(result.state == .calm)
        #expect(result.intensity == 0)
    }

    @Test func overspentTotal() {
        let result = eval(spent: 5000, day: 30)
        #expect(result.state == .lifeSupport)
        #expect(result.intensity > 0 && result.intensity <= 1)
        #expect(BudgetStatus.remainingPerDay(monthlyBudget: 3000, spent: 5000, day: 30, daysInMonth: 30) == -2000)
    }

    @Test func zeroBudget() {
        let spent = eval(spent: 10, budget: 0)
        #expect(spent.state == .lifeSupport)
        #expect(spent.intensity == 1)
        let none = eval(spent: 0, budget: 0)
        #expect(none.state == .calm)
        #expect(none.intensity == 0)
    }

    @Test func invalidCalendarInputsAreClamped() {
        let result = BudgetStatus.evaluate(monthlyBudget: 3000, spent: 100, day: 0, daysInMonth: 0)
        #expect(result.state == .calm)
    }

    @Test func remainingPerDayIncludesToday() {
        #expect(BudgetStatus.remainingPerDay(monthlyBudget: 3000, spent: 1000, day: 11, daysInMonth: 30) == 100)
        // Divisor never below one.
        #expect(BudgetStatus.remainingPerDay(monthlyBudget: 3000, spent: 2900, day: 30, daysInMonth: 30) == 100)
        #expect(BudgetStatus.remainingPerDay(monthlyBudget: 3000, spent: 2900, day: 31, daysInMonth: 30) == 100)
    }

    @Test func customCycleCountsFromStartDay() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .gmt
        let start = cal.date(from: DateComponents(year: 2026, month: 11, day: 25))!
        let end = cal.date(from: DateComponents(year: 2026, month: 12, day: 25))!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 14))!
        let inputs = BudgetStatus.cycleInputs(start: start, end: end, now: now, calendar: cal)
        #expect(inputs.day == 16)
        #expect(inputs.daysInMonth == 30)
        #expect(BudgetStatus.remainingPerDay(monthlyBudget: 3000, spent: 0, day: inputs.day, daysInMonth: inputs.daysInMonth) == 200)
    }

    @Test func bubbleText() {
        #expect(BudgetState.allCases.map(\.bubbleText) == ["All good.", "Watch it.", "This is fine.", "Send help."])
    }
}
