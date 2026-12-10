//
//  BudgetStatus.swift
//  expense
//

import Foundation

nonisolated enum BudgetState: Int, CaseIterable, Comparable, Sendable {
    case calm, alert, danger, lifeSupport

    static func < (a: BudgetState, b: BudgetState) -> Bool { a.rawValue < b.rawValue }

    var lowerBound: Double {
        switch self {
        case .calm: 0
        case .alert: 1.0
        case .danger: 1.2
        case .lifeSupport: 1.5
        }
    }

    var upperBound: Double {
        switch self {
        case .calm: 1.0
        case .alert: 1.2
        case .danger: 1.5
        case .lifeSupport: 2.2
        }
    }

    var bubbleText: String {
        switch self {
        case .calm: "All good."
        case .alert: "Watch it."
        case .danger: "This is fine."
        case .lifeSupport: "Send help."
        }
    }

    var label: String {
        switch self {
        case .calm: "calm"
        case .alert: "alert"
        case .danger: "danger"
        case .lifeSupport: "life support"
        }
    }
}

nonisolated enum BudgetStatus {
    /// Margin required to downgrade.
    static let hysteresis = 0.03

    /// avgDailySpend / baseAllowance.
    static func ratio(monthlyBudget: Int, spent: Int, day: Int, daysInMonth: Int) -> Double {
        let day = max(1, day)
        let days = max(1, daysInMonth)
        let spent = max(0, spent)
        guard monthlyBudget > 0 else { return spent > 0 ? .infinity : 0 }
        return Double(spent) * Double(days) / (Double(monthlyBudget) * Double(day))
    }

    /// `previous` enables downgrade hysteresis.
    static func evaluate(
        monthlyBudget: Int,
        spent: Int,
        day: Int,
        daysInMonth: Int,
        previous: BudgetState? = nil
    ) -> (state: BudgetState, intensity: Double) {
        let ratio = ratio(monthlyBudget: monthlyBudget, spent: spent, day: day, daysInMonth: daysInMonth)
        return evaluate(ratio: ratio, previous: previous)
    }

    static func evaluate(ratio: Double, previous: BudgetState? = nil) -> (state: BudgetState, intensity: Double) {
        var state = rawState(for: ratio)
        if let previous, previous > state {
            var held = previous
            while held > state, ratio < held.lowerBound - hysteresis {
                held = BudgetState(rawValue: held.rawValue - 1) ?? .calm
            }
            state = max(state, held)
        }
        return (state, intensity(ratio: ratio, in: state))
    }

    static func rawState(for ratio: Double) -> BudgetState {
        if ratio < 1.0 { return .calm }
        if ratio <= 1.2 { return .alert }
        if ratio <= 1.5 { return .danger }
        return .lifeSupport
    }

    static func intensity(ratio: Double, in state: BudgetState) -> Double {
        let span = state.upperBound - state.lowerBound
        guard ratio.isFinite else { return 1 }
        return min(max((ratio - state.lowerBound) / span, 0), 1)
    }

    /// Negative when overspent.
    static func remainingPerDay(monthlyBudget: Int, spent: Int, day: Int, daysInMonth: Int) -> Int {
        let remainingDays = max(1, daysInMonth - day + 1)
        return (monthlyBudget - spent) / remainingDays
    }

    /// Day and month length.
    /// Day number and length of a budget cycle.
    static func cycleInputs(start: Date, end: Date, now: Date = .now, calendar: Calendar = .current) -> (day: Int, daysInMonth: Int) {
        let first = calendar.startOfDay(for: start)
        let days = max(1, calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: end)).day ?? 30)
        let elapsed = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: now)).day ?? 0
        return (min(max(elapsed + 1, 1), days), days)
    }

    static func calendarInputs(now: Date = .now, calendar: Calendar = .current) -> (day: Int, daysInMonth: Int) {
        let day = calendar.component(.day, from: now)
        let days = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        return (day, days)
    }
}
