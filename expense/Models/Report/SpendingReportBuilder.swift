//  SpendingReportBuilder.swift
//  expense

import Foundation
import Observation
import SwiftData

struct OtherCurrencySpend: Identifiable, Equatable {
    let currency: String
    let spentText: String
    let count: Int
    var id: String { currency }
}

struct SpendingReportResult {
    struct Section: Identifiable {
        let report: CurrencyReport
        let narrative: ReportNarrative
        var id: String { report.id }
    }

    let request: ReportRequest
    let header: ReportHeader
    let sections: [Section]
    let generatedAt: Date
    var others: [OtherCurrencySpend] = []

    var isEmpty: Bool { sections.isEmpty }
    var usedModel: Bool { sections.contains { $0.narrative.usedModel } }
    var balanceLabel: String { request.isCard ? "Available limit" : "Balance" }
}

@Observable
final class SpendingReportBuilder {
    enum Phase: Equatable {
        case idle, aggregating, writing, finished, failed
    }

    private(set) var phase: Phase = .idle
    private(set) var result: SpendingReportResult?

    func build(_ request: ReportRequest, context: ModelContext, calendar: Calendar = .autoupdatingCurrent) async {
        phase = .aggregating
        result = nil

        let header = ReportHeader(
            accountName: request.accountName,
            periodLabel: request.kind.label(for: request.interval, calendar: calendar),
            startDate: ReportFormat.day(request.interval.start, calendar: calendar),
            endDate: ReportFormat.day(request.interval.end.addingTimeInterval(-1), calendar: calendar)
        )

        guard let transactions = Self.snapshot(request, context: context) else {
            phase = .failed
            return
        }
        let home = ExchangeRates.home
        let reports = await Task.detached(priority: .userInitiated) {
            ReportAggregator.build(
                transactions: transactions,
                accountNumber: request.accountNumber,
                kind: request.kind,
                interval: request.interval,
                previous: request.previous,
                homeCurrency: home,
                calendar: calendar
            )
        }.value
        guard !Task.isCancelled else { return }

        phase = .writing
        var sections: [SpendingReportResult.Section] = []
        for report in reports.prefix(1) {
            let writer = Task.detached(priority: .userInitiated) {
                await SpendingReportWriter.narrative(for: report, header: header)
            }
            let narrative = await withTaskCancellationHandler {
                await writer.value
            } onCancel: {
                writer.cancel()
            }
            sections.append(.init(report: report, narrative: narrative))
        }
        guard !Task.isCancelled else { return }

        let others = reports.dropFirst().map {
            OtherCurrencySpend(currency: $0.currency, spentText: Money.format($0.spentMinor, currency: $0.currency), count: $0.txCount)
        }
        result = SpendingReportResult(request: request, header: header, sections: sections, generatedAt: .now, others: others)
        phase = .finished
    }

    private static func snapshot(_ request: ReportRequest, context: ModelContext) -> [ReportTransaction]? {
        let start = request.previous.start
        let end = request.interval.end
        let descriptor = FetchDescriptor<LedgerEntry>(
            predicate: #Predicate { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date)]
        )
        guard let entries = try? context.fetch(descriptor) else { return nil }
        return entries.compactMap { entry in
            let number = entry.account?.number
            if let wanted = request.accountNumber, number != wanted { return nil }
            return ReportTransaction(
                amountMinor: entry.amountMinor,
                currency: entry.currency,
                date: entry.date,
                kind: entry.kind,
                accountNumber: number,
                seller: entry.merchant?.displayName,
                category: entry.category?.name,
                balanceMinor: entry.balanceMinor,
                balanceCurrency: entry.balanceCurrency
            )
        }
    }
}
