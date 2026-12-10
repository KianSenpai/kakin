//  Models.swift
//  expense

import Foundation
import SwiftData

nonisolated enum EntryKind: String, Codable, CaseIterable, Sendable {
    case debit
    case credit
    case transfer
}

nonisolated enum AccountKind: String, Codable, Sendable {
    case card
    case account
}

@Model
final class LedgerEntry {
    /// Dedupe key.
    @Attribute(.unique) var fingerprint: String
    /// Thousandths: 3.250 → 3250.
    var amountMinor: Int
    var currency: String
    var kindRaw: String
    var date: Date
    var balanceMinor: Int?
    var balanceCurrency: String?
    var rawMessage: String
    var sender: String?
    var importedAt: Date

    var account: BankAccount?
    var toAccount: BankAccount?
    var merchant: Merchant?
    var categoryOverride: SpendCategory?

    init(
        fingerprint: String,
        amountMinor: Int,
        currency: String,
        kind: EntryKind,
        date: Date,
        balanceMinor: Int?,
        rawMessage: String,
        sender: String?
    ) {
        self.fingerprint = fingerprint
        self.amountMinor = amountMinor
        self.currency = currency
        self.kindRaw = kind.rawValue
        self.date = date
        self.balanceMinor = balanceMinor
        self.rawMessage = rawMessage
        self.sender = sender
        self.importedAt = .now
    }

    var kind: EntryKind { EntryKind(rawValue: kindRaw) ?? .debit }
    var category: SpendCategory? { categoryOverride ?? merchant?.category }

    var title: String {
        if let merchant { return merchant.displayName }
        switch kind {
        case .credit: return "Deposit"
        case .debit: return "Account debit"
        case .transfer: return "Transfer to \(toAccount?.displayName ?? "another account")"
        }
    }

    var kindLabel: String {
        switch kind {
        case .debit: "Spent"
        case .credit: isRefund ? "Refund" : "Received"
        case .transfer: "Transfer"
        }
    }

    var signedAmountText: String {
        let text = Money.format(amountMinor, currency: currency)
        return kind == .credit ? "+" + text : text
    }
}

@Model
final class Merchant {
    @Attribute(.unique) var key: String
    var displayName: String
    var category: SpendCategory?

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.merchant)
    var entries: [LedgerEntry] = []

    init(key: String, displayName: String) {
        self.key = key
        self.displayName = displayName
    }

    nonisolated static func key(for name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ").uppercased()
    }

    nonisolated static func prettyName(_ raw: String) -> String {
        let keepUpper: Set<String> = ["LLC", "SAOG", "SAOC", "WLL", "W.L.L", "SPC", "LTD", "ATM", "POS", "KFC", "UAE", "USA"]
        return raw.split(whereSeparator: \.isWhitespace).map { word in
            let s = String(word)
            return keepUpper.contains(s.uppercased()) ? s.uppercased() : s.capitalized
        }
        .joined(separator: " ")
    }
}

@Model
final class BankAccount {
    @Attribute(.unique) var number: String
    var kindRaw: String
    var nickname: String?

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.account)
    var entries: [LedgerEntry] = []

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.toAccount)
    var incoming: [LedgerEntry] = []

    @Relationship(deleteRule: .nullify, inverse: \CardStatement.card)
    var statements: [CardStatement] = []

    init(number: String, kind: AccountKind) {
        self.number = number
        self.kindRaw = kind.rawValue
    }

    var kind: AccountKind { AccountKind(rawValue: kindRaw) ?? .account }

    var lastDigits: String { String(number.filter(\.isNumber).suffix(4)) }

    var displayName: String {
        if let nickname, !nickname.isEmpty { return nickname }
        return "\(kind == .card ? "Card" : "Account") ••\u{2009}\(lastDigits)"
    }

    var symbol: String { kind == .card ? "creditcard" : "building.columns" }

    var network: CardNetwork? { kind == .card ? CardNetwork.detect(from: number) : nil }
}

@Model
final class CardStatement {
    /// Dedupe key.
    @Attribute(.unique) var fingerprint: String
    var outstandingMinor: Int
    var minimumMinor: Int
    var currency: String
    var dueDate: Date
    var receivedAt: Date
    var isDismissed: Bool
    var paidAt: Date?
    var card: BankAccount?

    init(fingerprint: String, outstandingMinor: Int, minimumMinor: Int, currency: String, dueDate: Date) {
        self.fingerprint = fingerprint
        self.outstandingMinor = outstandingMinor
        self.minimumMinor = minimumMinor
        self.currency = currency
        self.dueDate = dueDate
        self.receivedAt = .now
        self.isDismissed = false
    }

    var reminderID: String { "statement-" + fingerprint }

    var showsReminder: Bool {
        guard !isDismissed, paidAt == nil else { return false }
        let start = Calendar.current.date(byAdding: .day, value: -7, to: dueDate) ?? dueDate
        return Date.now >= start
    }

    var daysUntilDue: Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: dueDate).day ?? 0
    }
}

@Model
final class SpendCategory {
    var name: String
    var symbol: String
    var colorHex: String
    var sortOrder: Int
    var isSensitive: Bool = false

    @Relationship(deleteRule: .nullify, inverse: \Merchant.category)
    var merchants: [Merchant] = []

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.categoryOverride)
    var overrides: [LedgerEntry] = []

    init(name: String, symbol: String, colorHex: String, sortOrder: Int, isSensitive: Bool = false) {
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.isSensitive = isSensitive
    }
}

@Model
final class SavingsGoal {
    var name: String
    var symbol: String
    var colorHex: String
    var targetMinor: Int
    var savedMinor: Int
    var deadline: Date?
    var createdAt: Date

    init(name: String, symbol: String, colorHex: String, targetMinor: Int, savedMinor: Int, deadline: Date? = nil, createdAt: Date = .now) {
        self.name = name
        self.symbol = symbol
        self.colorHex = colorHex
        self.targetMinor = targetMinor
        self.savedMinor = savedMinor
        self.deadline = deadline
        self.createdAt = createdAt
    }

    var remainingMinor: Int { max(targetMinor - savedMinor, 0) }
    var progress: Double { targetMinor > 0 ? min(Double(savedMinor) / Double(targetMinor), 1) : 0 }
}

@Model
final class Budget {
    var limitMinor: Int
    var category: SpendCategory?

    init(limitMinor: Int, category: SpendCategory?) {
        self.limitMinor = limitMinor
        self.category = category
    }

    static func overallLimit(in budgets: [Budget]) -> Int? {
        budgets.first { $0.category == nil && $0.limitMinor > 0 }?.limitMinor
    }
}

@Model
final class TrustedSender {
    @Attribute(.unique) var name: String
    var addedAt: Date

    init(name: String) {
        self.name = name
        self.addedAt = .now
    }
}

nonisolated enum Money {
    static let scale = 1000

    static func decimal(_ minor: Int) -> Decimal {
        Decimal(minor) / Decimal(scale)
    }

    static func double(_ minor: Int) -> Double {
        Double(minor) / Double(scale)
    }

    static func minor(from string: String) -> Int? {
        let cleaned = string.replacingOccurrences(of: ",", with: "")
        guard var value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        value *= Decimal(scale)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }

    static func format(_ minor: Int, currency: String) -> String {
        decimal(minor).formatted(.currency(code: currency))
    }
}
