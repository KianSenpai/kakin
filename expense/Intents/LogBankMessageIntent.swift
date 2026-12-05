//
//  LogBankMessageIntent.swift
//  expense
//

import AppIntents
import Foundation
import SwiftData

struct LogBankMessageIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Bank Message"
    static let description = IntentDescription(
        "Reads a bank SMS and records the transaction in Expense.",
        categoryName: "Transactions"
    )
    static let openAppWhenRun = false

    @Parameter(title: "Message", description: "The full text of the bank SMS.")
    var message: String

    @Parameter(title: "Sender", description: "Who sent the message. Messages from senders not on your list are ignored.")
    var sender: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$message)") {
            \.$sender
        }
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = LedgerStore.container.mainContext
        LedgerStore.seedIfNeeded(context)

        // First run confirms shortcut setup.
        UserDefaults.standard.set(true, forKey: SetupKeys.shortcutConnected)

        var parsed = MessageParser.parseAll(message)
        let statements = MessageParser.parseStatements(message)
        if parsed.isEmpty && statements.isEmpty {
            // Unknown format: try on-device model.
            parsed = await MessageExtractor.aiFallback(for: message)
        }

        guard !parsed.isEmpty || !statements.isEmpty else {
            return .result(dialog: "Expense is connected. No transaction found in that message.")
        }

        let outcome = LedgerImporter(context: context).importMessages(parsed, statements: statements, sender: sender)
        WidgetSync.refresh(LedgerStore.active.mainContext)
        PaymentNotifier.cancel(outcome.paidReminderIDs)
        await PaymentNotifier.schedule(outcome.reminders)

        for place in outcome.newPlaces where place.category == nil {
            let source = parsed.first { $0.merchant.map(Merchant.key(for:)) == place.key }
            await PlaceNotifier.notifyNewPlace(
                name: place.displayName,
                key: place.key,
                amountText: source.map { Money.format($0.amountMinor, currency: $0.currency) }
            )
        }

        if outcome.ignored > 0 {
            return .result(dialog: "Skipped. \(sender ?? "This sender") isn't on your list of bank senders.")
        }
        if outcome.added == 0 && outcome.statementsAdded == 0 {
            return .result(dialog: "Already recorded.")
        }
        if let reminder = outcome.reminders.first, outcome.added == 0 {
            return .result(dialog: "Statement saved. Pay at least \(reminder.minimumText) by \(reminder.dueDate.formatted(.dateTime.day().month(.abbreviated))).")
        }
        guard let first = parsed.first else { return .result(dialog: "Recorded.") }
        let amount = Money.format(first.amountMinor, currency: first.currency)
        let verb = first.kind == .credit ? "Received" : (first.kind == .transfer ? "Transferred" : "Spent")
        let place = first.merchant.map { " at \(Merchant.prettyName($0))" } ?? ""
        return .result(dialog: "\(verb) \(amount)\(place).")
    }
}

nonisolated struct ExpenseShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogBankMessageIntent(),
            phrases: ["Log a bank message in \(.applicationName)"],
            shortTitle: "Log Bank Message",
            systemImageName: "text.bubble"
        )
    }
}
