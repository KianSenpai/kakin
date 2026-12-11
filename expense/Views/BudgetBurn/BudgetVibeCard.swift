//  BudgetVibeCard.swift
//  expense

import SwiftData
import SwiftUI

struct BudgetVibeCard: View {
    @Query private var entries: [LedgerEntry]
    @Query private var budgets: [Budget]
    @State private var held: BudgetState?
    @State private var vm: BudgetVibeViewModel
    @State private var creatingBudget = false
    private let box = VibeEntryBox()

    init() {
        let box = box
        _vm = State(initialValue: BudgetVibeViewModel(generator: LiveVibeRoastGenerator(entries: {
            box.entries.compactMap { RoastEntry($0, currency: ExchangeRates.home) }
        })))
    }

    var body: some View {
        let _ = box.entries = entries
        let cycle = PeriodSummary(entries: entries, period: .month, interval: Period.month.interval(containing: .now))
        let limit = Budget.overallLimit(in: budgets)
        let metrics = Self.metrics(limit: limit, cycle: cycle, previous: held)
        let debits = entries.filter { $0.kind == .debit }
        let idle = debits.map(\.date).max().map { Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0 } ?? 0
        let input = VibeInput(
            scope: VibeScope(id: limit == nil ? "none" : "overall", periodStart: cycle.interval.start, currency: cycle.currency),
            state: metrics.state, intensity: metrics.intensity, transactionCount: debits.count, daysSinceLastTransaction: idle)

        BudgetVibeCardBody(metrics: metrics, vm: vm, onSetBudget: { creatingBudget = true })
            .padding(.horizontal)
            .onChange(of: metrics.state, initial: true) { old, new in
                held = new
                if vm.input == nil { vm.appear(input) } else { vm.stateChanged(old: old, new: new, input: input) }
            }
            .onChange(of: debits.count) { _, _ in vm.dataChangedWithoutStateChange(input) }
            .onDisappear { vm.cancel() }
            .appSheet(isPresented: $creatingBudget) { BudgetEditor(budget: nil) }
    }

    static func metrics(limit: Int?, cycle: PeriodSummary, previous: BudgetState?) -> VibeMetrics {
        guard let limit else {
            let (_, days) = BudgetStatus.cycleInputs(start: cycle.interval.start, end: cycle.interval.end)
            return VibeMetrics(state: .calm, intensity: 0, leftMinor: 0, perDayMinor: 0, daysLeft: max(1, days), spentFraction: 0, currency: cycle.currency, hasBudget: false)
        }
        let (day, days) = BudgetStatus.cycleInputs(start: cycle.interval.start, end: cycle.interval.end)
        let result = BudgetStatus.evaluate(monthlyBudget: limit, spent: cycle.spentMinor, day: day, daysInMonth: days, previous: previous)
        return VibeMetrics(
            state: result.state, intensity: result.intensity,
            leftMinor: limit - cycle.spentMinor,
            perDayMinor: BudgetStatus.remainingPerDay(monthlyBudget: limit, spent: cycle.spentMinor, day: day, daysInMonth: days),
            daysLeft: max(1, days - day + 1),
            spentFraction: min(max(Double(cycle.spentMinor) / Double(limit), 0), 1),
            currency: cycle.currency, hasBudget: true)
    }
}

@MainActor
final class VibeEntryBox {
    var entries: [LedgerEntry] = []
}

struct VibeMetrics: Equatable {
    var state: BudgetState
    var intensity: Double
    var leftMinor: Int
    var perDayMinor: Int
    var daysLeft: Int
    var spentFraction: Double
    var currency: String
    var hasBudget: Bool
}

extension BudgetState {
    var vibeTint: Color {
        switch self {
        case .calm: Color(rgb: 0x16A34A)
        case .alert: Color(rgb: 0xD97706)
        case .danger: Color(rgb: 0xEA580C)
        case .lifeSupport: Color(rgb: 0xE11D48)
        }
    }
}
