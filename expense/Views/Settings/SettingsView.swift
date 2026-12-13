//  SettingsView.swift
//  expense

import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TrustedSender.name) private var senders: [TrustedSender]
    @Query(sort: \BankAccount.number) private var accounts: [BankAccount]
    @Query private var entries: [LedgerEntry]

    @State private var newSender = ""
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @State private var showImport = false
    @State private var showGuide = false
    @State private var editingAccount: BankAccount?
    @State private var confirmWipe = false
    @State private var wipeFailed = false
    @AppStorage(LedgerStore.demoKey) private var demo = false
    @AppStorage(AppLock.key) private var appLockOn = false
    @AppStorage(Period.monthStartKey) private var monthStartDay = 1

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    GlassSegmentedControl(
                        options: AppearanceMode.allCases.map { (LocalizedStringKey($0.title), $0.rawValue) },
                        selection: $appearanceRaw
                    )
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Appearance")
                }

                Section {
                    Picker("Month starts on day", selection: $monthStartDay) {
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                } header: {
                    Text("Month")
                } footer: {
                    Text("Set this to the day your salary arrives. Monthly totals, budgets and insights follow it.")
                }

                Section {
                    Toggle("Require Face ID / passcode", isOn: $appLockOn)
                } header: {
                    Text("Security")
                } footer: {
                    Text("Locks the app whenever you leave it.")
                }

                AIModelSection()

                Section {
                    Button {
                        showGuide = true
                    } label: {
                        Label("Record messages automatically", systemImage: "bolt.badge.automatic")
                    }
                    Button {
                        showImport = true
                    } label: {
                        Label("Paste messages", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Import")
                }

                Section {
                    ForEach(senders) { sender in
                        Text(sender.name)
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(senders[index]) }
                    }
                    HStack {
                        TextField("Sender name, e.g. BankMuscat", text: $newSender)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(addSender)
                        Button("Add", action: addSender)
                            .disabled(newSender.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Bank senders")
                } footer: {
                    Text(senders.isEmpty
                         ? "The automation records messages from any sender until you add one here."
                         : "The automation only records messages from these senders.")
                }

                if !accounts.isEmpty {
                    Section {
                        ForEach(accounts) { account in
                            Button {
                                editingAccount = account
                            } label: {
                                Label {
                                    LabeledContent(account.displayName, value: "\(account.entries.count)")
                                        .monospacedDigit()
                                } icon: {
                                    Image(systemName: account.symbol)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Cards & accounts")
                    } footer: {
                        Text("Give accounts a nickname to recognize them more easily.")
                    }
                }

                Section {
                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Label("Categories", systemImage: "square.grid.2x2")
                    }
                }

                Section {
                    Toggle("Demo data", isOn: Binding(
                        get: { demo },
                        set: { on in
                            if on { LedgerStore.resetDemo() }
                            demo = on
                            WidgetSync.refresh(LedgerStore.active.mainContext)
                        }
                    ))
                } footer: {
                    Text("Shows sample cards and transactions. Your real data is kept and returns when you turn this off.")
                }

                Section {
                    Button("Delete all transactions", role: .destructive) { confirmWipe = true }
                        .disabled(entries.isEmpty)
                } footer: {
                    Text("Your categories, places, and senders are kept.")
                }
            }
            .themedList()
            .navigationTitle("Settings")
            .appSheet(isPresented: $showImport) { ImportView() }
            .appSheet(isPresented: $showGuide) { AppSheetScaffold { AutomationGuideView() } }
            .appSheet(item: $editingAccount) { account in
                AppSheetScaffold {
                    Form { AccountSection(account: account) }
                        .themedList()
                        .navigationTitle(account.displayName)
                }
            }
            .confirmationDialog("Delete all \(entries.count) transactions?", isPresented: $confirmWipe, titleVisibility: .visible) {
                Button("Delete all", role: .destructive) {
                    do {
                        let reminderIDs = ((try? context.fetch(FetchDescriptor<CardStatement>())) ?? []).map(\.reminderID)
                        try context.delete(model: LedgerEntry.self)
                        try context.delete(model: CardStatement.self)
                        try context.save()
                        PaymentNotifier.cancel(reminderIDs)
                        WidgetSync.refresh(context)
                    } catch {
                        context.rollback()
                        wipeFailed = true
                    }
                }
            }
            .alert("Couldn't delete transactions", isPresented: $wipeFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Nothing was removed. Try again.")
            }
        }
    }

    private func addSender() {
        let name = newSender.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty,
              !senders.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
        else { newSender = ""; return }
        context.insert(TrustedSender(name: name))
        newSender = ""
    }
}

struct AutomationGuideView: View {
    @Environment(\.openURL) private var openURL

    static let steps: [(String, String)] = [
        ("Open the Shortcuts app", "Tap Open Shortcuts below, or find the purple Shortcuts app on your Home Screen."),
        ("Go to Automation", "At the bottom of the screen, tap the Automation tab. Then tap the + button at the top right."),
        ("Pick the Message trigger", "In the list or search field, tap Message (the green speech bubble). If you don't see it, type Message in the search field."),
        ("Choose what it listens for", "Banks that text from a name (like BankMuscat) can't be picked as a Sender, so leave Sender empty. Tap Message Contains and type a word that is in every bank SMS, like OMR. Then tap Done."),
        ("Pick Run Immediately", "Under the trigger, tap Run Immediately (not Run After Confirmation). Turn Notify When Run off if you don't want a banner each time. Tap Next."),
        ("Start a blank automation", "Tap New Blank Automation. Then tap Add Action."),
        ("Find Log Bank Message", "In the search field type Log Bank Message. Tap the result with the Expense app icon to add it. It appears as: Log Message."),
        ("Fill in Message", "In the action, tap the gray Message pill. A bar appears above the keyboard. Do NOT type. Tap Select Variable in that bar, then tap Shortcut Input in the list. The pill now reads Shortcut Input."),
        ("Leave Sender empty", "Tap the blue arrow next to the pill to show Sender. Clear anything you typed there so it's blank. A blank Sender means any sender is accepted. Since the trigger already filters on OMR, that works fine."),
        ("Save it", "Tap Done at the top right. The automation now shows in your Automation list."),
        ("Test it", "Tap the new automation, then the play button at the bottom. If it asks for a message, paste any bank SMS. This page lights up once it runs."),
    ]

    var body: some View {
        List {
            Section {
                Text("iOS doesn't let apps read your Messages. A Shortcuts automation can pass each new bank message to Expense when it arrives. It's set up once, and messages stay on your device.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
            }

            Section {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                        Text("\(index + 1)")
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Theme.brandDeep, in: .rect(cornerRadius: Radius.xxs, style: .continuous))
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(step.0).font(.body.weight(.semibold))
                            Text(step.1).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }

            Section {
                Button {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                } label: {
                    Label("Open Shortcuts", systemImage: "arrow.up.forward.app")
                }
            } footer: {
                Text("To record older messages, paste them on the Add Messages screen.")
            }
        }
        .themedList()
        .navigationTitle("Automatic Import")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingsView()
        .modelContainer(LedgerStore.preview)
}
