//
//  SpendingReportView.swift
//  expense
//

import DistortionWavesKit
import SwiftData
import SwiftUI
import ThinkingOrbsKit

/// The account picked in step 1. A nil number means all accounts.
struct ReportAccountChoice: Hashable {
    let number: String?
    let name: String
    let isCard: Bool
}

/// Entry point: pick an account, pick a period, then view and export the report.
struct SpendingReportFlow: View {
    static let drawerRadius: CGFloat = 40
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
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
            .background(Theme.drawer)
            .navigationTitle("Spending Report")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ReportAccountChoice.self) { ReportPeriodPicker(account: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .tint(Theme.brand)
        .fontDesign(.rounded)
    }
}

// MARK: - Step 2: period

private struct ReportPeriodPicker: View {
    let account: ReportAccountChoice

    @State private var kind: ReportPeriodKind = .month
    @State private var anchor: Date = .now
    @Environment(\.dismiss) private var dismiss
    @State private var isRevealed = false
    @State private var showsReport = false
    @State private var reportReady = false
    @State private var button = CGRect.zero
    /// Matches the drawer's corners so the wave's rim follows its border.
    private static var waveStyle: DistortionWaveStyle {
        var style = DistortionWaveStyle(type: .vertical)
        style.cornerRadius = SpendingReportFlow.drawerRadius
        return style
    }
    private static let waveSpace = "reportWave"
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

        // No ScrollView: the wave's shader can't render UIKit-backed views.
        let picker = VStack(spacing: 0) {
            DrawerHeader(title: account.name, backLabel: "Accounts") { dismiss() }
            VStack(spacing: 24) {
                VStack(spacing: 6) {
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
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.waveSpace)) } action: { button = $0 }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.drawer)

        return DistortionWave(isRevealed: isRevealed, source: button, style: Self.waveStyle, onFinish: {
            if !isRevealed { showsReport = false }
            if isRevealed { reportReady = true }
        }) {
            picker
        } revealed: {
            VStack(spacing: 0) {
                DrawerHeader(title: "Report", backLabel: "Period") {
                    reportReady = false
                    isRevealed = false
                }
                ReportWaitingView(phase: .aggregating)
            }
            .background(Theme.drawer)
        }
        .overlay {
            // The report scrolls, so it sits above the wave once the wave has passed.
            if showsReport {
                SpendingReportScreen(request: request) {
                        reportReady = false
                        isRevealed = false
                    }
                    .opacity(reportReady ? 1 : 0)
                    .allowsHitTesting(reportReady)
                    .animation(.easeOut(duration: 0.25), value: reportReady)
            }
        }
        .coordinateSpace(name: Self.waveSpace)
        // The wave fills the whole drawer, header included.
        .ignoresSafeArea()
        .background(Theme.drawer)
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
        .background(Theme.tile, in: .rect(cornerRadius: Theme.radius, style: .continuous))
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
    @State private var exportFile: ExportFile?
    @State private var exportFailed = false

    private struct ExportFile: Identifiable {
        let url: URL
        var id: URL { url }
    }

    var body: some View {
        VStack(spacing: 0) {
            DrawerHeader(title: "Report", backLabel: "Period") { onChangePeriod?() ?? dismiss() } trailing: {
                if let result = builder.result, !result.isEmpty {
                    Button("Export PDF", systemImage: "square.and.arrow.up") { export(result) }
                }
            }
            content
        }
        .background(Theme.drawer)
        .task(id: request) { await builder.build(request, context: context) }
        .sheet(item: $exportFile, onDismiss: removeExport) { file in
            ShareFileSheet(url: file.url) { exportFile = nil }
                .presentationDetents([.medium, .large])
        }
        .alert("Couldn't create the PDF", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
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
                ForEach(ReportBlock.blocks(for: result)) { block in
                    ReportBlockView(block: block, result: result)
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

    private func export(_ result: SpendingReportResult) {
        do {
            exportFile = ExportFile(url: try ReportPDF.render(result, layoutDirection: layoutDirection))
        } catch {
            exportFailed = true
        }
    }

    /// The PDF only lives for the share sheet.
    private func removeExport() {
        let directory = FileManager.default.temporaryDirectory.appending(path: "Reports", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Title row inside the drawer, drawn by hand so the wave can cover it.
private struct DrawerHeader<Trailing: View>: View {
    let title: String
    let backLabel: String
    let back: () -> Void
    @ViewBuilder var trailing: Trailing

    init(title: String, backLabel: String, back: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.backLabel = backLabel
        self.back = back
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .padding(.horizontal, 56)
            HStack {
                Button(backLabel, systemImage: "chevron.backward", action: back)
                    .labelStyle(.iconOnly)
                Spacer()
                trailing.labelStyle(.iconOnly)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.brand)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(Theme.drawer)
    }
}

extension DrawerHeader where Trailing == EmptyView {
    init(title: String, backLabel: String, back: @escaping () -> Void) {
        self.init(title: title, backLabel: backLabel, back: back) { EmptyView() }
    }
}

/// Shown while the report builds, and behind the wave.
private struct ReportWaitingView: View {
    let phase: SpendingReportBuilder.Phase

    var body: some View {
        VStack(spacing: 14) {
            ThinkingOrb(state: phase == .writing ? .composing : .working, size: .px64)
                .frame(width: 64, height: 64)
            Text(phase == .writing ? "Writing insights…" : "Adding up transactions…")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.drawer)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    SpendingReportFlow()
        .modelContainer(LedgerStore.preview)
}
