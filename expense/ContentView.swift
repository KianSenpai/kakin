//
//  ContentView.swift
//  expense
//
//  Created by Kian AliAkbari on 12/1/26.
//

import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("didOnboard") private var didOnboard = false
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @State private var prompt = PlacePrompt.shared
    @State private var promptedPlace: Merchant?
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            Tab("Overview", systemImage: "chart.xyaxis.line", value: 0) {
                SummaryView()
            }
            Tab("Activity", systemImage: "list.bullet.rectangle", value: 1) {
                ActivityView()
            }
            Tab("Categories", systemImage: "square.grid.2x2.fill", value: 2) {
                PlacesView()
            }
            Tab("Plan", systemImage: "target", value: 3) {
                PlanView()
            }
            Tab("Settings", systemImage: "gearshape", value: 4) {
                SettingsView()
            }
        }
        .preferredColorScheme((AppearanceMode(rawValue: appearanceRaw) ?? .system).colorScheme)
        .tint(Theme.brand)
        .fullScreenCover(isPresented: Binding(get: { !didOnboard }, set: { didOnboard = !$0 })) {
            OnboardingFlow { didOnboard = true }
                }
        // Opened by notification tap.
        .sheet(item: $promptedPlace) { place in
            NavigationStack {
                PlaceDetailView(merchant: place)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { promptedPlace = nil }
                        }
                    }
            }
            .tint(Theme.brand)
            }
        .onChange(of: prompt.merchantKey, initial: true) { openPromptedPlace() }
        .task {
            LedgerStore.seedIfNeeded(context)
            if ProcessInfo.processInfo.arguments.contains("-seedDemo") {
                // Demo has no real automation.
                UserDefaults.standard.set(true, forKey: SetupKeys.shortcutConnected)
                if ((try? context.fetchCount(FetchDescriptor<LedgerEntry>())) ?? 0) == 0 {
                    DemoData.seed(context)
                }
                DemoData.seedPlan(context)
            }
        }
    }

    private func openPromptedPlace() {
        guard let key = prompt.merchantKey else { return }
        prompt.merchantKey = nil
        var descriptor = FetchDescriptor<Merchant>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        promptedPlace = try? context.fetch(descriptor).first
    }
}

#Preview {
    ContentView()
        .modelContainer(LedgerStore.preview)
}
