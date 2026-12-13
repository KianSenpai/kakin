//  CardsRow.swift
//  expense

import SwiftUI
import SwiftData

struct CardsRow: View {
    let accounts: [BankAccount]
    let summary: PeriodSummary
    @State private var showInfo = false
    @AppStorage("maskBalances") private var masked = true
    @State private var renaming: BankAccount?
    @State private var nickname = ""
    @State private var removing: BankAccount?
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.xs) {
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
                HStack(spacing: Spacing.md) {
                    ForEach(Array(accounts.enumerated()), id: \.element.persistentModelID) { index, account in
                        NavigationLink {
                            EntriesListView(title: account.displayName, entries: account.entries + account.incoming)
                        } label: {
                            AccountCardView(account: account, spentMinor: spent(on: account), paidMinor: paid(on: account), currency: summary.currency, style: index, masked: masked)
                        }
                        .buttonStyle(.pressable)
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
        PaymentNotifier.cancel(account.statements.map(\.reminderID))
        for entry in account.entries + account.incoming { context.delete(entry) }
        for statement in account.statements { context.delete(statement) }
        context.delete(account)
        try? context.save()
        WidgetSync.refresh(context)
    }

    private func spent(on account: BankAccount) -> Int {
        let purchases = summary.spending.filter { $0.account?.persistentModelID == account.persistentModelID }.reduce(0) { $0 + $1.spendMinor }
        // Card bill payments leave this account.
        let billPayments = summary.entries
            .filter { $0.kind == .transfer && $0.toAccount?.kind == .card && $0.account?.persistentModelID == account.persistentModelID }
            .reduce(0) { $0 + $1.homeMinor }
        return purchases + billPayments
    }

    private func paid(on card: BankAccount) -> Int {
        guard card.kind == .card else { return 0 }
        return summary.entries
            .filter { $0.kind == .transfer && $0.toAccount?.persistentModelID == card.persistentModelID }
            .reduce(0) { $0 + $1.homeMinor }
    }
}

private struct AccountCardView: View {
    let account: BankAccount
    let spentMinor: Int
    var paidMinor = 0
    let currency: String
    let style: Int
    let masked: Bool

    var body: some View {
        let latest = account.entries.filter { $0.balanceMinor != nil }.max { $0.date < $1.date }
        // Card-payment debits carry no balance; deduct those after the last known one.
        let deducted = latest.map { last in
            account.entries
                .filter { $0.kind == .transfer && $0.balanceMinor == nil && $0.date > last.date && $0.currency == (last.balanceCurrency ?? last.currency) }
                .reduce(0) { $0 + $1.amountMinor }
        } ?? 0
        // Bill payments restore the card's available limit.
        let restored = latest.map { last in
            account.incoming
                .filter { $0.kind == .transfer && $0.date > last.date && $0.currency == (last.balanceCurrency ?? last.currency) }
                .reduce(0) { $0 + $1.amountMinor }
        } ?? 0
        let balance = latest?.balanceMinor.map { Money.format($0 - deducted + restored, currency: latest?.balanceCurrency ?? latest?.currency ?? currency) } ?? "—"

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
                .padding(.trailing, Spacing.banner)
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
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(paidMinor > 0 ? "Spent \(Money.plain(spentMinor)) · Paid \(Money.plain(paidMinor))" : "Spent \(Money.plain(spentMinor))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.65))
                }
                .padding([.bottom, .leading], 18)
            }
            .foregroundStyle(.primary)
            .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in min(max(width * 0.82, 270), 340) }
            .clipShape(.rect(cornerRadius: Radius.xl, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5))
            .softShadow(radius: 14, y: 8)
            .accessibilityElement(children: .combine)
    }
}
