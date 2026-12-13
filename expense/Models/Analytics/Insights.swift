//  Insights.swift
//  expense

import Foundation
import SwiftData

struct Insight: Identifiable {
    enum Tone { case good, warning, neutral }

    let id: String
    let tone: Tone
    let symbol: String
    let title: String
    let detail: String
}

enum Insights {
    static func make(entries: [LedgerEntry], budgets: [Budget], goals: [SavingsGoal], recurring: [RecurringPayment] = [], now: Date = .now) -> [Insight] {
        let calendar = Calendar.current
        let interval = Period.month.interval(containing: now)
        let month = PeriodSummary(entries: entries, period: .month, interval: interval, recurring: recurring)
        let previousInterval = Period.month.interval(containing: Period.month.shift(now, by: -1))
        let previous = PeriodSummary(entries: entries, period: .month, interval: previousInterval)
        let currency = month.currency
        var result: [Insight] = []

        for budget in budgets {
            let name = budget.category?.name ?? "Monthly"
            let spent = budget.category.map(month.budgetSpent(in:)) ?? month.budgetSpentMinor
            guard budget.limitMinor > 0 else { continue }
            let ratio = Double(spent) / Double(budget.limitMinor)
            if ratio >= 1 {
                result.append(Insight(
                    id: "over-\(name)", tone: .warning, symbol: "exclamationmark.triangle",
                    title: "\(name) budget exceeded",
                    detail: "\(Money.format(spent - budget.limitMinor, currency: currency)) over the \(Money.format(budget.limitMinor, currency: currency)) limit."
                ))
            } else if ratio >= 0.8 {
                result.append(Insight(
                    id: "near-\(name)", tone: .warning, symbol: "gauge.with.dots.needle.67percent",
                    title: "\(name) budget almost used",
                    detail: "\(Money.format(budget.limitMinor - spent, currency: currency)) left for the rest of the month."
                ))
            }
        }

        if !month.commitments.isEmpty {
            let count = month.commitments.count
            result.append(Insight(
                id: "upcoming", tone: .neutral, symbol: "calendar.badge.clock",
                title: count == 1 ? "1 payment still due this month" : "\(count) payments still due this month",
                detail: "\(Money.format(month.committedMinor, currency: currency)) is counted against your budget."
            ))
        }

        // Same days of last month.
        let elapsed = max(calendar.dateComponents([.day], from: interval.start, to: now).day ?? 0, 0) + 1
        let cutoff = calendar.date(byAdding: .day, value: elapsed, to: previousInterval.start) ?? previousInterval.end
        let previousSoFar = previous.spending.filter { $0.date < cutoff }.reduce(0) { $0 + $1.spendMinor }
        let spentSoFar = month.spending.filter { $0.date <= now }.reduce(0) { $0 + $1.spendMinor }
        if previousSoFar > 0, spentSoFar > 0 {
            let change = Double(spentSoFar - previousSoFar) / Double(previousSoFar)
            if abs(change) >= 0.1 {
                let percent = Int((abs(change) * 100).rounded())
                result.append(Insight(
                    id: "pace", tone: change > 0 ? .warning : .good, symbol: change > 0 ? "arrow.up.right" : "arrow.down.right",
                    title: "Spending is \(change > 0 ? "up" : "down") \(percent)% on last month",
                    detail: "\(Money.format(spentSoFar, currency: currency)) so far, against \(Money.format(previousSoFar, currency: currency)) at this point last month."
                ))
            }
        }

        if let top = month.categorySlices.first(where: { $0.category != nil }), month.spentMinor > 0 {
            let share = Double(top.totalMinor) / Double(month.spentMinor)
            if share >= 0.35, let name = top.category?.name {
                result.append(Insight(
                    id: "top", tone: .neutral, symbol: "chart.pie",
                    title: "\(name) is \(Int((share * 100).rounded()))% of spending",
                    detail: "\(Money.format(top.totalMinor, currency: currency)) of \(Money.format(month.spentMinor, currency: currency)) this month."
                ))
            }
        }

        if month.receivedMinor > 0 {
            let net = month.receivedMinor - month.spentMinor
            if net >= 0 {
                let kept = Int((Double(net) / Double(month.receivedMinor) * 100).rounded())
                result.append(Insight(
                    id: "kept", tone: .good, symbol: "banknote",
                    title: "You kept \(kept)% of income",
                    detail: "\(Money.format(net, currency: currency)) left after \(Money.format(month.spentMinor, currency: currency)) of spending."
                ))
            } else {
                result.append(Insight(
                    id: "deficit", tone: .warning, symbol: "minus.circle",
                    title: "Spending is above income",
                    detail: "\(Money.format(-net, currency: currency)) more went out than came in this month."
                ))
            }
        }

        for goal in goals {
            if let status = GoalPace(goal: goal, now: now), status.isBehind {
                result.append(Insight(
                    id: "goal-\(goal.name)", tone: .warning, symbol: goal.symbol,
                    title: "\(goal.name) is behind schedule",
                    detail: "Save \(Money.format(status.monthlyNeededMinor, currency: currency)) a month to finish by \(status.deadline.formatted(.dateTime.month(.abbreviated).year()))."
                ))
            }
        }

        let order: [Insight.Tone: Int] = [.warning: 0, .good: 1, .neutral: 2]
        return result.enumerated()
            .sorted { (order[$0.element.tone] ?? 3, $0.offset) < (order[$1.element.tone] ?? 3, $1.offset) }
            .map(\.element)
    }
}

struct GoalPace {
    let deadline: Date
    let monthlyNeededMinor: Int
    let isBehind: Bool

    init?(goal: SavingsGoal, now: Date = .now) {
        guard let deadline = goal.deadline, goal.savedMinor < goal.targetMinor else { return nil }
        self.deadline = deadline
        let calendar = Calendar.current
        let monthsLeft = max(calendar.dateComponents([.month], from: now, to: deadline).month ?? 0, 1)
        monthlyNeededMinor = (goal.remainingMinor + monthsLeft - 1) / monthsLeft

        let total = deadline.timeIntervalSince(goal.createdAt)
        let elapsed = now.timeIntervalSince(goal.createdAt)
        let expected = total > 0 ? Double(goal.targetMinor) * min(max(elapsed / total, 0), 1) : Double(goal.targetMinor)
        isBehind = deadline < now || Double(goal.savedMinor) < expected * 0.9
    }
}
