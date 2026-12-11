//  CategoryCharts.swift
//  expense

import Charts
import SwiftData
import SwiftUI

private func percentText(_ part: Int, of total: Int) -> String {
    (Double(part) / Double(max(total, 1))).formatted(.percent.precision(.fractionLength(0)))
}

// MARK: - Spending by category

struct CategoryShareCard: View {
    let summary: PeriodSummary

    @State private var selected: CategorySlice?
    @Namespace private var hero

    var body: some View {
        let slices = summary.categorySlices
        let periodLabel = summary.period.label(for: summary.interval)

        SummaryCard("Spending by category") {
            SegmentBar(slices: slices.enumerated().map { index, slice in
                BarSlice(id: "\(index)", valueMinor: slice.totalMinor, color: Theme.chart(index))
            })

            VStack(spacing: 0) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    Button { selected = slice } label: {
                        row(slice, index: index)
                            .contentShape(.rect)
                    }
                    .heroSource(id: slice.id, in: hero)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
        .appSheet(item: $selected) { slice in
            AppSheetScaffold {
                CategoryBreakdownView(
                    name: slice.category?.name ?? "Uncategorized",
                    color: slice.category?.color ?? Theme.muted,
                    entries: slice.entries,
                    currency: summary.currency,
                    periodLabel: periodLabel
                )
            }
        }
    }

    private func row(_ slice: CategorySlice, index: Int) -> some View {
        HStack(spacing: 12) {
            GlyphTile(symbol: slice.category?.symbol ?? "questionmark", tint: Theme.onChart(index), size: 34, shape: .rounded, filled: Theme.chart(index))
            Text(slice.category?.name ?? "Uncategorized")
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(percentText(slice.totalMinor, of: summary.spentMinor))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
            Text(Money.plain(slice.totalMinor))
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .frame(minWidth: 70, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { HairlineDivider() }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Stores within a category

private struct StoreShare: Identifiable {
    let id: String
    let merchant: Merchant?
    let name: String
    let totalMinor: Int
    let entries: [LedgerEntry]
}

struct CategoryBreakdownView: View {
    let name: String
    let color: Color
    let entries: [LedgerEntry]
    let currency: String
    let periodLabel: String

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var stores: [StoreShare] {
        Dictionary(grouping: entries) { $0.merchant?.key ?? "" }
            .map { key, group in
                StoreShare(
                    id: key,
                    merchant: group.first?.merchant,
                    name: group.first?.merchant?.displayName ?? "No place name",
                    totalMinor: group.reduce(0) { $0 + $1.spendMinor },
                    entries: group
                )
            }
            .sorted { $0.totalMinor > $1.totalMinor }
    }

    private func shade(_ index: Int) -> Color {
        Theme.chart(index)
    }

    var body: some View {
        let stores = self.stores
        let total = stores.reduce(0) { $0 + $1.totalMinor }
        let top = Array(stores.prefix(5))
        let restTotal = stores.dropFirst(5).reduce(0) { $0 + $1.totalMinor }

        let landscape = verticalSizeClass == .compact
        let layout = landscape
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 20))
            : AnyLayout(VStackLayout(spacing: 20))

        ScrollView {
            layout {
                SummaryCard("By store") {
                    Text(periodLabel)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                } content: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(name)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                        Text(Money.format(total, currency: currency))
                            .font(Theme.figure(.largeTitle))
                            .monospacedDigit()
                            .foregroundStyle(Theme.ink)
                    }
                    RingBreakdown(
                        slices: top.enumerated().map { index, store in
                            RingBreakdown<FloatingPointFormatStyle<Double>.Currency>.Slice(label: store.name, value: Money.double(store.totalMinor), color: shade(index))
                        } + (restTotal > 0 ? [.init(label: "Other", value: Money.double(restTotal), color: Theme.muted.opacity(0.4))] : []),
                        format: .currency(code: currency),
                        showsLegend: false
                    )
                    .frame(maxWidth: .infinity)
                }

                SummaryCard(stores.count == 1 ? "1 store" : "\(stores.count) stores") {
                    VStack(spacing: 18) {
                        ForEach(Array(stores.enumerated()), id: \.element.id) { index, store in
                            NavigationLink {
                                if let merchant = store.merchant {
                                    PlaceDetailView(merchant: merchant)
                                } else {
                                    EntriesListView(title: store.name, entries: store.entries)
                                }
                            } label: {
                                row(store, total: total, barColor: index < 5 ? shade(index) : Theme.muted.opacity(0.4))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: landscape ? .infinity : 600)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ store: StoreShare, total: Int, barColor: Color) -> some View {
        let fraction = Double(store.totalMinor) / Double(max(total, 1))
        let count = store.entries.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(Money.format(store.totalMinor, currency: currency))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.fill)
                    Capsule().fill(barColor)
                        .frame(width: max(proxy.size.width * fraction, 6))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
            Text("\(percentText(store.totalMinor, of: total)) of \(name) · \(count) \(count == 1 ? "purchase" : "purchases")")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
