//  LedgerStore.swift
//  expense

import Foundation
import SwiftData

enum LedgerStore {
    static let schema = Schema([
        LedgerEntry.self,
        Merchant.self,
        BankAccount.self,
        SpendCategory.self,
        TrustedSender.self,
        CardStatement.self,
        SavingsGoal.self,
        Budget.self,
        RecurringPayment.self,
    ])

    static let demoKey = "demoMode"

    private static func open(_ name: String) -> ModelContainer {
        let directory = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: name)
        let configuration = ModelConfiguration(schema: schema, url: url)
        if let container = try? ModelContainer(for: schema, configurations: configuration) { return container }

        // Keep the unreadable store as a backup instead of crash-looping.
        let stamp = Int(Date.now.timeIntervalSince1970)
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(filePath: url.path + suffix)
            try? FileManager.default.moveItem(at: file, to: URL(filePath: url.path + ".broken-\(stamp)" + suffix))
        }
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the expense store: \(error)")
        }
    }

    static let container: ModelContainer = open("Expense.store")

    static let demoContainer: ModelContainer = open("Demo.store")

    static var isDemo: Bool { UserDefaults.standard.bool(forKey: demoKey) }

    static var active: ModelContainer { isDemo ? demoContainer : container }

    static func resetDemo() {
        let context = demoContainer.mainContext
        try? context.delete(model: LedgerEntry.self)
        try? context.delete(model: CardStatement.self)
        try? context.delete(model: BankAccount.self)
        try? context.delete(model: Merchant.self)
        try? context.delete(model: SavingsGoal.self)
        try? context.delete(model: Budget.self)
        try? context.delete(model: RecurringPayment.self)
        try? context.delete(model: SpendCategory.self)
        DemoData.seed(context)
        DemoData.seedPlan(context)
        try? context.save()
    }

    static let defaultCategories: [(String, String, String)] = [
        ("Food", "fork.knife", "E2733D"),
        ("Groceries", "cart", "5E9E4A"),
        ("Taxi", "car", "E0A526"),
        ("Rent", "house", "6A5ACD"),
        ("Bills", "bolt", "3A86C8"),
        ("Shopping", "bag", "C2497F"),
        ("Health", "cross.case", "D64545"),
        ("Fun", "popcorn", "8C6BC0"),
        ("Transfer", "arrow.left.arrow.right", "5F7480"),
        ("Other", "ellipsis", "8E8E93"),
    ]

    // Seeded categories never roasted.
    static let sensitiveDefaults: Set<String> = ["Rent", "Bills", "Health"]
    private static let sensitiveBackfillKey = "sensitiveCategoriesBackfilled"

    static func seedIfNeeded(_ context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<SpendCategory>())) ?? []
        guard existing.isEmpty else {
            backfillSensitive(existing)
            try? context.save()
            return
        }
        for (index, item) in defaultCategories.enumerated() {
            context.insert(SpendCategory(name: item.0, symbol: item.1, colorHex: item.2, sortOrder: index, isSensitive: sensitiveDefaults.contains(item.0)))
        }
        UserDefaults.standard.set(true, forKey: sensitiveBackfillKey)
        try? context.save()
    }

    // One-time flag for stores created earlier.
    private static func backfillSensitive(_ categories: [SpendCategory]) {
        guard !UserDefaults.standard.bool(forKey: sensitiveBackfillKey) else { return }
        for category in categories where sensitiveDefaults.contains(category.name) { category.isSensitive = true }
        UserDefaults.standard.set(true, forKey: sensitiveBackfillKey)
    }

    static let sampleMessages = """
    Card 420460******7985 used for OMR 3.250 at ROYAL FOOD COURT LLC  on 30/11/2026 17:15:45. Available limit OMR 506.390.
    OMR 1100.000 has been credited to your a/c 0319XXXXXXXX0015 on 29/11/2026 23:17:00. New Available Balance is OMR 1126.069.
    OMR 42.000 is debited from your a/c 0319XXXXXXXX0015 on 26/11/2026 01:44:38. New Available Balance is OMR 26.069.
    """

    static var preview: ModelContainer {
        let container = try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        DemoData.seed(context)
        return container
    }
}

struct ImportOutcome {
    var added = 0
    var duplicates = 0
    var ignored = 0
    var newPlaces: [Merchant] = []
    var statementsAdded = 0
    var reminders: [PaymentReminder] = []
    var paidReminderIDs: [String] = []
    var saveFailed = false

    var summary: String {
        if saveFailed { return "Couldn't save. Nothing was recorded." }
        var parts: [String] = []
        if added > 0 || statementsAdded == 0 {
            parts.append(added == 1 ? "1 transaction added" : "\(added) transactions added")
        }
        if statementsAdded > 0 {
            parts.append(statementsAdded == 1 ? "1 card statement added" : "\(statementsAdded) card statements added")
        }
        if duplicates > 0 { parts.append("\(duplicates) already recorded") }
        if ignored > 0 { parts.append("\(ignored) from unlisted senders ignored") }
        return parts.joined(separator: ", ")
    }
}

struct LedgerImporter {
    let context: ModelContext

    func isAllowed(sender: String?) -> Bool {
        let senders = (try? context.fetch(FetchDescriptor<TrustedSender>())) ?? []
        guard !senders.isEmpty, let sender, !sender.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
        let s = sender.lowercased()
        return senders.contains { allowed in
            let a = allowed.name.lowercased()
            return !a.isEmpty && s.contains(a)
        }
    }

    @discardableResult
    func importMessages(_ messages: [ParsedMessage], statements: [ParsedStatement] = [], sender: String?) -> ImportOutcome {
        var outcome = ImportOutcome()
        guard isAllowed(sender: sender) else {
            outcome.ignored = messages.count + statements.count
            return outcome
        }

        // Statements first, so payments settle.
        for statement in statements { add(statement, to: &outcome) }

        var seen = Set<String>()
        for message in messages {
            let fingerprint = message.fingerprint
            guard seen.insert(fingerprint).inserted, !exists(fingerprint) else {
                outcome.duplicates += 1
                continue
            }
            add(message, fingerprint: fingerprint, sender: sender, to: &outcome)
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            return ImportOutcome(saveFailed: true)
        }
        return outcome
    }

    private func add(_ statement: ParsedStatement, to outcome: inout ImportOutcome) {
        let fingerprint = statement.fingerprint
        guard !statementExists(fingerprint) else {
            outcome.duplicates += 1
            return
        }
        let record = CardStatement(
            fingerprint: fingerprint,
            outstandingMinor: statement.outstandingMinor,
            minimumMinor: statement.minimumMinor,
            currency: statement.currency,
            dueDate: statement.dueDate
        )
        context.insert(record)
        let card = account(number: statement.cardNumber, kind: .card)
        record.card = card
        outcome.statementsAdded += 1
        outcome.reminders.append(PaymentReminder(
            id: record.reminderID,
            cardName: card.displayName,
            minimumText: Money.format(statement.minimumMinor, currency: statement.currency),
            dueDate: statement.dueDate
        ))
    }

    private func add(_ message: ParsedMessage, fingerprint: String, sender: String?, to outcome: inout ImportOutcome) {
        // Second message completes the first.
        if message.isCardPayment, let destination = message.toAccountNumber {
            let card = account(number: destination, kind: .card)
            outcome.paidReminderIDs += settleStatements(of: card, paying: message.amountMinor)
            if let existing = matchingPayment(message, to: card) {
                if existing.account == nil, !message.accountNumber.isEmpty {
                    existing.account = account(number: message.accountNumber, kind: message.accountKind)
                }
                if message.accountNumber.isEmpty { existing.date = message.date }
                outcome.duplicates += 1
                return
            }
        }

        let entry = LedgerEntry(
            fingerprint: fingerprint,
            amountMinor: message.amountMinor,
            currency: message.currency,
            kind: message.kind,
            date: message.date,
            balanceMinor: message.balanceMinor,
            rawMessage: message.raw,
            sender: sender
        )
        context.insert(entry)
        entry.balanceCurrency = message.balanceCurrency
        if !message.accountNumber.isEmpty {
            entry.account = account(number: message.accountNumber, kind: message.accountKind)
        }
        if let destination = message.toAccountNumber {
            entry.toAccount = account(number: destination, kind: message.toAccountKind)
        }
        if let name = message.merchant {
            let (place, isNew) = findOrCreateMerchant(named: name)
            entry.merchant = place
            if isNew { outcome.newPlaces.append(place) }
        }
        outcome.added += 1
    }

    private func exists(_ fingerprint: String) -> Bool {
        var descriptor = FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.fingerprint == fingerprint })
        descriptor.fetchLimit = 1
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    private func statementExists(_ fingerprint: String) -> Bool {
        var descriptor = FetchDescriptor<CardStatement>(predicate: #Predicate { $0.fingerprint == fingerprint })
        descriptor.fetchLimit = 1
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    private func matchingPayment(_ message: ParsedMessage, to card: BankAccount) -> LedgerEntry? {
        card.incoming.first {
            $0.kind == .transfer
                && $0.amountMinor == message.amountMinor
                && abs($0.date.timeIntervalSince(message.date)) < 2 * 86_400
                && ($0.account == nil || message.accountNumber.isEmpty || $0.account?.number == message.accountNumber.uppercased())
        }
    }

    private func settleStatements(of card: BankAccount, paying amount: Int) -> [String] {
        // Oldest first; each statement consumes its minimum.
        var remaining = amount
        var settled: [CardStatement] = []
        for statement in card.statements.filter({ $0.paidAt == nil }).sorted(by: { $0.dueDate < $1.dueDate })
        where statement.minimumMinor <= remaining {
            remaining -= statement.minimumMinor
            statement.paidAt = .now
            settled.append(statement)
        }
        return settled.map(\.reminderID)
    }

    private func account(number: String, kind: AccountKind) -> BankAccount {
        var descriptor = FetchDescriptor<BankAccount>(predicate: #Predicate { $0.number == number })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return existing }
        // Banks mask cards differently.
        if kind == .card {
            let all = (try? context.fetch(FetchDescriptor<BankAccount>())) ?? []
            if let match = all.first(where: { $0.kind == .card && Self.sameCard($0.number, number) }) { return match }
        }
        let account = BankAccount(number: number, kind: kind)
        context.insert(account)
        return account
    }

    private static func sameCard(_ a: String, _ b: String) -> Bool {
        a.count >= 8 && b.count >= 8 && a.prefix(4) == b.prefix(4) && a.suffix(4) == b.suffix(4)
    }

    func merchant(named name: String) -> Merchant {
        findOrCreateMerchant(named: name).merchant
    }

    private func findOrCreateMerchant(named name: String) -> (merchant: Merchant, isNew: Bool) {
        let key = Merchant.key(for: name)
        var descriptor = FetchDescriptor<Merchant>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return (existing, false) }
        let merchant = Merchant(key: key, displayName: Merchant.prettyName(name))
        context.insert(merchant)
        return (merchant, true)
    }
}
