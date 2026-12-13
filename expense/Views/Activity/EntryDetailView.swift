//  EntryDetailView.swift
//  expense

import SwiftData
import SwiftUI

struct EntryDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.drawerDismiss) private var dismiss
    @Bindable var entry: LedgerEntry
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]

    @State private var newPlaceName = ""
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    EntryGlyph(entry: entry, size: 56)
                    Text(entry.signedAmountText)
                        .font(Theme.figure(.largeTitle))
                        .monospacedDigit()
                        .foregroundStyle(entry.kind == .credit ? Theme.positive : Color.primary)
                    Text(entry.title)
                        .font(.headline)
                    Text(entry.date.formatted(date: .complete, time: .shortened))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, Spacing.xs)
            }
            .listRowBackground(Color.clear)

            if entry.isForeign {
                ConverterSection(entry: entry)
            }

            if let merchant = entry.merchant {
                PlaceSection(merchant: merchant, categories: categories)
            } else if entry.kind != .transfer {
                Section {
                    TextField("e.g. Landlord, Salary, Savings", text: $newPlaceName)
                        .submitLabel(.done)
                        .onSubmit(assignPlace)
                    Button("Save name", action: assignPlace)
                        .disabled(newPlaceName.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text("Name this transaction")
                } footer: {
                    Text("The bank didn't include a place. Give it a name to categorize it like a place. Other transactions you give the same name are grouped with it.")
                }
            }

            if entry.kind == .debit {
                Section {
                    Picker("Category", selection: $entry.categoryOverride) {
                        Text(entry.merchant == nil ? "None" : "Same as place").tag(SpendCategory?.none)
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.symbol).tag(Optional(category))
                        }
                    }
                } header: {
                    Text(entry.merchant == nil ? "Category" : "This transaction only")
                }
            }

            if let account = entry.account {
                AccountSection(account: account, title: entry.kind == .transfer ? "From" : nil)
            }

            if let destination = entry.toAccount {
                AccountSection(
                    account: destination,
                    title: "To",
                    footer: "Transfers between your own accounts, such as credit card payments, aren't counted as spending or income."
                )
            }

            Section("Details") {
                LabeledContent("Type", value: entry.kindLabel)
                if let balance = entry.balanceMinor {
                    LabeledContent(
                        entry.account?.kind == .card ? "Available limit after" : "Balance after",
                        value: Money.format(balance, currency: entry.balanceCurrency ?? entry.currency)
                    )
                    .monospacedDigit()
                }
                if let sender = entry.sender {
                    LabeledContent("Sender", value: sender)
                }
            }

            Section("Original message") {
                Text(entry.rawMessage)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }

            Section {
                Button("Delete transaction", role: .destructive) { confirmDelete = true }
            }
        }
        .themedList()
        .navigationTitle(entry.kindLabel)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this transaction?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(entry)
                dismiss()
            }
        } message: {
            Text("If you import the same message again, it's added back.")
        }
    }

    private func assignPlace() {
        let name = newPlaceName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let merchant = LedgerImporter(context: context).merchant(named: name)
        merchant.displayName = name
        entry.merchant = merchant
        newPlaceName = ""
    }
}

private struct ConverterSection: View {
    let entry: LedgerEntry
    @State private var rates = ExchangeRates.shared

    var body: some View {
        let home = ExchangeRates.home
        let converted = rates.toHome(entry.amountMinor, from: entry.currency)

        Section {
            LabeledContent("Amount in message", value: Money.format(entry.amountMinor, currency: entry.currency))
                .monospacedDigit()
            HStack {
                Text("1 \(entry.currency) =")
                TextField("Rate", text: Binding(
                    get: { rates.text(for: entry.currency) },
                    set: { rates.setText($0, for: entry.currency) }
                ))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .accessibilityLabel("\(home) per 1 \(entry.currency)")
                Text(home)
                    .foregroundStyle(Theme.muted)
            }
            LabeledContent("In \(home)") {
                Text(converted.map { Money.format($0, currency: home) } ?? "Enter a rate")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(converted == nil ? Theme.accentText : Theme.ink)
            }
        } header: {
            Text("Convert to \(home)")
        } footer: {
            Text(converted == nil
                 ? "This transaction is left out of totals and charts until you enter a rate."
                 : "Totals and charts use the \(home) amount. The rate applies to all \(entry.currency) transactions. Your bank's rate and fees may differ.")
        }
    }
}

private struct PlaceSection: View {
    @Bindable var merchant: Merchant
    let categories: [SpendCategory]

    var body: some View {
        Section {
            TextField("Name", text: $merchant.displayName)
            Picker("Category", selection: $merchant.category) {
                Text("None").tag(SpendCategory?.none)
                ForEach(categories) { category in
                    Label(category.name, systemImage: category.symbol).tag(Optional(category))
                }
            }
        } header: {
            Text("Place")
        } footer: {
            let count = merchant.entries.count
            Text(count == 1 ? "Applies to this place's only transaction." : "Applies to all \(count) transactions at this place.")
        }
    }
}

struct AccountSection: View {
    @Bindable var account: BankAccount
    var title: String? = nil
    var footer: String? = nil

    var body: some View {
        Section {
            LabeledContent("Number", value: account.number)
                .monospacedDigit()
            TextField("Nickname, e.g. Salary account", text: Binding(
                get: { account.nickname ?? "" },
                set: { account.nickname = $0.isEmpty ? nil : $0 }
            ))
        } header: {
            Text(title ?? (account.kind == .card ? "Card" : "Account"))
        } footer: {
            if let footer { Text(footer) }
        }
    }
}

#Preview {
    let container = LedgerStore.preview
    let entry = try! container.mainContext.fetch(FetchDescriptor<LedgerEntry>()).first!
    return NavigationStack { EntryDetailView(entry: entry) }
        .modelContainer(container)
}
