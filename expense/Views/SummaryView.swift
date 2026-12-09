//
//  SummaryView.swift
//  expense
//

import BorderBeamKit
import Charts
import FoundationModels
import SwiftData
import SwiftUI
import ThinkingOrbsKit

struct SummaryView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @Query private var budgets: [Budget]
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
                            TrendChart(summary: summary, previous: previous, flow: flow)
                            AIInsightCard(entries: entries)
                            if let budget = budgets.first(where: { $0.category == nil }), budget.limitMinor > 0 {
                                BudgetLeftCard(budget: budget, entries: entries)
                            }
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
            .toolbar {
                if !entries.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Spending report", systemImage: "doc.text.magnifyingglass") { showReport = true }
                    }
                }
            }
            .sheet(isPresented: $showImport) { ImportView() }
            .sheet(isPresented: $showReport) {
                SpendingReportFlow()
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(SpendingReportFlow.drawerRadius)
                    .presentationBackground(Theme.drawer)
            }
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
        let current = summary.buckets(for: flow).filter { $0.start <= .now }.map { ChartPoint(date: $0.start, value: $0.totalMinor) }
        let dates = summary.buckets(for: flow).map(\.start)
        let prior = zip(dates, previous.buckets(for: flow)).map { ChartPoint(date: $0, value: $1.totalMinor) }
        let maxValue = max(current.map(\.value).max() ?? 0, prior.map(\.value).max() ?? 0, 1)
        let shown = rawSelection.flatMap { date in current.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } }
            ?? current.last

        VStack(spacing: 12) {
            Chart {
                ForEach(prior) { point in
                    BarMark(
                        x: .value("Date", point.date, unit: summary.period.bucket),
                        y: .value("Total", Money.double(point.value))
                    )
                    .position(by: .value("Series", "Previous"))
                    .foregroundStyle(Theme.accent.opacity(0.55))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                }

                ForEach(current) { point in
                    BarMark(
                        x: .value("Date", point.date, unit: summary.period.bucket),
                        y: .value("Total", Money.double(point.value))
                    )
                    .position(by: .value("Series", "Current"))
                    .foregroundStyle(Theme.brand)
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
                }

                if let shown {
                    RuleMark(x: .value("Selected", shown.date))
                        .foregroundStyle(Theme.brand.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2))
                        .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            Tooltip(point: shown, currency: summary.currency, period: summary.period)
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
            .accessibilityLabel("Total per \(summary.period.bucket == .hour ? "hour" : summary.period.bucket == .month ? "month" : "day") for the \(summary.period.unitName), compared with the previous \(summary.period.unitName)")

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
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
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

// MARK: - AI insight

private struct AIInsightCard: View {
    let entries: [LedgerEntry]

    @AppStorage("aiInsightText") private var cached = ""
    @AppStorage("aiInsightStamp") private var cachedStamp = ""
    @State private var generating = false
    private let model = SystemLanguageModel.default

    private static let angles = [
        "the time of day they spend most",
        "their favourite day to spend",
        "the places they keep going back to",
        "what their top categories say about them",
        "how this month compares with last month",
        "their biggest single purchase",
    ]

    var body: some View {
        let profile = SpendingProfile(entries: entries)
        let stamp = "\(profile?.transactionCount ?? 0)-\(Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0)"

        Group {
            if case .available = model.availability, let profile {
                card(profile: profile, stamp: stamp)
            }
        }
    }

    private func card(profile: SpendingProfile, stamp: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Spending vibes", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                if generating {
                    ThinkingOrb(state: .breathing, size: .px20)
                        .frame(width: 20, height: 20)
                        .transition(.opacity)
                }
                Button {
                    Task { await generate(profile, stamp: stamp) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 32, height: 32)
                        .background(Theme.muted.opacity(0.15), in: .circle)
                }
                .disabled(generating)
                .accessibilityLabel("New insight")
            }
            Group {
                if cached.isEmpty {
                    Text("Reading your receipts…").redacted(reason: .placeholder)
                } else {
                    Text(cached).contentTransition(.opacity)
                }
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(Theme.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .borderBeam(.md, colorVariant: .colorful, theme: .auto, active: generating, borderRadius: 26)
        .softShadow()
        .padding(.horizontal)
        .animation(.snappy, value: cached)
        .task(id: stamp) {
            if cachedStamp != stamp || cached.isEmpty { await generate(profile, stamp: stamp) }
        }
    }

    private func generate(_ profile: SpendingProfile, stamp: String) async {
        guard !generating else { return }
        generating = true
        defer { generating = false }
        let session = LanguageModelSession(instructions: """
            You are the user's brutally honest best friend, roasting their spending. \
            Talk like a real person texting: casual, dry, a bit mean and sarcastic, never corporate or cutesy. \
            Write 2 short sentences, under 45 words. No emoji, no hashtags, no exclamation-mark cheerleading. \
            Use only facts from the data given and quote real numbers, days, places or categories. \
            Roast the habits, not the person, and never give advice or lectures. Do not invent data.
            """)
        let angle = Self.angles.randomElement() ?? ""
        let prompt = "Spending data:\n\(profile.text)\n\nFocus on: \(angle). Roast them now."
        do {
            let reply = try await session.respond(to: prompt, options: GenerationOptions(temperature: 0.9))
            cached = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
            cachedStamp = stamp
        } catch {
            if cached.isEmpty { cachedStamp = "" }
        }
    }
}

// MARK: - Budget

private struct BudgetLeftCard: View {
    let budget: Budget
    let entries: [LedgerEntry]

    var body: some View {
        let cycle = PeriodSummary(entries: entries, period: .month, interval: Period.month.interval(containing: .now))
        let left = budget.limitMinor - cycle.spentMinor
        let today = Calendar.current.startOfDay(for: .now)
        let days = max(1, Calendar.current.dateComponents([.day], from: today, to: cycle.interval.end).day ?? 1)
        let perDay = max(left, 0) / days
        let ratio = min(Double(cycle.spentMinor) / Double(budget.limitMinor), 1)

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(left < 0 ? "Over budget" : "Left in budget")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("\(days) \(days == 1 ? "day" : "days") left")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Text(Money.format(abs(left), currency: cycle.currency))
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(left < 0 ? Theme.pink : Theme.ink)
                .contentTransition(.numericText())
            ProgressView(value: ratio)
                .tint(left < 0 ? Theme.pink : Theme.brand)
            HStack {
                Text(left < 0 ? "Nothing left to spend per day" : "Safe to spend per day")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Spacer()
                if left >= 0 {
                    Text(Money.format(perDay, currency: cycle.currency))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                }
            }
        }
        .padding(18)
        .background(Theme.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.tile, lineWidth: 1))
        .padding(.horizontal)
        .accessibilityElement(children: .combine)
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
                            AccountCardView(account: account, spentMinor: spent(on: account), currency: summary.currency, style: index, masked: masked)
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
    let masked: Bool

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
                    Text(masked ? "••••••" : balance)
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
