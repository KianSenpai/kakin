//  MessageParser.swift
//  expense

import Foundation

nonisolated struct ParsedMessage: Sendable, Hashable, Identifiable {
    let kind: EntryKind
    let amountMinor: Int
    let currency: String
    let accountNumber: String
    let accountKind: AccountKind
    let merchant: String?
    let date: Date
    let balanceMinor: Int?
    let balanceCurrency: String?
    var toAccountNumber: String? = nil
    var toAccountKind: AccountKind = .account
    let raw: String
    /// Set for messages without a date, so repeats on different days stay distinct.
    var fingerprintSalt = ""

    var id: String { fingerprint }
    var fingerprint: String { MessageParser.fingerprint(raw) + fingerprintSalt }

    var isCardPayment: Bool { kind == .transfer && toAccountKind == .card }
}

nonisolated struct ParsedStatement: Sendable, Hashable, Identifiable {
    let cardNumber: String
    let currency: String
    let outstandingMinor: Int
    let minimumMinor: Int
    let dueDate: Date
    let raw: String

    var id: String { fingerprint }
    var fingerprint: String { MessageParser.fingerprint(raw) }
}

nonisolated enum MessageParser {
    private static let amount = #"([\d,]+(?:\.\d+)?)"#
    private static let currency = #"([A-Z]{3})"#
    private static let account = #"([0-9Xx*]{4,})"#
    private static let date = #"(\d{1,2}/\d{1,2}/\d{4}\s+\d{1,2}:\d{2}(?::\d{2})?)"#

    private static let cardPurchase: NSRegularExpression = {
        let pattern = #"Card\s+"# + account
            + #"\s+used\s+for\s+"# + currency + #"\s*"# + amount
            + #"\s+at\s+(.+?)\s+on\s+"# + date
            + #"(?:\.?\s*Available\s+(?:limit|balance)\s+(?:is\s+)?"# + currency + #"\s*"# + amount + ")?"
        return regex(pattern)
    }()

    private static let accountMovement: NSRegularExpression = {
        let pattern = currency + #"\s*"# + amount
            + #"\s+(?:has\s+been|have\s+been|is|was)\s+(credited|debited)"#
            + #"\s+(?:to|from|in|into)\s+your\s+(?:a/c|acct|account)\s+"# + account
            + #"\s+on\s+"# + date
            + #"(?:\.?\s*(?:New\s+)?Available\s+Balance\s+is\s+"# + currency + #"\s*"# + amount + ")?"
        return regex(pattern)
    }()

    private static let transfer: NSRegularExpression = {
        let pattern = currency + #"\s*"# + amount
            + #"\s+(?:has\s+been|have\s+been|is|was)\s+debited\s+from\s+your\s+(?:a/c|acct|account)\s+"# + account
            + #"\s+and\s+credited\s+to\s+your\s+(?:a/c|acct|account)\s+"# + account
            + #"\s+on\s+"# + date
            + #"(?:\.?\s*(?:New\s+)?Available\s+Balance\s+is\s+"# + currency + #"\s*"# + amount + ")?"
        return regex(pattern)
    }()

    private static let received: NSRegularExpression = {
        let pattern = #"received\s+"# + currency + #"\s*"# + amount
            + #"\s+from\s+(.+?)\s+in\s+your\s+(?:a/c|acct|account)\s+"# + account
            + #"(?:[^\n]*?Txn\s+Id\s+([A-Z0-9]+))?"#
            + #"(?:\.?\s*Avl\s+Bal(?:ance)?\s+(?:is\s+)?"# + currency + #"\s*"# + amount + ")?"
        return regex(pattern)
    }()

    private static let cardPayment: NSRegularExpression = {
        let pattern = #"Your\s+(?:a/c|acct|account)\s+(?:no\.?\s+)?"# + account
            + #"\s+has\s+been\s+debited\s+for\s+an\s+amt\s+of\s+"# + currency + #"\s*"# + amount
            + #"\s+as\s+payment\s+towards\s+.+?Credit\s+Card\s+No\.?\s+"# + account
        return regex(pattern)
    }()

    private static let cardPaymentReceipt: NSRegularExpression = {
        let pattern = #"Payment\s+of\s+"# + currency + #"\s*"# + amount
            + #"\s+has\s+been\s+credited\s+(?:on|to)\s+your\s+card\s+"# + account
            + #"\s+on\s+"# + date
        return regex(pattern)
    }()

    private static let statement: NSRegularExpression = {
        let pattern = #"statement\s+for\s+card\s+"# + account
            + #"\s+has\s+been\s+sent\s+with\s+an\s+outstanding\s+amount\s+of\s+"# + currency + #"\s*-?\s*"# + amount
            + #"\.?\s*The\s+minimum\s+amount\s+of\s+"# + currency + #"\s*-?\s*"# + amount
            + #"\s+is\s+due\s+on\s+(\d{1,2}/\d{1,2}/\d{2,4})"#
        return regex(pattern)
    }()

    private static let cardRefund: NSRegularExpression = {
        let pattern = #"refund\s+of\s+"# + currency + #"\s*"# + amount
            + #"\s+from\s+(.+?)\s+has\s+been\s+(?:initiated|processed|credited)\s+(?:on|to)\s+your\s+card\s+"# + account
            + #"\s+on\s+"# + date
        return regex(pattern)
    }()

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    static func parseStatements(_ text: String) -> [ParsedStatement] {
        let ns = text as NSString
        return statement.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard
                let card = group(match, 1, ns),
                let currency = group(match, 2, ns),
                let outstanding = group(match, 3, ns).flatMap(Money.minor),
                let minimum = group(match, 5, ns).flatMap(Money.minor),
                let due = group(match, 6, ns).flatMap(parseDay)
            else { return nil }
            return ParsedStatement(
                cardNumber: card.uppercased(),
                currency: currency.uppercased(),
                outstandingMinor: outstanding,
                minimumMinor: minimum,
                dueDate: due,
                raw: collapse(ns.substring(with: match.range))
            )
        }
    }

    static func parseAll(_ text: String, receivedAt: Date = Date()) -> [ParsedMessage] {
        let daySalt = "|" + receivedAt.formatted(.iso8601.year().month().day())
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        var found: [(location: Int, message: ParsedMessage)] = []

        for match in cardPaymentReceipt.matches(in: text, range: range) {
            guard
                let currency = group(match, 1, ns),
                let amount = group(match, 2, ns).flatMap(Money.minor),
                let card = group(match, 3, ns),
                let date = group(match, 4, ns).flatMap(parseDate)
            else { continue }

            let message = ParsedMessage(
                kind: .transfer,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: "", // Not in message.
                accountKind: .account,
                merchant: nil,
                date: date,
                balanceMinor: nil,
                balanceCurrency: nil,
                toAccountNumber: card.uppercased(),
                toAccountKind: .card,
                raw: collapse(ns.substring(with: match.range))
            )
            found.append((match.range.location, message))
        }

        for match in cardRefund.matches(in: text, range: range) {
            guard
                let currency = group(match, 1, ns),
                let amount = group(match, 2, ns).flatMap(Money.minor),
                let merchant = group(match, 3, ns),
                let card = group(match, 4, ns),
                let date = group(match, 5, ns).flatMap(parseDate)
            else { continue }

            let message = ParsedMessage(
                kind: .credit,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: card.uppercased(),
                accountKind: .card,
                merchant: collapse(merchant),
                date: date,
                balanceMinor: nil,
                balanceCurrency: nil,
                raw: collapse(ns.substring(with: match.range))
            )
            found.append((match.range.location, message))
        }

        for match in cardPayment.matches(in: text, range: range) {
            guard
                let from = group(match, 1, ns),
                let currency = group(match, 2, ns),
                let amount = group(match, 3, ns).flatMap(Money.minor),
                let card = group(match, 4, ns)
            else { continue }

            let message = ParsedMessage(
                kind: .transfer,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: from.uppercased(),
                accountKind: .account,
                merchant: nil,
                date: receivedAt, // No date in message.
                balanceMinor: nil,
                balanceCurrency: nil,
                toAccountNumber: card.uppercased(),
                toAccountKind: .card,
                raw: collapse(ns.substring(with: match.range)),
                fingerprintSalt: daySalt
            )
            found.append((match.range.location, message))
        }

        for match in transfer.matches(in: text, range: range) {
            guard
                let currency = group(match, 1, ns),
                let amount = group(match, 2, ns).flatMap(Money.minor),
                let from = group(match, 3, ns),
                let to = group(match, 4, ns),
                let date = group(match, 5, ns).flatMap(parseDate)
            else { continue }

            let message = ParsedMessage(
                kind: .transfer,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: from.uppercased(),
                accountKind: .account,
                merchant: nil,
                date: date,
                balanceMinor: group(match, 7, ns).flatMap(Money.minor),
                balanceCurrency: group(match, 6, ns)?.uppercased(),
                toAccountNumber: to.uppercased(),
                raw: collapse(ns.substring(with: match.range))
            )
            found.append((match.range.location, message))
        }

        for match in cardPurchase.matches(in: text, range: range) {
            guard
                let account = group(match, 1, ns),
                let currency = group(match, 2, ns),
                let amount = group(match, 3, ns).flatMap(Money.minor),
                let merchant = group(match, 4, ns),
                let date = group(match, 5, ns).flatMap(parseDate)
            else { continue }

            let message = ParsedMessage(
                kind: .debit,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: account.uppercased(),
                accountKind: .card,
                merchant: collapse(merchant),
                date: date,
                balanceMinor: group(match, 7, ns).flatMap(Money.minor),
                balanceCurrency: group(match, 6, ns)?.uppercased(),
                raw: collapse(ns.substring(with: match.range))
            )
            found.append((match.range.location, message))
        }

        for match in accountMovement.matches(in: text, range: range) {
            guard
                let currency = group(match, 1, ns),
                let amount = group(match, 2, ns).flatMap(Money.minor),
                let verb = group(match, 3, ns),
                let account = group(match, 4, ns),
                let date = group(match, 5, ns).flatMap(parseDate)
            else { continue }

            let message = ParsedMessage(
                kind: verb.lowercased().hasPrefix("credit") ? .credit : .debit,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: account.uppercased(),
                accountKind: .account,
                merchant: nil,
                date: date,
                balanceMinor: group(match, 7, ns).flatMap(Money.minor),
                balanceCurrency: group(match, 6, ns)?.uppercased(),
                raw: collapse(ns.substring(with: match.range))
            )
            found.append((match.range.location, message))
        }

        for match in received.matches(in: text, range: range) {
            guard
                let currency = group(match, 1, ns),
                let amount = group(match, 2, ns).flatMap(Money.minor),
                let account = group(match, 4, ns)
            else { continue }

            let message = ParsedMessage(
                kind: .credit,
                amountMinor: amount,
                currency: currency.uppercased(),
                accountNumber: account.uppercased(),
                accountKind: .account,
                merchant: nil,
                date: receivedAt, // No date in message.
                balanceMinor: group(match, 7, ns).flatMap(Money.minor),
                balanceCurrency: group(match, 6, ns)?.uppercased(),
                raw: collapse(ns.substring(with: match.range)),
                fingerprintSalt: daySalt
            )
            found.append((match.range.location, message))
        }

        return found.sorted { $0.location < $1.location }.map(\.message)
    }

    static func unreadChunks(in text: String) -> [String] {
        let ns = text.replacingOccurrences(of: "\r\n", with: "\n") as NSString
        let full = NSRange(location: 0, length: ns.length)
        var ranges: [NSRange] = []
        for regex in [cardPayment, cardPaymentReceipt, cardRefund, statement, transfer, cardPurchase, accountMovement, received] {
            ranges += regex.matches(in: ns as String, range: full).map(\.range)
        }
        ranges.sort { $0.location < $1.location }

        var leftover = ""
        var cursor = 0
        for range in ranges where range.location >= cursor {
            leftover += ns.substring(with: NSRange(location: cursor, length: range.location - cursor))
            leftover += "\n\n"
            cursor = range.location + range.length
        }
        leftover += ns.substring(from: cursor)

        let hasAmount = #/\d[\d,]*\.\d{1,3}/#
        return leftover
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.firstMatch(of: hasAmount) != nil }
    }

    static func parse(_ text: String, receivedAt: Date = Date()) -> ParsedMessage? {
        parseAll(text, receivedAt: receivedAt).first
    }

    static func fingerprint(_ raw: String) -> String {
        collapse(raw).lowercased()
    }

    // MARK: Helpers

    private static func group(_ match: NSTextCheckingResult, _ index: Int, _ ns: NSString) -> String? {
        guard index < match.numberOfRanges else { return nil }
        let r = match.range(at: index)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }

    private static func collapse(_ s: String) -> String {
        s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func parseDay(_ string: String) -> Date? {
        let value = collapse(string)
        let yearLength = value.split(separator: "/").last?.count ?? 0
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = yearLength == 2 ? "d/M/yy" : "d/M/yyyy"
        return formatter.date(from: value)
    }

    static func parseDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        let value = collapse(string)
        for format in ["dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "d/M/yyyy H:mm:ss", "d/M/yyyy H:mm"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
}
