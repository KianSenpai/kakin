//  ExchangeRates.swift
//  expense

import Foundation
import Observation

@Observable
final class ExchangeRates {
    static let shared = ExchangeRates()
    nonisolated static let home = "OMR"

    static let defaults: [String: String] = [
        "USD": "0.3845",
        "AED": "0.1047",
        "SAR": "0.1025",
        "QAR": "0.1056",
        "BHD": "1.0226",
        "KWD": "1.2500",
        "CAD": "0.2800",
        "AUD": "0.2500",
        "EUR": "0.4400",
        "GBP": "0.5000",
    ]

    private static let storageKey = "exchangeRates"

    private var custom: [String: String]

    init() {
        custom = UserDefaults.standard.dictionary(forKey: Self.storageKey) as? [String: String] ?? [:]
    }

    func text(for currency: String) -> String {
        custom[currency] ?? Self.defaults[currency] ?? ""
    }

    func setText(_ text: String, for currency: String) {
        custom[currency] = text.replacingOccurrences(of: ",", with: ".")
        UserDefaults.standard.set(custom, forKey: Self.storageKey)
    }

    func rate(for currency: String) -> Decimal? {
        if currency == Self.home { return 1 }
        guard let rate = Decimal(string: text(for: currency), locale: Locale(identifier: "en_US_POSIX")), rate > 0 else { return nil }
        return rate
    }

    func toHome(_ minor: Int, from currency: String) -> Int? {
        guard let rate = rate(for: currency) else { return nil }
        var value = Decimal(minor) * rate
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .plain)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

extension LedgerEntry {
    var isForeign: Bool { currency != ExchangeRates.home }

    @MainActor var homeMinor: Int {
        ExchangeRates.shared.toHome(amountMinor, from: currency) ?? 0
    }

    var isRefund: Bool { kind == .credit && merchant != nil }

    var affectsSpending: Bool { kind == .debit || isRefund }

    @MainActor var spendMinor: Int { kind == .debit ? homeMinor : (isRefund ? -homeMinor : 0) }

    @MainActor var homeAmountText: String? {
        guard isForeign, let converted = ExchangeRates.shared.toHome(amountMinor, from: currency) else { return nil }
        return "≈ " + Money.format(converted, currency: ExchangeRates.home)
    }
}
