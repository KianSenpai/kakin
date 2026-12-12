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
        List {
            if !uncategorized.isEmpty {
                Section {
                    ForEach(uncategorized) { row($0) }
                } header: {
                    Text("Needs a category")
                } footer: {
                    Text("Choose a category once. All past and future purchases at that place use it.")
                }
            }
            ForEach(categories) { category in
                let members = byCategory[category.persistentModelID] ?? []
                if !members.isEmpty {
                    Section {
                        ForEach(members) { row($0) }
                    } header: {
                        Label(category.name, systemImage: category.symbol)
                            .foregroundStyle(category.color)
                    }
                }
            }
        }
        .overlay {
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
        .themedList()
        .appSheet(item: $selected) { merchant in
            AppSheetScaffold { PlaceDetailView(merchant: merchant) }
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
            .buttonStyle(.plain)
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
