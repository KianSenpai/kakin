//  ActivityView.swift
//  expense

import SwiftData
import SwiftUI

enum ActivityMode: String, CaseIterable, Identifiable {
    case transactions = "Transactions"
    case places = "Places"
    var id: Self { self }
}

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

    @State private var mode: ActivityMode = .transactions
    @State private var transactionSearch = ""
    @State private var placeSearch = ""
    @State private var pendingDelete: LedgerEntry?
    @State private var kind: KindFilter = .all
    @State private var account: BankAccount?
    @State private var category: SpendCategory?
    @State private var showImport = false
    @State private var searchVisible = false
    @FocusState private var searchFocused: Bool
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
            guard !transactionSearch.isEmpty else { return true }
            return entry.title.localizedCaseInsensitiveContains(transactionSearch)
                || (entry.category?.name.localizedCaseInsensitiveContains(transactionSearch) ?? false)
                || (entry.account?.displayName.localizedCaseInsensitiveContains(transactionSearch) ?? false)
        }
    }

    private var hasActiveFilters: Bool { kind != .all || account != nil || category != nil }

    private func clearFilters() {
        motion.perform(Motion.snappy) { kind = .all; account = nil; category = nil }
    }

    private var filterPills: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if kind != .all {
                    pill(kind.rawValue, tint: AnyShapeStyle(Theme.brand)) { kind = .all }
                }
                if let category {
                    pill(category.name, tint: AnyShapeStyle(category.color)) { self.category = nil }
                }
                if let account {
                    pill(account.displayName, tint: AnyShapeStyle(Theme.brand)) { self.account = nil }
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func pill(_ title: String, tint: AnyShapeStyle, remove: @escaping () -> Void) -> some View {
        Button {
            motion.perform(Motion.snappy) { remove() }
        } label: {
            HStack(spacing: Spacing.xs) {
                Text(title)
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: TouchTarget.minimum)
            .background(tint, in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Remove filter \(title)")
    }

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case .transactions: transactionList
                case .places: PlacesView(search: placeSearch)
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentOffset.y + geo.contentInsets.top < -50
            } action: { _, pulled in
                if pulled { motion.perform { searchVisible = true }; searchFocused = true }
            }
            .onChange(of: searchFocused) { _, focused in
                if !focused && searchBinding.wrappedValue.isEmpty { motion.perform { searchVisible = false } }
            }
            .navigationTitle("Activity")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaBar(edge: .top) {
                VStack(spacing: 0) {
                    modePicker
                    if searchVisible || !searchBinding.wrappedValue.isEmpty { searchField }
                }
            }
            .toolbar {
                switch mode {
                case .transactions:
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Filter", systemImage: hasActiveFilters
                             ? "line.3.horizontal.decrease.circle.fill"
                             : "line.3.horizontal.decrease.circle") {
                            Picker("Type", selection: $kind) {
                                ForEach(KindFilter.allCases) { Text($0.rawValue).tag($0) }
                            }
                            Picker("Category", selection: $category) {
                                Text("All categories").tag(SpendCategory?.none)
                                ForEach(categories) { Label($0.name, systemImage: $0.symbol).tag(Optional($0)) }
                            }
                            Picker("Account", selection: $account) {
                                Text("All accounts").tag(BankAccount?.none)
                                ForEach(accounts) { Label($0.displayName, systemImage: $0.symbol).tag(Optional($0)) }
                            }
                            if hasActiveFilters {
                                Button("Clear filters", role: .destructive, action: clearFilters)
                            }
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add messages", systemImage: "plus") { showImport = true }
                    }
                case .places:
                    ToolbarItem(placement: .primaryAction) {
                        NavigationLink {
                            CategoriesView()
                        } label: {
                            Label("Categories", systemImage: "square.grid.2x2")
                        }
                    }
                }
            }
            .appSheet(isPresented: $showImport) { ImportView() }
            .appSheet(item: $selected) { entry in
                AppSheetScaffold { EntryDetailView(entry: entry) }
            }
        }
    }

    private var searchBinding: Binding<String> {
        mode == .transactions ? $transactionSearch : $placeSearch
    }

    private var searchField: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField(mode == .transactions ? "Places, categories, accounts" : "Search places", text: searchBinding)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !searchBinding.wrappedValue.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { searchBinding.wrappedValue = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Theme.muted)
                    .frame(width: TouchTarget.minimum, height: TouchTarget.minimum)
                    .contentShape(.rect)
            }
        }
        .padding(.leading, Spacing.md)
        .padding(.trailing, searchBinding.wrappedValue.isEmpty ? Spacing.md : 0)
        .frame(minHeight: TouchTarget.minimum)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal)
        .padding(.bottom, Spacing.xs)
        .transition(motion.slide(.top))
    }

    private var modePicker: some View {
        GlassSegmentedControl(
            options: ActivityMode.allCases.map { (LocalizedStringKey($0.rawValue), $0) },
            selection: $mode
        )
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var transactionList: some View {
        let sections = DaySection.group(filtered)
        return List {
            if hasActiveFilters {
                filterPills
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
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = entry }
                        }
                        .contextMenu { categoryMenu(for: entry) }
                        .accessibilityAction(named: "Delete") { pendingDelete = entry }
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
            Group {
            if entries.isEmpty {
                ContentUnavailableView {
                    Label("No transactions", systemImage: "list.bullet.rectangle")
                } actions: {
                    Button("Paste messages") { showImport = true }
                }
            } else if sections.isEmpty {
                if transactionSearch.isEmpty {
                    ContentUnavailableView {
                        Label("No matching transactions", systemImage: "line.3.horizontal.decrease.circle")
                    } description: {
                        Text("Nothing fits the current filters.")
                    } actions: {
                        Button("Clear filters", action: clearFilters)
                    }
                } else {
                    ContentUnavailableView.search(text: transactionSearch)
                }
            }
            }
            .transition(.opacity)
        }
        .motion(Motion.fade, value: sections.isEmpty)
        .themedList()
        .confirmationDialog(
            "Delete this transaction?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { entry in
            Button("Delete", role: .destructive) { context.delete(entry) }
        } message: { _ in
            Text("This can't be undone.")
        }
    }

    @ViewBuilder
    private func categoryMenu(for entry: LedgerEntry) -> some View {
        Menu("Category", systemImage: "tag") {
            ForEach(categories) { item in
                Button(item.name, systemImage: item.symbol) {
                    if let merchant = entry.merchant {
                        merchant.category = item
                    } else {
                        entry.categoryOverride = item
                    }
                }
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
        }
    }
}

#Preview {
    ActivityView()
        .modelContainer(LedgerStore.preview)
}
