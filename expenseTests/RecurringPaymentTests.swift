//  RecurringPaymentTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

struct RecurringPaymentTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    private func month(_ y: Int, _ m: Int) -> DateInterval {
        DateInterval(start: date(y, m, 1), end: date(y, m + 1, 1))
    }

    private func rent(from start: Date) -> RecurringPayment {
        RecurringPayment(name: "Rent", amountMinor: 180_000, frequency: .monthly, startDate: start, category: nil)
    }

    private func debit(_ minor: Int, on day: Date) -> LedgerEntry {
        LedgerEntry(fingerprint: UUID().uuidString, amountMinor: minor, currency: "OMR", kind: .debit, date: day, balanceMinor: nil, rawMessage: "", sender: nil)
    }

    @Test func monthlyDueDatesStartAtFirstDueAndSkipEarlierMonths() {
        let payment = rent(from: date(2026, 3, 31))
        #expect(payment.dueDates(in: month(2026, 2), calendar: calendar).isEmpty)
        #expect(payment.dueDates(in: month(2026, 4), calendar: calendar).count == 1)
        #expect(payment.dueDates(in: month(2026, 3), calendar: calendar) == [date(2026, 3, 31)])
    }

    @Test func weeklyHasSeveralDueDatesInAMonth() {
        let payment = RecurringPayment(name: "Gym", amountMinor: 5_000, frequency: .weekly, startDate: date(2026, 1, 1), category: nil)
        #expect(payment.dueDates(in: month(2026, 6), calendar: calendar).count >= 4)
    }

    @Test @MainActor func matchingDebitSettlesCommitment() {
        let payment = rent(from: date(2026, 6, 1))
        let open = RecurringPayment.commitments([payment], entries: [], interval: month(2026, 6))
        #expect(open.count == 1)
        let paid = RecurringPayment.commitments([payment], entries: [debit(180_000, on: date(2026, 6, 2))], interval: month(2026, 6))
        #expect(paid.isEmpty)
    }

    @Test @MainActor func pausedPaymentCommitsNothing() {
        let payment = rent(from: date(2026, 6, 1))
        payment.isActive = false
        #expect(RecurringPayment.commitments([payment], entries: [], interval: month(2026, 6)).isEmpty)
    }
}
