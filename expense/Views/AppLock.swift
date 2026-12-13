//  AppLock.swift
//  expense

import LocalAuthentication
import SwiftUI

enum AppLock {
    static let key = "appLockEnabled"
}

private struct AppLockModifier: ViewModifier {
    let phase: ScenePhase
    @AppStorage(AppLock.key) private var enabled = false
    @State private var locked = true
    @State private var authenticating = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if enabled && (locked || phase != .active) {
                    ZStack {
                        Rectangle().fill(.background).ignoresSafeArea()
                        if locked && phase == .active {
                            Button("Unlock", systemImage: "lock.fill") { Task { await unlock() } }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .onChange(of: phase) { _, new in
                if new == .background { locked = true }
                if new == .active { Task { await unlock() } }
            }
            .onChange(of: enabled) { _, on in if on { locked = false } }
            .task { await unlock() }
    }

    private func unlock() async {
        guard enabled, locked, !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let ok = try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Kakin")
        if ok == true { locked = false }
    }
}

extension View {
    func appLock(_ phase: ScenePhase) -> some View { modifier(AppLockModifier(phase: phase)) }
}
