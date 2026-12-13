//  PlanView.swift
//  expense

import SwiftData
import SwiftUI

struct PlanView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @Query private var budgets: [Budget]
    @Query(sort: \RecurringPayment.name) private var recurring: [RecurringPayment]
    @AppStorage(Period.monthStartKey) private var monthStartDay = 1

    @State private var editingGoal: SavingsGoal?
    @State private var creatingGoal = false
    @State private var editingBudget: Budget?
    @State private var creatingBudget = false
    @State private var editingRecurring: RecurringPayment?
    @State private var creatingRecurring = false
    @State private var showInsights = false

    var body: some View {
        let _ = monthStartDay
        let interval = Period.month.interval(containing: .now)
        let month = PeriodSummary(entries: entries, period: .month, interval: interval, recurring: recurring)
        let insights = Insights.make(entries: entries, budgets: budgets, goals: goals, recurring: recurring)

        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    CashFlowBlocks(month: month).staggeredReveal(0)
                    if !insights.isEmpty { insightsCard(insights).staggeredReveal(1) }
                    goalsSection.staggeredReveal(2)
                    recurringSection(month).staggeredReveal(3)
                    budgetsSection(month).staggeredReveal(4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background(Theme.background)
            .navigationTitle("Plan")
            .appSheet(item: $editingGoal) { GoalEditor(goal: $0) }
            .appSheet(isPresented: $creatingGoal) { GoalEditor(goal: nil) }
            .appSheet(item: $editingRecurring) { RecurringEditor(payment: $0) }
            .appSheet(isPresented: $creatingRecurring) { RecurringEditor(payment: nil) }
            .appSheet(item: $editingBudget) { BudgetEditor(budget: $0) }
            .appSheet(isPresented: $creatingBudget) { BudgetEditor(budget: nil) }
            .appSheet(isPresented: $showInsights) { AppSheetScaffold { InsightsView(insights: Insights.make(entries: entries, budgets: budgets, goals: goals, recurring: recurring)) } }
        }
    }

    private func insightsCard(_ insights: [Insight]) -> some View {
        SummaryCard("Insights") {
            Button("See all") { showInsights = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.brand)
        } content: {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                ForEach(insights.prefix(3)) { InsightRow(insight: $0) }
            }
        }
    }

    private var goalsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                Text("Goals").font(.title3).foregroundStyle(Theme.ink)
                Spacer()
                addButton("New goal") { creatingGoal = true }
            }
            if goals.isEmpty {
                emptyTile("Set a target for a home, a trip, or a course, then track it here.", action: "New goal") { creatingGoal = true }
            } else {
                ForEach(goals) { goal in
                    Button { editingGoal = goal } label: { GoalCard(goal: goal) }
                        .buttonStyle(.pressable)
                }
            }
        }
    }

    private func recurringSection(_ month: PeriodSummary) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                Text("Subscriptions & bills").font(.title3).foregroundStyle(Theme.ink)
                Spacer()
                addButton("New recurring payment") { creatingRecurring = true }
            }
            if recurring.isEmpty {
                emptyTile("Add rent, subscriptions, or any repeating payment. What's still due counts against your budget.", action: "New payment") { creatingRecurring = true }
            } else {
                VStack(spacing: 0) {
                    ForEach(recurring) { payment in
                        Button { editingRecurring = payment } label: {
                            RecurringRow(payment: payment)
                                .padding(.vertical, Spacing.md)
                                .overlay(alignment: .bottom) {
                                    if payment.persistentModelID != recurring.last?.persistentModelID { HairlineDivider() }
                                }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, Spacing.xs)
                .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
                if month.committedMinor > 0 {
                    Text("\(Money.format(month.committedMinor, currency: month.currency)) still due this month, counted in your budget.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func budgetsSection(_ month: PeriodSummary) -> some View {
        let ordered = budgets.sorted { ($0.category == nil ? 0 : 1, $0.category?.name ?? "") < ($1.category == nil ? 0 : 1, $1.category?.name ?? "") }
        return VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                Text("Budgets").font(.title3).foregroundStyle(Theme.ink)
                Spacer()
                addButton("New budget") { creatingBudget = true }
            }
            if ordered.isEmpty {
                emptyTile("Cap monthly spending overall or per category and see how much is left.", action: "New budget") { creatingBudget = true }
            } else {
                VStack(spacing: 0) {
                    ForEach(ordered) { budget in
                        Button { editingBudget = budget } label: {
                            BudgetRow(budget: budget, month: month)
                                .padding(.vertical, Spacing.md)
                                .overlay(alignment: .bottom) {
                                    if budget.persistentModelID != ordered.last?.persistentModelID { HairlineDivider() }
                                }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, Spacing.xs)
                .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
            }
        }
    }

    private func addButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.background)
                .frame(width: 44, height: 44)
                .background(Theme.ink, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }

    private func emptyTile(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(text)
                .font(.body)
                .foregroundStyle(Theme.muted)
            Button(action: perform) {
                Text(action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background(Theme.mint, in: .capsule)
                    .contentShape(.capsule)
            }
            .buttonStyle(.pressable)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
    }
}

// MARK: - Income and expenses

struct CashFlowBlocks: View {
    let month: PeriodSummary

    var body: some View {
        let kept = month.receivedMinor - month.spentMinor
        HStack(spacing: 12) {
            block(
                title: "Income", symbol: "arrow.down.left", color: Theme.mint,
                amount: month.receivedMinor,
                caption: month.receivedMinor > 0 ? "Net \(kept < 0 ? "-" : "+")\(Money.plain(abs(kept)))" : "None this month"
            )
            block(
                title: "Expenses", symbol: "arrow.up.right", color: Theme.pale,
                amount: month.spentMinor,
                caption: month.receivedMinor > 0
                    ? "\(Int((Double(month.spentMinor) / Double(month.receivedMinor) * 100).rounded()))% of income"
                    : month.period.label(for: month.interval)
            )
        }
    }

    private func block(title: String, symbol: String, color: Color, amount: Int, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.black, in: .circle)
                .accessibilityHidden(true)
            Spacer(minLength: 20)
            Text(title)
                .font(.subheadline)
            Text(Money.format(amount, currency: month.currency))
                .font(.title3.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, Spacing.xxs)
            Text(caption)
                .font(.caption)
                .opacity(0.7)
                .lineLimit(1)
                .padding(.top, 4)
        }
        .foregroundStyle(.black)
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
        .background(color, in: .rect(cornerRadius: Theme.radius, style: .continuous))
        .contentTransition(.numericText())
        .motion(Motion.smooth, value: amount)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Goals
