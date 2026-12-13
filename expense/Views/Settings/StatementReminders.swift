//  StatementReminders.swift
//  expense

import SwiftData
import SwiftUI

struct StatementReminders: View {
    @Query(
        filter: #Predicate<CardStatement> { !$0.isDismissed && $0.paidAt == nil },
        sort: \CardStatement.dueDate
    ) private var statements: [CardStatement]

    var body: some View {
        let due = statements.filter(\.showsReminder)
        if !due.isEmpty {
            VStack(spacing: 8) {
                ForEach(due) { statement in
                    ReminderBanner(statement: statement)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .motion(Motion.snappy, value: due.count)
        }
    }
}

private struct ReminderBanner: View {
    let statement: CardStatement
    @Environment(\.motion) private var motion

    var body: some View {
        let days = statement.daysUntilDue
        HStack(spacing: 12) {
            Image(systemName: days < 0 ? "exclamationmark.circle.fill" : "calendar.badge.clock")
                .font(.title3)
                .foregroundStyle(days < 0 ? AnyShapeStyle(Color.red) : AnyShapeStyle(Theme.brand))
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text("Pay \(Money.format(statement.minimumMinor, currency: statement.currency)) \(whenText(days))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(statement.card?.displayName ?? "Credit card") · \(Money.format(statement.outstandingMinor, currency: statement.currency)) owed in total")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            Button("Dismiss reminder", systemImage: "xmark") {
                motion.perform(Motion.snappy) { statement.isDismissed = true }
            }
            .labelStyle(.iconOnly)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.muted)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .buttonStyle(.pressable)
        }
        .padding(.leading, Spacing.md)
        .padding(.vertical, 4)
        .tileBackground(in: .rect(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    private func whenText(_ days: Int) -> String {
        switch days {
        case ..<0: "— overdue since \(statement.dueDate.formatted(.dateTime.day().month(.abbreviated)))"
        case 0: "today"
        case 1: "by tomorrow"
        default: "by \(statement.dueDate.formatted(.dateTime.day().month(.abbreviated)))"
        }
    }
}

#Preview {
    StatementReminders()
        .modelContainer(LedgerStore.preview)
}
