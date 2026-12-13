//  PlanRows.swift
//  expense

import SwiftData
import SwiftUI

struct GoalCard: View {
    let goal: SavingsGoal

    var body: some View {
        let color = Color(hex: goal.colorHex)
        let pace = GoalPace(goal: goal)

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                GlyphTile(symbol: goal.symbol, tint: color, size: 48, shape: .rounded)
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    if let deadline = goal.deadline {
                        Text("By \(deadline.formatted(.dateTime.month(.abbreviated).year()))")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 8)
                Text("\(Int((goal.progress * 100).rounded()))%")
                    .font(.title3.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .motion(Motion.smooth, value: goal.progress)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Money.format(goal.savedMinor, currency: ExchangeRates.home))
                        .font(.title2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .motion(Motion.smooth, value: goal.savedMinor)
                    Text("of \(Money.plain(goal.targetMinor))")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.ink.opacity(0.1))
                        Capsule().fill(color)
                            .frame(width: max(proxy.size.width * goal.progress, goal.progress > 0 ? 10 : 0))
                            .motion(Motion.smooth, value: goal.progress)
                    }
                }
                .frame(height: 10)
                .accessibilityHidden(true)
                HStack {
                    Text("Your progress")
                    Spacer()
                    Text("\(Money.plain(goal.remainingMinor)) left").monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(Theme.muted)
            }

            if goal.savedMinor >= goal.targetMinor {
                banner("Goal reached", symbol: "checkmark.circle", fill: Theme.mint)
            } else if let pace, pace.isBehind {
                banner(
                    "Behind schedule. Save \(Money.format(pace.monthlyNeededMinor, currency: ExchangeRates.home)) a month to finish on time.",
                    symbol: "exclamationmark.circle", fill: Theme.accent
                )
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func banner(_ text: String, symbol: String, fill: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.black)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill, in: .rect(cornerRadius: Radius.md, style: .continuous))
    }
}

// MARK: - Recurring

struct RecurringRow: View {
    let payment: RecurringPayment

    var body: some View {
        let next = payment.nextDue()
        HStack(spacing: 14) {
            GlyphTile(symbol: payment.symbol, tint: payment.category?.color ?? Theme.pale, size: 44, shape: .rounded)
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(payment.isActive ? "\(payment.frequency.title)\(next.map { " · next \($0.formatted(.dateTime.day().month(.abbreviated)))" } ?? "")" : "Paused")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Text(Money.format(payment.amountMinor, currency: payment.currency))
                .font(.body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Budgets

struct BudgetRow: View {
    let budget: Budget
    let month: PeriodSummary

    var body: some View {
        let spent = budget.category.map(month.budgetSpent(in:)) ?? month.budgetSpentMinor
        let ratio = budget.limitMinor > 0 ? Double(spent) / Double(budget.limitMinor) : 0
        let over = ratio > 1
        let color = budget.category?.color ?? Theme.pale

        HStack(spacing: 14) {
            GlyphTile(symbol: budget.category?.symbol ?? "banknote", tint: color, size: 44, shape: .rounded)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(budget.category?.name ?? "All spending")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(over ? "Over by \(Money.plain(spent - budget.limitMinor))" : "\(Money.plain(budget.limitMinor - spent)) left")
                        .font(.footnote.weight(over ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(over ? Theme.accentText : Theme.muted)
                        .contentTransition(.numericText())
                        .motion(Motion.smooth, value: spent)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.ink.opacity(0.1))
                        Capsule().fill(over ? Theme.accentText : (ratio >= 0.8 ? Theme.accent : color))
                            .frame(width: max(proxy.size.width * min(ratio, 1), spent > 0 ? 8 : 0))
                            .motion(Motion.smooth, value: ratio)
                    }
                }
                .frame(height: 8)
                .accessibilityHidden(true)
                Text("\(Money.plain(spent)) of \(Money.plain(budget.limitMinor))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    PlanView()
        .modelContainer(LedgerStore.preview)
}
