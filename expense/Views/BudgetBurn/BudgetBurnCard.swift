//  BudgetBurnCard.swift
//  expense

import SwiftData
import SwiftUI

struct BudgetBurnCard: View {
    @Query private var entries: [LedgerEntry]
    @Query private var budgets: [Budget]
    @State private var held: BudgetState?

    var body: some View {
        if let limit = Budget.overallLimit(in: budgets) {
            let cycle = PeriodSummary(entries: entries, period: .month, interval: Period.month.interval(containing: .now))
            let (day, days) = BudgetStatus.cycleInputs(start: cycle.interval.start, end: cycle.interval.end)
            let result = BudgetStatus.evaluate(monthlyBudget: limit, spent: cycle.spentMinor, day: day, daysInMonth: days, previous: held)
            let perDay = BudgetStatus.remainingPerDay(monthlyBudget: limit, spent: cycle.spentMinor, day: day, daysInMonth: days)
            let left = limit - cycle.spentMinor

            BudgetBurnCardBody(
                state: result.state, intensity: result.intensity,
                leftMinor: left, perDayMinor: perDay,
                daysLeft: max(1, days - day + 1),
                spentFraction: min(max(Double(cycle.spentMinor) / Double(limit), 0), 1),
                currency: cycle.currency
            )
            .padding(.horizontal)
            .onChange(of: result.state, initial: true) { _, new in held = new }
        }
    }
}

struct BudgetBurnCardBody: View {
    let state: BudgetState
    let intensity: Double
    let leftMinor: Int
    let perDayMinor: Int
    let daysLeft: Int
    let spentFraction: Double
    let currency: String

    private var over: Bool { leftMinor < 0 }
    private var hot: Bool { state >= .danger }

    var body: some View {
        let perDay = Money.format(max(perDayMinor, 0), currency: currency)
        VStack(spacing: 0) {
            BudgetBurnView(
                state: state, intensity: intensity,
                remainingPerDay: perDay, cornerRadius: 0
            )
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(over ? "Over budget" : "Left in budget")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text("\(daysLeft) \(daysLeft == 1 ? "day" : "days") left")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Text(Money.format(abs(leftMinor), currency: currency))
                    .font(.largeTitle.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(over ? Theme.pink : Theme.ink)
                    .contentTransition(.numericText())
                ProgressView(value: spentFraction)
                    .tint(over || hot ? Theme.pink : Theme.brand)
                HStack {
                    Text(over ? "Nothing left to spend per day" : "Safe to spend per day")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if !over {
                        Text(perDay)
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(18)
            .accessibilityElement(children: .combine)
        }
        .background(Theme.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
    }
}

#Preview("Card states") {
    ScrollView {
        VStack(spacing: 20) {
            BudgetBurnCardBody(state: .calm, intensity: 0.4, leftMinor: 180_000, perDayMinor: 9_000, daysLeft: 20, spentFraction: 0.3, currency: "OMR")
            BudgetBurnCardBody(state: .alert, intensity: 0.5, leftMinor: 120_000, perDayMinor: 6_000, daysLeft: 20, spentFraction: 0.5, currency: "OMR")
            BudgetBurnCardBody(state: .danger, intensity: 0.5, leftMinor: 60_000, perDayMinor: 3_000, daysLeft: 20, spentFraction: 0.8, currency: "OMR")
            BudgetBurnCardBody(state: .lifeSupport, intensity: 1, leftMinor: -25_000, perDayMinor: -1_250, daysLeft: 20, spentFraction: 1, currency: "OMR")
        }
        .padding()
    }
}

#Preview {
    ScrollView { BudgetBurnCard() }
        .modelContainer(LedgerStore.preview)
}
