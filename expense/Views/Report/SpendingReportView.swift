//  SpendingReportView.swift
//  expense

import DistortionWavesKit
import SwiftData
import SwiftUI
import ThinkingOrbsKit

struct ReportAccountChoice: Hashable {
    let number: String?
    let name: String
    let isCard: Bool
}

struct SpendingReportFlow: View {
    static let drawerRadius: CGFloat = 40
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @Environment(\.drawerDismiss) private var dismiss
    @Environment(\.drawerFull) private var full
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink(value: ReportAccountChoice(number: nil, name: "All accounts", isCard: false)) {
                        Label("All accounts", systemImage: "square.stack.3d.up")
                    }
                    ForEach(accounts) { account in
                        NavigationLink(value: ReportAccountChoice(number: account.number, name: account.displayName, isCard: account.kind == .card)) {
                            Label(account.displayName, systemImage: account.symbol)
                        }
                    }
                } header: {
                    Text("Account")
                } footer: {
                    Text("Reports are built on this device. Nothing is sent anywhere.")
                }
            }
            .scrollContentBackground(.hidden)
            .drawerBackground()
            .navigationTitle("Spending Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if full {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                    }
                }
            }
            .navigationDestination(for: ReportAccountChoice.self) { ReportPeriodPicker(account: $0) }
        }
        .animation(Motion.fade, value: full)
        .tint(Theme.brand)
        .fontDesign(.rounded)
        .appSheetPresentation(detents: [.medium, .large])
    }
}

// MARK: - Step 2: period

private struct ReportPeriodPicker: View {
    let account: ReportAccountChoice

    @State private var kind: ReportPeriodKind = .month
    @State private var anchor: Date = .now
    @Environment(\.dismiss) private var dismiss
    @Environment(\.drawerForceFull) private var forceFull
    @State private var isRevealed = false
    @State private var showsReport = false
    @State private var reportReady = false
    @State private var button = CGRect.zero
    private static var waveStyle: DistortionWaveStyle {
        var style = DistortionWaveStyle(type: .vertical)
        style.cornerRadius = SpendingReportFlow.drawerRadius
        return style
    }
    private nonisolated static let waveSpace = "reportWave"
    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        let interval = kind.interval(containing: anchor, calendar: calendar)
        let request = ReportRequest(
            accountNumber: account.number,
            accountName: account.name,
            isCard: account.isCard,
            kind: kind,
            interval: interval,
            previous: kind.previous(interval, calendar: calendar)
        )

        let picker = VStack(spacing: 0) {
            VStack(spacing: 24) {
                VStack(spacing: Spacing.xs) {
                    Text("Choose a period")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.top, 12)

                PillPicker(options: ReportPeriodKind.allCases.map { ($0.title, $0) }, selection: $kind)

                navigator(interval)

                Button {
                    showsReport = true
                    isRevealed = true
                } label: {
                    Text("Generate report")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Theme.brand, in: .capsule)
                        .foregroundStyle(Theme.onBrand)
                }
                .buttonStyle(.pressable)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.waveSpace)) } action: { button = $0 }
            }
            .padding(.horizontal, 20)
            .padding(.top, DrawerChrome.headerHeight)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .drawerBackground()

        let wave = DistortionWave(isRevealed: isRevealed, source: button, style: Self.waveStyle, onFinish: {
            if !isRevealed { showsReport = false }
            if isRevealed { reportReady = true }
        }) {
            picker
        } revealed: {
            ReportWaitingView(phase: .aggregating)
                .padding(.top, DrawerChrome.headerHeight)
                .drawerBackground()
        }

        return ZStack(alignment: .top) {
            wave
            DrawerHeader(title: isRevealed ? "Report" : account.name, backLabel: isRevealed ? "Period" : "Accounts", transparent: isRevealed) {
                if isRevealed {
                    reportReady = false
                    isRevealed = false
                } else {
                    dismiss()
                }
            }
        }
        .overlay {
            if showsReport {
                SpendingReportScreen(request: request) {
                        reportReady = false
                        isRevealed = false
                    }
                    .opacity(reportReady ? 1 : 0)
                    .allowsHitTesting(reportReady)
                    .motion(Motion.fade, value: reportReady)
            }
        }
        .coordinateSpace(name: Self.waveSpace)
        .onChange(of: showsReport) { _, on in forceFull(on) }
        .ignoresSafeArea(edges: .bottom)
        .drawerBackground()
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: kind) { anchor = .now }
    }

    private func navigator(_ interval: DateInterval) -> some View {
        let isCurrent = interval.contains(.now)
        return HStack {
            Button("Previous \(kind.rawValue)", systemImage: "chevron.backward") {
                anchor = kind.shift(anchor, by: -1, calendar: calendar)
            }
            Spacer()
            Button {
                anchor = .now
            } label: {
                VStack(spacing: 2) {
                    Text(kind.label(for: interval, calendar: calendar))
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(ReportFormat.range(interval, calendar: calendar))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            .disabled(isCurrent)
            .accessibilityHint(isCurrent ? "" : "Jumps back to the current \(kind.rawValue)")
            Spacer()
            Button("Next \(kind.rawValue)", systemImage: "chevron.forward") {
                anchor = kind.shift(anchor, by: 1, calendar: calendar)
            }
            .disabled(interval.end > .now)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .font(.body.weight(.semibold))
        .padding(16)
        .tileBackground(in: .rect(cornerRadius: Theme.radius, style: .continuous))
    }
}

// MARK: - Step 3: report

struct SpendingReportScreen: View {
    let request: ReportRequest
    var onChangePeriod: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var builder = SpendingReportBuilder()

    var body: some View {
        VStack(spacing: 0) {
            DrawerHeader(title: "Report", backLabel: "Period") { onChangePeriod?() ?? dismiss() } trailing: {
                if let result = builder.result, !result.isEmpty {
                    ShareLink(
                        item: ReportDocument(result: result, layoutDirection: layoutDirection),
                        preview: SharePreview(ReportPDF.fileName(for: result))
                    ) {
                        Label("Export PDF", systemImage: "square.and.arrow.up").labelStyle(.iconOnly).drawerButton()
                    }
                    .buttonStyle(.plain)
                }
            }
            content
        }
        .drawerBackground()
        .task(id: request) { await builder.build(request, context: context) }
    }

    private var content: some View {
        Group {
            if let result = builder.result, builder.phase == .finished {
                if result.isEmpty {
                    ContentUnavailableView {
                        Label("No spending in this period", systemImage: "chart.bar.xaxis")
                    } description: {
                        Text("\(result.header.accountName) has no purchases between \(result.header.startDate) and \(result.header.endDate).")
                    } actions: {
                        Button("Change period") { onChangePeriod?() ?? dismiss() }
                    }
                } else {
                    report(result)
                }
            } else if builder.phase == .failed {
                ContentUnavailableView {
                    Label("Couldn't load transactions", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Something went wrong reading your data. Try again.")
                } actions: {
                    Button("Try again") { Task { await builder.build(request, context: context) } }
                }
            } else {
                progress
            }
        }
    }

    private var progress: some View {
        ReportWaitingView(phase: builder.phase)
    }

    private func report(_ result: SpendingReportResult) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(Array(ReportBlock.blocks(for: result).enumerated()), id: \.element.id) { index, block in
                    ReportBlockView(block: block, result: result)
                        .staggeredReveal(index)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
}

private struct DrawerHeader<Trailing: View>: View {
    let title: String
    let backLabel: String
    let back: () -> Void
    var transparent = false
    @ViewBuilder var trailing: Trailing

    init(title: String, backLabel: String, transparent: Bool = false, back: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.transparent = transparent
        self.title = title
        self.backLabel = backLabel
        self.back = back
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .padding(.horizontal, Spacing.jumbo)
            HStack {
                Button(backLabel, systemImage: "chevron.backward", action: back)
                    .labelStyle(.iconOnly)
                    .drawerButton()
                Spacer()
                trailing.labelStyle(.iconOnly)
            }
            .foregroundStyle(Theme.brand)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xs)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .modifier(HeaderBackground(transparent: transparent))
    }
}

private struct HeaderBackground: ViewModifier {
    let transparent: Bool

    func body(content: Content) -> some View {
        if transparent { content } else { content.drawerBackground() }
    }
}

extension DrawerHeader where Trailing == EmptyView {
    init(title: String, backLabel: String, transparent: Bool = false, back: @escaping () -> Void) {
        self.init(title: title, backLabel: backLabel, transparent: transparent, back: back) { EmptyView() }
    }
}

private struct ReportWaitingView: View {
    let phase: SpendingReportBuilder.Phase

    var body: some View {
        VStack(spacing: Spacing.lg) {
            ThinkingOrb(state: phase == .writing ? .composing : .working, size: .px64)
                .frame(width: 64, height: 64)
            Text(phase == .writing ? "Writing insights…" : "Adding up transactions…")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .contentTransition(.opacity)
                .motion(Motion.fade, value: phase)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Placeholder heading text")
                    .font(.headline)
                Text("Placeholder line of report body text that wraps")
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCard()
            .redacted(reason: .placeholder)
            .padding(.horizontal, Spacing.lg)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .drawerBackground()
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    SpendingReportFlow()
        .modelContainer(LedgerStore.preview)
}

#Preview("Waiting") {
    ReportWaitingView(phase: .writing)
}
