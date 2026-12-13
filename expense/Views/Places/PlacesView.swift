//  PlacesView.swift
//  expense

import SwiftData
import SwiftUI

struct PlacesView: View {
    @Query(sort: \Merchant.displayName) private var merchants: [Merchant]
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    let search: String
    @State private var selected: Merchant?
    @Namespace private var hero

    private var filtered: [Merchant] {
        guard !search.isEmpty else { return merchants }
        return merchants.filter { $0.displayName.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        let places = filtered
        let uncategorized = places.filter { $0.category == nil }
        let byCategory = Dictionary(grouping: places.filter { $0.category != nil }) { $0.category?.persistentModelID }
        ScrollView {
            VStack(spacing: Spacing.xl) {
                if !uncategorized.isEmpty {
                    SummaryCard("Needs a category") {
                        group(uncategorized)
                        Text("Choose a category once. All past and future purchases at that place use it.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                }
                ForEach(categories) { category in
                    let members = byCategory[category.persistentModelID] ?? []
                    if !members.isEmpty {
                        SummaryCard(category.name) {
                            CategoryGlyph(category: category, size: 28)
                        } content: {
                            group(members)
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .overlay {
            Group {
            if merchants.isEmpty {
                ContentUnavailableView(
                    "No places yet",
                    systemImage: "mappin.and.ellipse",
                    description: Text("Places appear here after you import card purchases.")
                )
            } else if places.isEmpty {
                ContentUnavailableView.search(text: search)
            }
            }
            .transition(.opacity)
        }
        .motion(Motion.fade, value: places.isEmpty)
        .appSheet(item: $selected) { merchant in
            AppSheetScaffold { PlaceDetailView(merchant: merchant) }
        }
    }

    private func group(_ members: [Merchant]) -> some View {
        VStack(spacing: 0) {
            ForEach(members) { merchant in
                row(merchant)
                    .padding(.vertical, Spacing.sm)
                if merchant.persistentModelID != members.last?.persistentModelID { HairlineDivider() }
            }
        }
    }

    private func row(_ merchant: Merchant) -> some View {
        let debits = merchant.entries.filter { $0.kind == .debit }
        let total = merchant.entries.reduce(0) { $0 + $1.spendMinor }
        let currency = ExchangeRates.home
        return HStack(spacing: 12) {
            Button { selected = merchant } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(merchant.displayName)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    Text("\(Money.format(total, currency: currency)) · \(debits.count)×")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.pressable)
            .accessibilityHint("Opens place details")
            .heroSource(id: merchant.persistentModelID, in: hero)
            CategoryMenu(merchant: merchant, categories: categories)
        }
    }
}

struct PlaceDetailView: View {
    @Bindable var merchant: Merchant
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]

    var body: some View {
        let entries = merchant.entries.sorted { $0.date > $1.date }
        let total = entries.reduce(0) { $0 + $1.spendMinor }
        List {
            Section {
                TextField("Name", text: $merchant.displayName)
                Picker("Category", selection: $merchant.category) {
                    Text("None").tag(SpendCategory?.none)
                    ForEach(categories) { category in
                        Label(category.name, systemImage: category.symbol).tag(Optional(category))
                    }
                }
                LabeledContent("Total spent", value: Money.format(total, currency: ExchangeRates.home))
                    .monospacedDigit()
            } footer: {
                Text("Bank name: \(merchant.key)")
            }

            Section("Transactions") {
                ForEach(entries) { entry in
                    NavigationLink {
                        EntryDetailView(entry: entry)
                    } label: {
                        EntryRow(entry: entry, showsDate: true)
                    }
                }
            }
        }
        .themedList()
        .navigationTitle(merchant.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { PlacesView(search: "") }
        .modelContainer(LedgerStore.preview)
}
