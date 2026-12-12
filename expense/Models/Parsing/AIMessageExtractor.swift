//  AIMessageExtractor.swift
//  expense

import Foundation
import FoundationModels

@Generable
struct ExtractedTransaction {
    @Guide(description: "True only if the message reports a real money movement on a card or account. False for OTPs, promotions, and reminders.")
    var isTransaction: Bool

    @Guide(description: "debit for spending or money leaving, credit for money received, transfer for a move between the user's own accounts.", .anyOf(["debit", "credit", "transfer"]))
    var kind: String

    @Guide(description: "The transaction amount as plain digits with a dot, like 3.250. No currency or commas.")
    var amount: String

    @Guide(description: "Three-letter currency code of the amount, like OMR or USD.")
    var currency: String

    @Guide(description: "The card or account number exactly as written in the message, masked characters included. Empty if absent.")
    var accountNumber: String

    @Guide(description: "True if the number belongs to a card rather than a bank account.")
    var isCard: Bool

    @Guide(description: "The shop or place for a purchase. Empty for deposits and transfers.")
    var merchant: String

    @Guide(description: "Date and time in dd/MM/yyyy HH:mm:ss form if the message states one. Empty otherwise.")
    var dateText: String

    @Guide(description: "The balance or available limit after the transaction, as plain digits with a dot. Empty if absent.")
    var balance: String

    @Guide(description: "Three-letter currency code of the balance. Empty if absent.")
    var balanceCurrency: String
}

@Generable
struct ExtractedTransactions {
    @Guide(description: "One entry per transaction in the text.")
    var transactions: [ExtractedTransaction]
}

nonisolated enum MessageExtractor {
    static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static func aiFallback(for text: String) async -> [ParsedMessage] {
        guard isAvailable else { return [] }

        let chunks = MessageParser.unreadChunks(in: text)

        var result: [ParsedMessage] = []
        for chunk in chunks {
            guard !Task.isCancelled else { break }
            result += await ModelCall.run(timeout: .seconds(20)) { await extract(chunk) } ?? []
        }
        return result
    }

    private static func extract(_ chunk: String) async -> [ParsedMessage] {
        let instructions = """
            You read bank SMS messages and extract transactions. \
            Only report money that actually moved. Ignore one-time passcodes, ads, and reminders. \
            Copy numbers exactly as written in the message, keeping the decimal point. \
            Never invent values. Leave a field empty when the message doesn't state it.
            """

        var content: ExtractedTransactions?
        for _ in 0..<2 {
            let session = LanguageModelSession(instructions: instructions)
            if let response = try? await session.respond(
                to: "Extract the transactions from this message:\n\n\(chunk)",
                generating: ExtractedTransactions.self
            ) {
                content = response.content
                break
            }
        }
        guard let content else { return [] }

        let raw = chunk.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let items = content.transactions.filter(\.isTransaction)

        return items.enumerated().compactMap { index, item in
            guard let amountText = verifiedNumber(item.amount, in: chunk),
                  let amount = Money.minor(from: amountText), amount > 0
            else { return nil }
            let currency = item.currency.trimmingCharacters(in: .whitespaces).uppercased()
            guard currency.count == 3 else { return nil }

            let account = item.accountNumber.trimmingCharacters(in: .whitespaces).uppercased()
            let merchant = item.merchant.trimmingCharacters(in: .whitespaces)
            // Drop merchants the text doesn't contain.
            let knownMerchant = chunk.localizedCaseInsensitiveContains(merchant) ? merchant : ""
            let kind = EntryKind(rawValue: item.kind) ?? .debit
            let balanceCurrency = item.balanceCurrency.trimmingCharacters(in: .whitespaces).uppercased()

            return ParsedMessage(
                kind: kind,
                amountMinor: amount,
                currency: currency,
                accountNumber: account,
                accountKind: item.isCard ? .card : .account,
                merchant: knownMerchant.isEmpty || kind != .debit ? nil : knownMerchant,
                date: MessageParser.parseDate(item.dateText) ?? Date(),
                balanceMinor: verifiedNumber(item.balance, in: chunk).flatMap(Money.minor),
                balanceCurrency: balanceCurrency.count == 3 ? balanceCurrency : nil,
                raw: items.count > 1 ? "\(raw) #\(index + 1)" : raw
            )
        }
    }

    static func verifiedNumber(_ value: String, in text: String) -> String? {
        let wanted = value.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return nil }

        let tokens = text.matches(of: /\d[\d,]*(?:\.\d+)?/)
            .map { String($0.output).replacingOccurrences(of: ",", with: "") }
        if tokens.contains(wanted) { return wanted }

        func digits(_ s: String) -> String { s.filter(\.isNumber) }
        func trimmed(_ s: String) -> String { String(digits(s).reversed().drop { $0 == "0" }.reversed()) }
        let target = trimmed(wanted)
        guard !target.isEmpty else { return nil }
        return tokens.first { digits($0) == digits(wanted) } ?? tokens.first { trimmed($0) == target }
    }
}
