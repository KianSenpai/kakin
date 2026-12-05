//
//  SummaryView.swift
//  expense
//

import Charts
import SwiftData
import SwiftUI

struct SummaryView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]

    @State private var period: Period = .month
    @State private var anchor: Date = .now
    @State private var flow: Flow = .spent
    @State private var showImport = false
    @State private var selectedAccount: PersistentIdentifier?
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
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
                    : AnyLayout(VStackLayout(spacing: 24))
                columns {
                    if entries.isEmpty {
                        emptyLedger
                    } else {
                        VStack(spacing: 24) {
                            header(summary, previous: previous)
                            FlowToggle(flow: $flow)
                            PeriodTabs(period: $period)
                            periodNavigator(interval)
                            TrendChart(summary: summary, previous: previous, flow: flow)
                            InsightCard(summary: summary)
                        }
                        .frame(maxWidth: .infinity)

                        VStack(spacing: 24) {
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
            .onChange(of: accounts.count) { _, _ in
                if !accounts.contains(where: { $0.persistentModelID == selectedAccount }) { selectedAccount = nil }
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showImport) { ImportView() }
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
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.tile, in: .capsule)
        }
        .accessibilityLabel("Account")
    }

    private func header(_ summary: PeriodSummary, previous: PeriodSummary) -> some View {
        let now = summary.total(for: flow)
        let before = previous.total(for: flow)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(flow == .spent ? "Total spent" : "Total received")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                accountMenu
            }
            MoneyHero(text: Money.format(now, currency: summary.currency), size: 52, weight: .heavy)
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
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
                .padding(.vertical, 6)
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
            Spacer()
            Button {
                anchor = .now
            } label: {
                Text(period.label(for: interval))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
            }
            .disabled(period.isCurrent(interval))
            .accessibilityHint(period.isCurrent(interval) ? "" : "Jumps back to the current \(period.unitName)")
            Spacer()
            Button("Next \(period.unitName)", systemImage: "chevron.right") {
                anchor = period.shift(anchor, by: 1)
            }
            .disabled(interval.end > .now)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.body.weight(.semibold))
        .tint(Theme.brand)
        .padding(.horizontal, 28)
        .frame(minHeight: 32)
    }

    private var emptyLedger: some View {
        VStack(spacing: 18) {
            GlyphTile(symbol: "text.bubble.fill", tint: Theme.brand, size: 84, shape: .rounded)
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
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(Theme.brand, in: .capsule)
                    .foregroundStyle(.white)
            }
        }
        .padding(32)
        .padding(.top, 60)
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
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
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
        .background(Theme.surface, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
        .frame(maxWidth: 300)
        .padding(.horizontal)
    }
}

private struct PeriodTabs: View {
    @Binding var period: Period

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Period.allCases) { item in
                let selected = period == item
                Button {
                    withAnimation(.snappy(duration: 0.25)) { period = item }
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Color.black : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Theme.accent : Theme.tile, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal)
    }
}

// MARK: - Chart

private struct ChartPoint: Identifiable {
    let date: Date
    let value: Int
    var id: Date { date }
}

private struct TrendChart: View {
    let summary: PeriodSummary
    let previous: PeriodSummary
    let flow: Flow

    @State private var rawSelection: Date?

    var body: some View {
        let current = summary.runningTotals(for: flow, cutoff: .now).map { ChartPoint(date: $0.start, value: $0.totalMinor) }
        let dates = summary.buckets(for: flow).map(\.start)
        let prior = zip(dates, previous.runningTotals(for: flow)).map { ChartPoint(date: $0, value: $1.totalMinor) }
        let maxValue = max(current.map(\.value).max() ?? 0, prior.map(\.value).max() ?? 0, 1)
        let shown = rawSelection.flatMap { date in current.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
            ?? current.last

        VStack(spacing: 12) {
            Chart {
                ForEach(prior) { point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Total", Money.double(point.value)),
                        series: .value("Series", "Previous")
                    )
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .interpolationMethod(.catmullRom)
                }

                ForEach(current) { point in
                    AreaMark(
                        x: .value("Date", point.date),
                        yStart: .value("Base", 0),
                        yEnd: .value("Total", Money.double(point.value)),
                        series: .value("Series", "Current")
                    )
                    .foregroundStyle(Theme.brand.opacity(0.14))
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Total", Money.double(point.value)),
                        series: .value("Series", "Current")
                    )
                    .foregroundStyle(Theme.brand)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.catmullRom)
                }

                if let shown {
                    RuleMark(x: .value("Selected", shown.date))
                        .foregroundStyle(Theme.brand.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                        .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            Tooltip(point: shown, currency: summary.currency, period: summary.period)
                        }

                    PointMark(x: .value("Selected", shown.date), y: .value("Total", Money.double(shown.value)))
                        .symbol {
                            Circle()
                                .strokeBorder(Theme.brand, lineWidth: 3)
                                .background(Circle().fill(Theme.surface))
                                .frame(width: 14, height: 14)
                        }
                }
            }
            .chartYScale(domain: 0...(Money.double(maxValue) * 1.45))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: summary.period.bucket, count: summary.period.axisStride)) {
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                        .foregroundStyle(Theme.muted.opacity(0.35))
                    AxisValueLabel(format: summary.period.axisFormat)
                        .foregroundStyle(Theme.muted)
                        .font(.footnote)
                }
            }
            .chartXSelection(value: $rawSelection)
            // About 30% of visible height.
            .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.3, 190), 280) }
            .accessibilityLabel("Running total for the \(summary.period.unitName), compared with the previous \(summary.period.unitName)")

            HStack(spacing: 18) {
                legend(Theme.brand, summary.period.isCurrent(summary.interval) ? "This \(summary.period.unitName)" : summary.period.label(for: summary.interval))
                legend(Theme.accent, "Previous \(summary.period.unitName)")
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal)
        .padding(.top, 40)
        .sensoryFeedback(.selection, trigger: shown?.date)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 4)
            Text(text)
        }
    }
}

private struct Tooltip: View {
    let point: ChartPoint
    let currency: String
    let period: Period

    var body: some View {
        VStack(spacing: 1) {
            Text(Money.format(point.value, currency: currency))
                .font(.caption.weight(.bold))
                .monospacedDigit()
            Text(point.date.formatted(period == .day ? .dateTime.hour() : (period == .year ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated))))
                .font(.caption2)
                .opacity(0.75)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.brandDeep, in: .rect(cornerRadius: 10, style: .continuous))
        .softShadow(radius: 10, y: 4)
    }
}

// MARK: - Insight card

private struct InsightCard: View {
    let summary: PeriodSummary

    var body: some View {
        NavigationLink {
            EntriesListView(title: summary.period.label(for: summary.interval), entries: summary.entries)
        } label: {
            HStack(spacing: 16) {
                if summary.receivedMinor > 0 {
                    ProgressRing(progress: Double(summary.spentMinor) / Double(summary.receivedMinor), track: .black.opacity(0.15), fill: .black, text: .black)
                        .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Spent of income")
                            .font(.subheadline)
                            .foregroundStyle(.black.opacity(0.7))
                        Text("\(Money.plain(summary.spentMinor)) of \(Money.format(summary.receivedMinor, currency: summary.currency))")
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(.black)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                } else {
                    GlyphTile(symbol: "calendar", tint: .black, size: 58, filled: .black.opacity(0.1))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Average per day")
                            .font(.subheadline)
                            .foregroundStyle(.black.opacity(0.7))
                        Text(Money.format(dailyAverage, currency: summary.currency))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(.black)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.black)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.1), in: .circle)
            }
            .padding(18)
            .background(
                LinearGradient(colors: [Theme.accent, Color(rgb: 0xFFB300)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: 26, style: .continuous)
            )
            .softShadow()
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    private var dailyAverage: Int {
        let end = min(summary.interval.end, .now)
        let days = max(1, Int(ceil(end.timeIntervalSince(summary.interval.start) / 86_400)))
        return summary.spentMinor / days
    }
}

// MARK: - Cards

private struct CardsRow: View {
    let accounts: [BankAccount]
    let summary: PeriodSummary
    @State private var showInfo = false
    @State private var renaming: BankAccount?
    @State private var nickname = ""
    @State private var removing: BankAccount?
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text("My cards")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Button("About cards", systemImage: "info.circle") { showInfo = true }
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .popover(isPresented: $showInfo) {
                        Text("These cards were extracted from the bank messages you received. Touch and hold a card to rename or remove it.")
                            .font(.subheadline)
                            .padding()
                            .frame(width: 260)
                            .presentationCompactAdaptation(.popover)
                    }
            }
            .padding(.horizontal)

            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(Array(accounts.enumerated()), id: \.element.persistentModelID) { index, account in
                        NavigationLink {
                            EntriesListView(title: account.displayName, entries: account.entries + account.incoming)
                        } label: {
                            AccountCardView(account: account, spentMinor: spent(on: account), currency: summary.currency, style: index)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Nickname", systemImage: "pencil") {
                                nickname = account.nickname ?? ""
                                renaming = account
                            }
                            Button("Remove", systemImage: "trash", role: .destructive) { removing = account }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
        }
        .alert("Card nickname", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nickname", text: $nickname)
            Button("Save") { renaming?.nickname = nickname.isEmpty ? nil : nickname }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Remove this card?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove card and transactions", role: .destructive) {
                if let account = removing { remove(account) }
            }
        } message: {
            Text("Its transactions are deleted too.")
        }
    }

    private func remove(_ account: BankAccount) {
        for entry in account.entries + account.incoming { context.delete(entry) }
        for statement in account.statements { context.delete(statement) }
        context.delete(account)
        try? context.save()
        WidgetSync.refresh(context)
    }

    private func spent(on account: BankAccount) -> Int {
        summary.debits.filter { $0.account?.persistentModelID == account.persistentModelID }.reduce(0) { $0 + $1.homeMinor }
    }
}

private struct AccountCardView: View {
    let account: BankAccount
    let spentMinor: Int
    let currency: String
    let style: Int

    var body: some View {
        let latest = account.entries.filter { $0.balanceMinor != nil }.max { $0.date < $1.date }
        let balance = latest?.balanceMinor.map { Money.format($0, currency: latest?.balanceCurrency ?? latest?.currency ?? currency) } ?? "—"

        CardArt(seed: UInt64(style))
            .frame(height: 190)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.nickname ?? (account.kind == .card ? "Card" : "Account"))
                        .font(.headline.weight(.bold))
                        .lineLimit(1)
                    Text("•••• \(account.lastDigits)")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.65))
                }
                .padding([.top, .leading], 18)
                .padding(.trailing, 90)
            }
            .overlay(alignment: .topTrailing) {
                if let network = account.network {
                    NetworkMark(network: network).padding([.top, .trailing], 18)
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.kind == .card ? "Available limit" : "Balance")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.65))
                    Text(balance)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("Spent \(Money.plain(spentMinor))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.65))
                }
                .padding([.bottom, .leading], 18)
            }
            .foregroundStyle(.primary)
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in min(max(width * 0.82, 270), 340) }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5))
            .softShadow(radius: 14, y: 8)
            .accessibilityElement(children: .combine)
    }
}
