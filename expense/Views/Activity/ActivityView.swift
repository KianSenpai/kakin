//  ActivityView.swift
//  expense

import SwiftData
import SwiftUI

enum KindFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case spent = "Spent"
    case received = "Received"
    case transfers = "Transfers"
    var id: Self { self }
}

struct ActivityView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @Query(sort: \SpendCategory.name) private var categories: [SpendCategory]

    @State private var search = ""
    @State private var kind: KindFilter = .all
    @State private var account: BankAccount?
    @State private var category: SpendCategory?
    @State private var showImport = false
    @State private var selected: LedgerEntry?
    @Namespace private var hero
    @Environment(\.motion) private var motion

    private var filtered: [LedgerEntry] {
        entries.filter { entry in
            switch kind {
            case .all: break
            case .spent: if entry.kind != .debit { return false }
            case .received: if entry.kind != .credit { return false }
            case .transfers: if entry.kind != .transfer { return false }
            }
            if let category, entry.category?.persistentModelID != category.persistentModelID { return false }
            if let account, entry.account?.persistentModelID != account.persistentModelID { return false }
            guard !search.isEmpty else { return true }
            return entry.title.localizedCaseInsensitiveContains(search)
                || (entry.category?.name.localizedCaseInsensitiveContains(search) ?? false)
                || (entry.account?.displayName.localizedCaseInsensitiveContains(search) ?? false)
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip("All", tint: Theme.brand, selected: category == nil) { category = nil }
                ForEach(categories) { item in
                    chip(item.name, tint: item.color, selected: category?.persistentModelID == item.persistentModelID) { category = item }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func chip(_ title: String, tint: Color, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            motion.perform(Motion.snappy) { action() }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(selected ? Color.white : tint).frame(width: 8, height: 8)
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(minHeight: TouchTarget.minimum)
            .background(selected ? tint : Theme.tile, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        NavigationStack {
            let sections = DaySection.group(filtered)
            List {
                if !categories.isEmpty {
                    categoryChips
                }
                ForEach(sections) { section in
                    Section {
                        ForEach(section.entries) { entry in
                            Button { selected = entry } label: {
                                EntryRow(entry: entry)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .heroSource(id: entry.persistentModelID, in: hero)
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(section.entries[index]) }
                        }
                    } header: {
                        HStack {
                            Text(section.title)
                            Spacer()
                            if section.spentMinor > 0 {
                                Text(Money.format(section.spentMinor, currency: ExchangeRates.home))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .overlay {
                if entries.isEmpty {
                    ContentUnavailableView {
                        Label("No transactions", systemImage: "list.bullet.rectangle")
                    } actions: {
                        Button("Paste messages") { showImport = true }
                    }
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .themedList()
            .navigationTitle("Activity")
            .searchable(text: $search, prompt: "Places, categories, accounts")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Filter", systemImage: kind == .all && account == nil && category == nil
                         ? "line.3.horizontal.decrease.circle"
                         : "line.3.horizontal.decrease.circle.fill") {
                        Picker("Type", selection: $kind) {
                            ForEach(KindFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Account", selection: $account) {
                            Text("All accounts").tag(BankAccount?.none)
                            ForEach(accounts) { Label($0.displayName, systemImage: $0.symbol).tag(Optional($0)) }
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Add messages", systemImage: "plus") { showImport = true }
                }
            }
            .appSheet(isPresented: $showImport) { ImportView() }
            .appSheet(item: $selected) { entry in
                AppSheetScaffold { EntryDetailView(entry: entry) }
                    .heroDestination(id: entry.persistentModelID, in: hero)
            }
        }
    }
}

struct DaySection: Identifiable {
    let day: Date
    let entries: [LedgerEntry]
    var id: Date { day }

    var spentMinor: Int { entries.reduce(0) { $0 + $1.spendMinor } }

    var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).year())
    }

    static func group(_ entries: [LedgerEntry]) -> [DaySection] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            DaySection(day: day, entries: grouped[day, default: []].sorted { $0.date > $1.date })
        }
    }
}

struct EntriesListView: View {
    let title: String
    let entries: [LedgerEntry]

    @State private var selected: LedgerEntry?
    @Namespace private var hero

    var body: some View {
        List {
            ForEach(entries.sorted { $0.date > $1.date }) { entry in
                Button { selected = entry } label: {
                    EntryRow(entry: entry, showsDate: true)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .heroSource(id: entry.persistentModelID, in: hero)
            }
        }
        .themedList()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .appSheet(item: $selected) { entry in
            AppSheetScaffold { EntryDetailView(entry: entry) }
                .heroDestination(id: entry.persistentModelID, in: hero)
        }
    }
}

#Preview {
    ActivityView()
        .modelContainer(LedgerStore.preview)
}
