//  expenseApp.swift
//  expense
//  Created by Kian AliAkbari on 12/1/26.

import SwiftData
import SwiftUI
import UserNotifications

@main
struct expenseApp: App {
    @AppStorage(LedgerStore.demoKey) private var demo = false
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Needed for cold-start taps.
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .id(demo)
                .modelContainer(demo ? LedgerStore.demoContainer : LedgerStore.container)
                .appLock(scenePhase)
        }
        .onChange(of: scenePhase) { _, _ in
            WidgetSync.refresh(LedgerStore.active.mainContext)
        }
    }
}
