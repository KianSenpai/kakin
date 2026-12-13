//  RecurringPayment.swift
//  expense

import Foundation
import SwiftData

nonisolated enum RecurrenceFrequency: String, Codable, CaseIterable, Identifiable, Sendable {
    case weekly, monthly, yearly

    var id: Self { self }

    var title: String { rawValue.capitalized }

    var component: Calendar.Component {
        switch self {
        case .weekly: .weekOfYear
        case .monthly: .month
        case .yearly: .year
        }
    }
}

@Model
final class RecurringPayment {
    var name: String
    var amountMinor: Int
    var currency: String
    var frequencyRaw: String
    /// First due date; later dates repeat from here.
    var startDate: Date
    var symbol: String
    var isActive: Bool
    var category: SpendCategory?

    init(name: String, amountMinor: Int, currency: String = ExchangeRates.home, frequency: RecurrenceFrequency, startDate: Date, symbol: String = "arrow.triangle.2.circlepath", category: SpendCategory?) {
        self.name = name
        self.amountMinor = amountMinor
        self.currency = currency
        self.frequencyRaw = frequency.rawValue
        self.startDate = startDate
        self.symbol = symbol
        self.isActive = true
        self.category = category
    }

    var frequency: RecurrenceFrequency { RecurrenceFrequency(rawValue: frequencyRaw) ?? .monthly }

    @MainActor var homeMinor: Int { ExchangeRates.shared.toHome(amountMinor, from: currency) ?? 0 }

    /// Due dates inside `interval`. Counting from the start date avoids day-of-month drift (31st).
    func dueDates(in interval: DateInterval, calendar: Calendar = .current) -> [Date] {
        guard isActive else { return [] }
        let unit = frequency.component
        let skipped = calendar.dateComponents([unit], from: startDate, to: interval.start).value(for: unit) ?? 0
        var step = max(skipped - 1, 0)
        var result: [Date] = []
        while let due = calendar.date(byAdding: unit, value: step, to: startDate), due < interval.end {
            if due >= interval.start { result.append(due) }
            step += 1
        }
        return result
    }

    func nextDue(after date: Date = .now, calendar: Calendar = .current) -> Date? {
        let start = calendar.startOfDay(for: date)
        return dueDates(in: DateInterval(start: start, end: calendar.date(byAdding: .year, value: 2, to: start) ?? start), calendar: calendar).first
    }
}

/// A due payment that no bank message has settled yet.
nonisolated struct Commitment: Identifiable {
    let payment: RecurringPayment
    let due: Date
    let homeMinor: Int
    var id: String { "\(payment.persistentModelID.hashValue)-\(due.timeIntervalSince1970)" }
}

extension RecurringPayment {
    /// Unsettled due dates in `interval`. A matching debit (same amount and currency, near or after the due date) settles one.
    @MainActor static func commitments(_ payments: [RecurringPayment], entries: [LedgerEntry], interval: DateInterval) -> [Commitment] {
        var unclaimed = entries.filter { $0.kind == .debit && $0.date >= interval.start.addingTimeInterval(-3 * 86_400) && $0.date < interval.end }
        var result: [Commitment] = []
        for payment in payments {
            for due in payment.dueDates(in: interval) {
                let earliest = due.addingTimeInterval(-3 * 86_400)
                if let match = unclaimed.firstIndex(where: { $0.amountMinor == payment.amountMinor && $0.currency == payment.currency && $0.date >= earliest }) {
                    unclaimed.remove(at: match)
                } else {
                    result.append(Commitment(payment: payment, due: due, homeMinor: payment.homeMinor))
                }
            }
        }
        return result.sorted { $0.due < $1.due }
    }
}
