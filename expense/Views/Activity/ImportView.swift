//  ImportView.swift
//  expense

import SwiftData
import BorderBeamKit
import SwiftUI
import ThinkingOrbsKit

struct ImportView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var outcome: ImportOutcome?

    @State private var aiParsed: [ParsedMessage] = []
    @State private var isReading = false

    private var parsed: [ParsedMessage] {
        let known = MessageParser.parseAll(text)
        let seen = Set(known.map(\.fingerprint))
        return known + aiParsed.filter { !seen.contains($0.fingerprint) }
    }

    private var statements: [ParsedStatement] { MessageParser.parseStatements(text) }

    var body: some View {
        let parsed = self.parsed
        let statements = self.statements
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .font(.callout)
                        .frame(minHeight: 150)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("Paste one or more bank messages")
                                    .font(.callout)
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    HStack {
                        PasteButton(payloadType: String.self) { strings in
                            let pasted = strings.joined(separator: "\n")
                            text = text.isEmpty ? pasted : text + "\n" + pasted
                        }
                        .labelStyle(.titleAndIcon)
                        Spacer()
                        if text.isEmpty {
                            Button("Try sample") { text = LedgerStore.sampleMessages }
                                .buttonStyle(.borderless)
                        } else {
                            Button("Clear", role: .destructive) { text = "" }
                                .buttonStyle(.borderless)
                        }
                    }
                } footer: {
                    Text("To copy several messages, long-press each one in Messages and choose Copy. Messages that are already recorded are skipped.")
                }

                if !statements.isEmpty {
                    Section {
                        ForEach(statements) { statement in
                            HStack(spacing: 12) {
                                GlyphTile(symbol: "calendar.badge.clock", tint: Theme.brand, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Card statement")
                                        .font(.subheadline.weight(.medium))
                                    Text("••\u{2009}\(String(statement.cardNumber.filter(\.isNumber).suffix(4))) · due \(statement.dueDate.formatted(.dateTime.day().month(.abbreviated)))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("Min " + Money.format(statement.minimumMinor, currency: statement.currency))
                                    .font(.subheadline.weight(.medium))
                                    .monospacedDigit()
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text("Payment reminder")
                    }
                }

                if !parsed.isEmpty {
                    Section {
                        ForEach(parsed) { message in
                            ParsedRow(message: message)
                        }
                    } header: {
                        Text(parsed.count == 1 ? "1 transaction found" : "\(parsed.count) transactions found")
                    }
                } else if statements.isEmpty && isReading {
                    Section {
                        HStack(spacing: 10) {
                            ThinkingOrb(state: .searching, size: .px20)
                                .frame(width: 20, height: 20)
                            Text("Reading with Apple Intelligence…")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .borderBeam(.md, colorVariant: .colorful, theme: .auto, active: isReading, borderRadius: 12)
                        .listRowBackground(Theme.surface)
                    }
                } else if statements.isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        Label("No transactions found. Check that the full message was pasted.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .themedList()
            .task(id: text) {
                aiParsed = []
                isReading = false
                let hasUnknown = text
                    .components(separatedBy: "\n\n")
                    .contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && MessageParser.parseAll($0).isEmpty && MessageParser.parseStatements($0).isEmpty }
                guard hasUnknown, MessageExtractor.isAvailable else { return }
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                isReading = true
                let result = await MessageExtractor.aiFallback(for: text)
                // A newer task owns the state now.
                guard !Task.isCancelled else { return }
                aiParsed = result
                isReading = false
            }
            .navigationTitle("Add Messages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        let result = LedgerImporter(context: context).importMessages(parsed, statements: statements, sender: nil)
                        PaymentNotifier.cancel(result.paidReminderIDs)
                        Task { await PaymentNotifier.schedule(result.reminders) }
                        outcome = result
                    }
                    .disabled(parsed.isEmpty && statements.isEmpty)
                }
            }
            .alert("Import complete", isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
                Button("Done") { dismiss() }
            } message: {
                Text(outcome?.summary ?? "")
            }
        }
    }
}

private struct ParsedRow: View {
    let message: ParsedMessage

    var body: some View {
        HStack(spacing: 12) {
            GlyphTile(
                symbol: message.kind == .transfer ? "arrow.left.arrow.right" : message.kind == .credit ? "arrow.down.left" : (message.accountKind == .card ? "creditcard" : "arrow.up.right"),
                tint: message.kind == .credit ? Theme.positive : Theme.brand,
                size: 32
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(message.merchant.map(Merchant.prettyName) ?? (message.kind == .transfer ? "Transfer" : (message.kind == .credit ? "Deposit" : "Account debit")))
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text("••\u{2009}\(String((message.accountNumber.isEmpty ? (message.toAccountNumber ?? "") : message.accountNumber).filter(\.isNumber).suffix(4))) · \(message.date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text((message.kind == .credit ? "+" : "") + Money.format(message.amountMinor, currency: message.currency))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(message.kind == .credit ? Theme.positive : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    ImportView()
        .modelContainer(LedgerStore.preview)
}
