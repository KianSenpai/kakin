//  SummaryView.swift
//  expense

import Charts
import SwiftData
import SwiftUI

struct SummaryView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @AppStorage(Period.monthStartKey) private var monthStartDay = 1

    @State private var period: Period = .month
    @State private var anchor: Date = .now
    @State private var flow: Flow = .spent
    @State private var showImport = false
    @State private var showReport = false
    @State private var selectedAccount: PersistentIdentifier?
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize = 52

    var body: some View {
        let _ = monthStartDay
        let interval = period.interval(containing: anchor)
        let all = PeriodSummary(entries: entries, period: period, interval: interval)
        let scoped = selectedAccount == nil ? entries : entries.filter {
            $0.account?.persistentModelID == selectedAccount || $0.toAccount?.persistentModelID == selectedAccount
        }
        let summary = PeriodSummary(entries: scoped, period: period, interval: interval)
        let previous = PeriodSummary(
            entries: scoped,
            period: period,
            interval: period.interval(containing: period.shift(anchor, by: -1))
        )

        NavigationStack {
            ScrollView {
                let landscape = verticalSizeClass == .compact
                let columns = landscape && !entries.isEmpty
                    ? AnyLayout(HStackLayout(alignment: .top, spacing: 0))
                    : AnyLayout(VStackLayout(spacing: Spacing.xl))
                columns {
                    if entries.isEmpty {
                        emptyLedger
                    } else {
                        VStack(spacing: Spacing.xl) {
                            header(summary, previous: previous)
                            VStack(spacing: Spacing.sm) {
                                FlowToggle(flow: $flow)
                                PeriodTabs(period: $period)
                                periodNavigator(interval)
                            }
                            TrendChart(summary: summary, previous: previous, entries: scoped, flow: flow)
                            BudgetVibeCard()
                        }
                        .frame(maxWidth: .infinity)

                        VStack(spacing: Spacing.xl) {
                            if flow == .spent, summary.spentMinor > 0 {
                                CategoryShareCard(summary: summary)
                            }
                            CardsRow(accounts: accounts, summary: all)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 24)
                .frame(maxWidth: landscape ? .infinity : 600)
                .frame(maxWidth: .infinity)
                .animation(.snappy(duration: 0.3), value: interval)
                .animation(.snappy(duration: 0.3), value: flow)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) { StatementReminders() }
            .background(Theme.background)
            .navigationTitle("Overview")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: accounts.count) { _, _ in
                if !accounts.contains(where: { $0.persistentModelID == selectedAccount }) { selectedAccount = nil }
            }
            .toolbar {
                if !entries.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Spending report", systemImage: "doc.text.magnifyingglass") { showReport = true }
                    }
                }
            }
            .appSheet(isPresented: $showImport) { ImportView() }
            .appSheet(isPresented: $showReport) { SpendingReportFlow() }
        }
    }

    private var accountMenu: some View {
        let current = accounts.first { $0.persistentModelID == selectedAccount }
        return Menu {
            Picker("Account", selection: $selectedAccount) {
                Text("All accounts").tag(PersistentIdentifier?.none)
                ForEach(accounts) { Text($0.displayName).tag(Optional($0.persistentModelID)) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(current?.displayName ?? "All accounts")
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xxs)
            .background(Theme.tile, in: .capsule)
            .frame(minHeight: TouchTarget.minimum)
            .contentShape(.rect)
        }
        .accessibilityLabel("Account")
    }

    private func header(_ summary: PeriodSummary, previous: PeriodSummary) -> some View {
        let now = summary.total(for: flow)
        let before = previous.total(for: flow)
        return VStack(spacing: 8) {
            HStack(spacing: Spacing.xs) {
                Text(flow == .spent ? "Total spent" : "Total received")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                accountMenu
            }
            ShrinkToFit {
                Odometer(
                    value: Money.double(now),
                    format: .currency(code: summary.currency),
                    showsDelta: false,
                    style: OdometerStyle(up: Theme.accent, down: Theme.accentText, ink: Theme.ink, muted: Theme.muted)
                )
                .font(.system(size: heroSize, design: .rounded))
                .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal)
            if before > 0 {
                let change = Double(now - before) / Double(before)
                let good = flow == .spent ? change <= 0 : change >= 0
                Label(
                    "\(abs(Int((change * 100).rounded())))% \(change >= 0 ? "more" : "less") than last \(summary.period.unitName)",
                    systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right"
                )
                .font(.footnote.weight(.bold))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, Spacing.xs)
                .background(good ? Theme.mint : Theme.pink.opacity(0.9), in: .capsule)
            }
        }
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
    }

    private func periodNavigator(_ interval: DateInterval) -> some View {
        HStack {
            Button("Previous \(period.unitName)", systemImage: "chevron.left") {
                anchor = period.shift(anchor, by: -1)
            }
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            Spacer()
            Button {
                anchor = .now
            } label: {
                Text(period.label(for: interval))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .disabled(period.isCurrent(interval))
            .accessibilityHint(period.isCurrent(interval) ? "" : "Jumps back to the current \(period.unitName)")
            Spacer()
            Button("Next \(period.unitName)", systemImage: "chevron.right") {
                anchor = period.shift(anchor, by: 1)
            }
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .disabled(interval.end > .now)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.body.weight(.semibold))
        .tint(Theme.brand)
        .padding(.horizontal, 16)
    }

    private var emptyLedger: some View {
        VStack(spacing: Spacing.lg) {
            GlyphTile(symbol: "text.bubble.fill", tint: .white, size: 84, shape: .rounded, brandFill: true)
            Text("No transactions yet")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text("Paste bank messages, or set up the Shortcuts automation in Settings to record them as they arrive.")
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button {
                showImport = true
            } label: {
                Text("Paste messages")
                    .font(.headline)
                    .padding(.horizontal, Spacing.xxl)
                    .padding(.vertical, Spacing.md)
                    .background(Theme.brand, in: .capsule)
                    .foregroundStyle(Theme.onBrand)
            }
        }
        .padding(32)
        .padding(.top, Spacing.hero)
    }
}

// MARK: - Toggles

private struct FlowToggle: View {
    @Binding var flow: Flow
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Flow.allCases) { item in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { flow = item }
                } label: {
                    Text(item.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(flow == item ? .white : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if flow == item {
                                RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                                    .fill(Theme.brandDeep)
                                    .matchedGeometryEffect(id: "flow", in: namespace)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(flow == item ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.surface, in: .rect(cornerRadius: Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
        .frame(maxWidth: 340)
        .padding(.horizontal)
    }
}

private struct PeriodTabs: View {
    @Binding var period: Period
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Period.allCases) { item in
                let selected = period == item
                Button {
                    withAnimation(.snappy(duration: 0.25)) { period = item }
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Color.black : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: TouchTarget.minimum)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.accent)
                                    .matchedGeometryEffect(id: "period", in: namespace)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(Spacing.xxs)
        .background(Theme.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.tile, lineWidth: 1))
        .frame(maxWidth: 340)
        .padding(.horizontal)
    }
}
