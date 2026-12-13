//  ContentView.swift
//  expense
//  Created by Kian AliAkbari on 12/1/26.

import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("didOnboard") private var didOnboard = false
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @State private var prompt = PlacePrompt.shared
    @State private var promptedPlace: Merchant?
    @State private var selection = 0
    @State private var splash = true

    var body: some View {
        DrawerContainer { tabs }
            .overlay { if splash { SplashView { splash = false }.transition(.identity) } }
    }

    private var tabs: some View {
        TabView(selection: $selection) {
            Tab("Overview", systemImage: "chart.xyaxis.line", value: 0) {
                SummaryView().tabSlide(value: 0, selection: selection)
            }
            Tab("Activity", systemImage: "list.bullet.rectangle", value: 1) {
                ActivityView().tabSlide(value: 1, selection: selection)
            }
            Tab("Plan", systemImage: "target", value: 2) {
                PlanView().tabSlide(value: 2, selection: selection)
            }
            Tab("Settings", systemImage: "gearshape", value: 3) {
                SettingsView().tabSlide(value: 3, selection: selection)
            }
        }
        .preferredColorScheme((AppearanceMode(rawValue: appearanceRaw) ?? .system).colorScheme)
        .tint(Theme.brand)
        .environment(\.brandPage, BrandPage(rawValue: selection) ?? .overview)
        .motion(Motion.fade, value: selection)
        .motionPolicy()
        .selectionHaptic(selection)
        .fullScreenCover(isPresented: Binding(get: { !didOnboard }, set: { didOnboard = !$0 })) {
            OnboardingFlow { didOnboard = true }
        }
        .appSheet(item: $promptedPlace) { place in
            AppSheetScaffold(action: SheetAction(title: "Done") { promptedPlace = nil }) {
                PlaceDetailView(merchant: place)
            }
        }
        .onChange(of: prompt.merchantKey, initial: true) { openPromptedPlace() }
        .task {
            LedgerStore.seedIfNeeded(context)
            if ProcessInfo.processInfo.arguments.contains("-seedDemo") {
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

private struct TabSlide: ViewModifier {
    let value: Int
    let selection: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var offset: CGFloat = 0
    @State private var opacity: Double = 1

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .opacity(opacity)
            .onChange(of: selection) { old, new in
                guard new == value else { return }
                offset = reduceMotion ? 0 : (new > old ? 36 : -36)
                opacity = 0
                DispatchQueue.main.async {
                    withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.3)) {
                        offset = 0
                        opacity = 1
                    }
                }
            }
    }
}

private extension View {
    func tabSlide(value: Int, selection: Int) -> some View {
        modifier(TabSlide(value: value, selection: selection))
    }
}
