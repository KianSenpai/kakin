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
                            TrendChart(summary: summary, previous: previous, entries: scoped, flow: flow)
                            BudgetVibeCard()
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
            .appSheet(isPresented: $showReport, detents: [.large]) { SpendingReportFlow() }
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
            ShrinkToFit {
                Odometer(
                    value: Money.double(now),
                    format: .currency(code: summary.currency),
                    showsDelta: false,
                    style: OdometerStyle(up: Theme.accent, down: Theme.accentText, ink: Theme.ink, muted: Theme.muted)
                )
                .font(.system(size: 52, design: .rounded))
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

private enum TrendCompare: String, CaseIterable, Identifiable {
    case previous = "Last"
    case average = "Average"
    var id: Self { self }
}

private struct TrendChart: View {
    let summary: PeriodSummary
    let previous: PeriodSummary
    let entries: [LedgerEntry]
    let flow: Flow

    @AppStorage("trendCompare") private var compareRaw = TrendCompare.previous.rawValue

    private var bucketName: String {
        summary.period.bucket == .hour ? "hour" : summary.period.bucket == .month ? "month" : "day"
    }

    var body: some View {
        let buckets = summary.buckets(for: flow)
        let current = buckets.filter { $0.start <= .now }.map { ChartPoint(date: $0.start, value: $0.totalMinor) }
        let prior = zip(buckets.map(\.start), previous.buckets(for: flow)).map { ChartPoint(date: $0, value: $1.totalMinor) }
        let stats = summary.averagePerBucket(in: entries, flow: flow)
        let canChoose = (stats?.periods ?? 0) > 2
        let mode: TrendCompare = canChoose ? (TrendCompare(rawValue: compareRaw) ?? .previous) : .previous
        let average = stats?.value ?? 0
        let maxValue = max(current.map(\.value).max() ?? 0, mode == .previous ? (prior.map(\.value).max() ?? 0) : average, 1)
        let calendar = Calendar.current
        let halfBucket = buckets.first.flatMap { first in
            calendar.date(byAdding: summary.period.bucket, value: 1, to: first.start).map { $0.timeIntervalSince(first.start) / 2 }
        } ?? 0

        VStack(spacing: 12) {
            TrendPlot(
                summary: summary,
                current: current,
                prior: prior,
                mode: mode,
                average: average,
                hasAverage: stats != nil,
                maxValue: maxValue,
                halfBucket: halfBucket,
                bucketName: bucketName
            )

            if canChoose {
                HStack(spacing: 8) {
                    ForEach(TrendCompare.allCases) { item in
                        let selected = mode == item
                        Button {
                            withAnimation(.snappy(duration: 0.25)) { compareRaw = item.rawValue }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Theme.accent)
                                    .frame(width: 8, height: 8)
                                    .opacity(selected ? 1 : 0.45)
                                Text(item == .previous ? "Last \(summary.period.unitName)" : "\(bucketName.capitalized) average")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(selected ? Color.black : Theme.muted)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(selected ? Theme.accent : Theme.tile, in: .capsule)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }

            HStack(spacing: 18) {
                legend(Theme.brand, summary.period.isCurrent(summary.interval) ? "This \(summary.period.unitName)" : summary.period.label(for: summary.interval))
                if mode == .average {
                    legend(Theme.accent, "Avg · \(Money.format(average, currency: summary.currency))")
                } else {
                    legend(Theme.accent, "Previous \(summary.period.unitName)")
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
        .padding(.horizontal)
        .padding(.top, -8)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
        }
    }
}

private struct TrendPlot: View {
    let summary: PeriodSummary
    let current: [ChartPoint]
    let prior: [ChartPoint]
    let mode: TrendCompare
    let average: Int
    let hasAverage: Bool
    let maxValue: Int
    let halfBucket: TimeInterval
    let bucketName: String

    @State private var rawSelection: Date?

    var body: some View {
        let shown = rawSelection.flatMap { date in current.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
            Chart {
                ForEach(current) { point in
                    BarMark(
                        x: .value("Date", point.date, unit: summary.period.bucket),
                        y: .value("Total", Money.double(point.value)),
                        width: .ratio(0.8)
                    )
                    .foregroundStyle(Theme.brand)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6))
                }

                switch mode {
                case .previous:
                    ForEach(prior) { point in
                        LineMark(
                            x: .value("Date", point.date.addingTimeInterval(halfBucket)),
                            y: .value("Previous", Money.double(point.value))
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                case .average:
                    RuleMark(y: .value("Average", Money.double(average)))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4]))
                }

                if let shown {
                    RuleMark(x: .value("Selected", shown.date, unit: summary.period.bucket))
                        .foregroundStyle(Theme.brand.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                        .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            Tooltip(
                                point: shown,
                                previous: prior.first { $0.date == shown.date }?.value,
                                average: hasAverage ? average : nil,
                                currency: summary.currency,
                                period: summary.period
                            )
                        }

                }
            }
            .chartYScale(domain: 0...(Money.double(maxValue) * 1.15))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(amount, format: .number.notation(.compactName).precision(.significantDigits(1...3)))
                        }
                    }
                    .foregroundStyle(Theme.muted)
                    .font(.caption2)
                }
            }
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
            .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.3, 190), 280) }
        .accessibilityChartDescriptor(TrendDescriptor(
            points: current,
            prior: mode == .previous ? prior : [],
            period: summary.period,
            currency: summary.currency,
            title: "Total per \(bucketName) for the \(summary.period.unitName)"
        ))
        .sensoryFeedback(.selection, trigger: shown?.date)
    }
}

private struct TrendDescriptor: AXChartDescriptorRepresentable {
    let points: [ChartPoint]
    let prior: [ChartPoint]
    let period: Period
    let currency: String
    let title: String

    private func label(_ date: Date) -> String {
        date.formatted(period == .day ? .dateTime.hour() : (period == .year ? .dateTime.month(.wide) : .dateTime.day().month(.abbreviated)))
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let peak = max(points.map(\.value).max() ?? 0, prior.map(\.value).max() ?? 0, 1)
        let x = AXCategoricalDataAxisDescriptor(title: "Date", categoryOrder: points.map { label($0.date) })
        let y = AXNumericDataAxisDescriptor(title: "Total", range: 0...Money.double(peak), gridlinePositions: []) {
            Money.format(Int(($0 * 1000).rounded()), currency: currency)
        }
        var series = [AXDataSeriesDescriptor(
            name: "This \(period.unitName)",
            isContinuous: false,
            dataPoints: points.map { AXDataPoint(x: label($0.date), y: Money.double($0.value)) }
        )]
        if !prior.isEmpty {
            series.append(AXDataSeriesDescriptor(
                name: "Previous \(period.unitName)",
                isContinuous: false,
                dataPoints: prior.map { AXDataPoint(x: label($0.date), y: Money.double($0.value)) }
            ))
        }
        return AXChartDescriptor(title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: series)
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}

private struct Tooltip: View {
    let point: ChartPoint
    let previous: Int?
    let average: Int?
    let currency: String
    let period: Period

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(point.date.formatted(period == .day ? .dateTime.hour() : (period == .year ? .dateTime.month(.abbreviated) : .dateTime.day().month(.abbreviated))))
                .font(.caption2)
                .opacity(0.75)
            Text(Money.format(point.value, currency: currency))
                .font(.caption.weight(.bold))
                .monospacedDigit()
            if let previous { row("Previous", previous) }
            if let average { row("Average", average) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Theme.brandDeep, in: .rect(cornerRadius: 10, style: .continuous))
        .softShadow(radius: 10, y: 4)
    }

    private func row(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 8) {
            Text(label).opacity(0.75)
            Spacer(minLength: 0)
            Text(Money.format(value, currency: currency)).monospacedDigit()
        }
        .font(.caption2)
    }
}

// MARK: - Cards

private struct CardsRow: View {
    let accounts: [BankAccount]
    let summary: PeriodSummary
    @State private var showInfo = false
    @AppStorage("maskBalances") private var masked = true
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
                Spacer()
                Button(masked ? "Show balances" : "Hide balances", systemImage: masked ? "eye.slash" : "eye") {
                    masked.toggle()
                }
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal)

            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(Array(accounts.enumerated()), id: \.element.persistentModelID) { index, account in
                        NavigationLink {
                            EntriesListView(title: account.displayName, entries: account.entries + account.incoming)
                        } label: {
                            AccountCardView(account: account, spentMinor: spent(on: account), paidMinor: paid(on: account), currency: summary.currency, style: index, masked: masked)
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
        PaymentNotifier.cancel(account.statements.map(\.reminderID))
        for entry in account.entries + account.incoming { context.delete(entry) }
        for statement in account.statements { context.delete(statement) }
        context.delete(account)
        try? context.save()
        WidgetSync.refresh(context)
    }

    private func spent(on account: BankAccount) -> Int {
        let purchases = summary.spending.filter { $0.account?.persistentModelID == account.persistentModelID }.reduce(0) { $0 + $1.spendMinor }
        // Card bill payments leave this account.
        let billPayments = summary.entries
            .filter { $0.kind == .transfer && $0.toAccount?.kind == .card && $0.account?.persistentModelID == account.persistentModelID }
            .reduce(0) { $0 + $1.homeMinor }
        return purchases + billPayments
    }

    private func paid(on card: BankAccount) -> Int {
        guard card.kind == .card else { return 0 }
        return summary.entries
            .filter { $0.kind == .transfer && $0.toAccount?.persistentModelID == card.persistentModelID }
            .reduce(0) { $0 + $1.homeMinor }
    }
}

private struct AccountCardView: View {
    let account: BankAccount
    let spentMinor: Int
    var paidMinor = 0
    let currency: String
    let style: Int
    let masked: Bool

    var body: some View {
        let latest = account.entries.filter { $0.balanceMinor != nil }.max { $0.date < $1.date }
        // Card-payment debits carry no balance; deduct those after the last known one.
        let deducted = latest.map { last in
            account.entries
                .filter { $0.kind == .transfer && $0.balanceMinor == nil && $0.date > last.date && $0.currency == (last.balanceCurrency ?? last.currency) }
                .reduce(0) { $0 + $1.amountMinor }
        } ?? 0
        // Bill payments restore the card's available limit.
        let restored = latest.map { last in
            account.incoming
                .filter { $0.kind == .transfer && $0.date > last.date && $0.currency == (last.balanceCurrency ?? last.currency) }
                .reduce(0) { $0 + $1.amountMinor }
        } ?? 0
        let balance = latest?.balanceMinor.map { Money.format($0 - deducted + restored, currency: latest?.balanceCurrency ?? latest?.currency ?? currency) } ?? "—"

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
                    Text(masked ? "••••••" : balance)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(paidMinor > 0 ? "Spent \(Money.plain(spentMinor)) · Paid \(Money.plain(paidMinor))" : "Spent \(Money.plain(spentMinor))")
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
