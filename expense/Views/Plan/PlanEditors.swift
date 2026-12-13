//  PlanEditors.swift
//  expense

import SwiftData
import SwiftUI

private func amountText(_ minor: Int) -> String {
    minor == 0 ? "" : Money.decimal(minor).formatted(.number.precision(.fractionLength(0...3)).grouping(.never))
}

private struct AmountField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        LabeledContent(title) {
            TextField("0.000", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
        }
    }
}

struct GoalEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.drawerDismiss) private var dismiss

    let goal: SavingsGoal?

    @State private var name = ""
    @State private var symbol = "target"
    @State private var colorHex = "2F7BFF"
    @State private var target = ""
    @State private var saved = ""
    @State private var addition = ""
    @State private var hasDeadline = true
    @State private var deadline = Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now

    private static let symbols = [
        "target", "house", "airplane", "graduationcap", "car", "gift", "laptopcomputer", "cross.case",
        "bag", "banknote", "figure.2.and.child.holdinghands", "heart",
    ]
    private static let colors = ["2F7BFF", "FFC400", "FF3D8B", "22C55E", "00C2E0", "FF6B2C", "8B2CF5", "A3E635", "FF3B4E", "00BFA6", "D946EF", "8E8E93"]

    var body: some View {
        AppSheetScaffold(dirty: isDirty, action: SheetAction(title: "Save", isDisabled: !isValid, perform: save)) {
            Form {
                Section {
                    HStack(spacing: Spacing.md) {
                        GlyphTile(symbol: symbol, tint: Color(hex: colorHex), size: 44, shape: .rounded)
                        TextField("Goal name", text: $name)
                            .font(.title3.weight(.medium))
                    }
                }

                Section("Amounts") {
                    AmountField(title: "Target", text: $target)
                    AmountField(title: "Saved so far", text: $saved)
                }

                if goal != nil {
                    Section("Add savings") {
                        HStack {
                            TextField("Amount", text: $addition)
                                .keyboardType(.decimalPad)
                                .monospacedDigit()
                            Button("Add") { addFunds() }
                                .disabled(Money.minor(from: addition).map { $0 <= 0 } ?? true)
                        }
                    }
                }

                Section {
                    Toggle("Deadline", isOn: $hasDeadline)
                    if hasDeadline {
                        DatePicker("Finish by", selection: $deadline, in: Date.now..., displayedComponents: .date)
                    }
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(Self.colors, id: \.self) { hex in
                            Button { colorHex = hex } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if hex == colorHex { Circle().strokeBorder(.background, lineWidth: 3).padding(Spacing.xxs) }
                                    }
                                .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(hex)")
                            .accessibilityAddTraits(hex == colorHex ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { item in
                            Button { symbol = item } label: {
                                GlyphTile(symbol: item, tint: item == symbol ? Color(hex: colorHex) : .secondary, size: 40, shape: .rounded)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item)
                            .accessibilityAddTraits(item == symbol ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let goal {
                    Section {
                        Button("Delete goal", role: .destructive) {
                            context.delete(goal)
                            dismiss()
                        }
                    }
                }
            }
            .themedList()
            .navigationTitle(goal == nil ? "New Goal" : "Edit Goal")
            .onAppear(perform: load)
        }
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (Money.minor(from: target) ?? 0) > 0
    }

    private var isDirty: Bool {
        guard let goal else { return !name.isEmpty || !target.isEmpty || !saved.isEmpty }
        let sameDeadline = hasDeadline == (goal.deadline != nil)
            && (goal.deadline.map { Calendar.current.isDate($0, inSameDayAs: deadline) } ?? true)
        return name != goal.name || symbol != goal.symbol || colorHex != goal.colorHex
            || target != amountText(goal.targetMinor) || saved != amountText(goal.savedMinor) || !sameDeadline
    }

    private func load() {
        guard let goal else { return }
        name = goal.name
        symbol = goal.symbol
        colorHex = goal.colorHex
        target = amountText(goal.targetMinor)
        saved = amountText(goal.savedMinor)
        hasDeadline = goal.deadline != nil
        if let date = goal.deadline { deadline = date }
    }

    private func addFunds() {
        guard let extra = Money.minor(from: addition), extra > 0 else { return }
        saved = amountText((Money.minor(from: saved) ?? 0) + extra)
        addition = ""
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let targetMinor = Money.minor(from: target) ?? 0
        let savedMinor = max(Money.minor(from: saved) ?? 0, 0)
        let date = hasDeadline ? deadline : nil
        if let goal {
            goal.name = trimmed
            goal.symbol = symbol
            goal.colorHex = colorHex
            goal.targetMinor = targetMinor
            goal.savedMinor = savedMinor
            goal.deadline = date
        } else {
            context.insert(SavingsGoal(name: trimmed, symbol: symbol, colorHex: colorHex, targetMinor: targetMinor, savedMinor: savedMinor, deadline: date))
        }
        dismiss()
    }
}

struct BudgetEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.drawerDismiss) private var dismiss
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    @Query private var budgets: [Budget]

    let budget: Budget?

    @State private var categoryID: PersistentIdentifier?
    @State private var limit = ""

    var body: some View {
        AppSheetScaffold(dirty: isDirty, action: SheetAction(title: "Save", isDisabled: (Money.minor(from: limit) ?? 0) <= 0, perform: save)) {
            Form {
                Section {
                    Picker("Applies to", selection: $categoryID) {
                        if overallAvailable {
                            Text("All spending").tag(PersistentIdentifier?.none)
                        }
                        ForEach(availableCategories) { category in
                            Label(category.name, systemImage: category.symbol).tag(Optional(category.persistentModelID))
                        }
                    }
                    AmountField(title: "Monthly limit", text: $limit)
                }

                if let budget {
                    Section {
                        Button("Delete budget", role: .destructive) {
                            context.delete(budget)
                            dismiss()
                        }
                    }
                }
            }
            .themedList()
            .navigationTitle(budget == nil ? "New Budget" : "Edit Budget")
            .onAppear {
                if let budget {
                    categoryID = budget.category?.persistentModelID
                    limit = amountText(budget.limitMinor)
                } else if !overallAvailable {
                    categoryID = availableCategories.first?.persistentModelID
                }
            }
        }
    }

    private var isDirty: Bool {
        guard let budget else { return !limit.isEmpty }
        return categoryID != budget.category?.persistentModelID || limit != amountText(budget.limitMinor)
    }

    private var others: [Budget] { budgets.filter { $0.persistentModelID != budget?.persistentModelID } }
    private var overallAvailable: Bool { !others.contains { $0.category == nil } }
    private var availableCategories: [SpendCategory] {
        let used = Set(others.compactMap { $0.category?.persistentModelID })
        return categories.filter { !used.contains($0.persistentModelID) }
    }

    private func save() {
        let category = categories.first { $0.persistentModelID == categoryID }
        let minor = Money.minor(from: limit) ?? 0
        if let budget {
            budget.category = category
            budget.limitMinor = minor
        } else {
            context.insert(Budget(limitMinor: minor, category: category))
        }
        dismiss()
    }
}

struct RecurringEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.drawerDismiss) private var dismiss
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]

    let payment: RecurringPayment?

    @State private var name = ""
    @State private var amount = ""
    @State private var currency = ExchangeRates.home
    @State private var frequency = RecurrenceFrequency.monthly
    @State private var startDate = Date.now
    @State private var symbol = "arrow.triangle.2.circlepath"
    @State private var categoryID: PersistentIdentifier?
    @State private var isActive = true

    private static let symbols = [
        "arrow.triangle.2.circlepath", "house", "bolt", "wifi", "tv", "music.note", "iphone", "car",
        "creditcard", "cross.case", "graduationcap", "shield",
    ]

    private var currencies: [String] {
        ([ExchangeRates.home] + ExchangeRates.defaults.keys.sorted()).filter { $0 != "" }
    }

    var body: some View {
        AppSheetScaffold(dirty: isDirty, action: SheetAction(title: "Save", isDisabled: !isValid, perform: save)) {
            Form {
                Section {
                    HStack(spacing: Spacing.md) {
                        GlyphTile(symbol: symbol, tint: categories.first { $0.persistentModelID == categoryID }?.color ?? Theme.pale, size: 44, shape: .rounded)
                        TextField("Name, like Rent", text: $name)
                            .font(.title3.weight(.medium))
                    }
                }

                Section {
                    AmountField(title: "Amount", text: $amount)
                    Picker("Currency", selection: $currency) {
                        ForEach(currencies, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Repeats", selection: $frequency) {
                        ForEach(RecurrenceFrequency.allCases) { Text($0.title).tag($0) }
                    }
                    DatePicker("First due", selection: $startDate, displayedComponents: .date)
                    Picker("Category", selection: $categoryID) {
                        Text("None").tag(PersistentIdentifier?.none)
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.symbol).tag(Optional(category.persistentModelID))
                        }
                    }
                } footer: {
                    Text("Until a matching bank message arrives, each due payment counts toward your monthly budget.")
                }

                Section {
                    Toggle("Active", isOn: $isActive)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { item in
                            Button { symbol = item } label: {
                                GlyphTile(symbol: item, tint: item == symbol ? .white : .secondary, size: 40, shape: .rounded, brandFill: item == symbol)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item)
                            .accessibilityAddTraits(item == symbol ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let payment {
                    Section {
                        Button("Delete payment", role: .destructive) {
                            context.delete(payment)
                            finish()
                        }
                    }
                }
            }
            .themedList()
            .navigationTitle(payment == nil ? "New Payment" : "Edit Payment")
            .onAppear(perform: load)
        }
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (Money.minor(from: amount) ?? 0) > 0
    }

    private var isDirty: Bool {
        guard let payment else { return !name.isEmpty || !amount.isEmpty }
        return name != payment.name || amount != amountText(payment.amountMinor) || currency != payment.currency
            || frequency != payment.frequency || !Calendar.current.isDate(startDate, inSameDayAs: payment.startDate)
            || symbol != payment.symbol || categoryID != payment.category?.persistentModelID || isActive != payment.isActive
    }

    private func load() {
        guard let payment else { return }
        name = payment.name
        amount = amountText(payment.amountMinor)
        currency = payment.currency
        frequency = payment.frequency
        startDate = payment.startDate
        symbol = payment.symbol
        categoryID = payment.category?.persistentModelID
        isActive = payment.isActive
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let minor = Money.minor(from: amount) ?? 0
        let category = categories.first { $0.persistentModelID == categoryID }
        let day = Calendar.current.startOfDay(for: startDate)
        if let payment {
            payment.name = trimmed
            payment.amountMinor = minor
            payment.currency = currency
            payment.frequencyRaw = frequency.rawValue
            payment.startDate = day
            payment.symbol = symbol
            payment.category = category
            payment.isActive = isActive
        } else {
            let created = RecurringPayment(name: trimmed, amountMinor: minor, currency: currency, frequency: frequency, startDate: day, symbol: symbol, category: category)
            created.isActive = isActive
            context.insert(created)
        }
        finish()
    }

    private func finish() {
        try? context.save()
        WidgetSync.refresh(context)
        dismiss()
    }
}
