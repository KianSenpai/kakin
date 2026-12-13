//  AppDrawer.swift
//  expense

import SwiftUI

// MARK: - Environment & preferences

struct DrawerDismiss {
    var action: () -> Void = {}
    func callAsFunction() { action() }
}

struct DrawerForceFull {
    var action: (Bool) -> Void = { _ in }
    func callAsFunction(_ on: Bool) { action(on) }
}

extension EnvironmentValues {
    @Entry var drawerForceFull = DrawerForceFull()
    @Entry var drawerDismiss = DrawerDismiss()
    /// True when the drawer fills the screen (solid, with close button).
    @Entry var drawerFull = true
}

struct DrawerDetentsKey: PreferenceKey {
    static let defaultValue: [CGFloat]? = nil
    static func reduce(value: inout [CGFloat]?, nextValue: () -> [CGFloat]?) {
        value = value ?? nextValue()
    }
}

struct DrawerLockKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

enum DrawerMotion {
    static let present = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.45)
    static let dismiss = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.35)
    static let snap = Animation.spring(duration: 0.4, bounce: 0.1)
    static let removeDelay: Duration = .milliseconds(450)

    static func fractions(from detents: Set<PresentationDetent>) -> [CGFloat] {
        var result: [CGFloat] = []
        if detents.contains(.medium) { result.append(0.55) }
        if detents.contains(.large) { result.append(0.94) }
        return result.isEmpty ? [0.94] : result
    }
}

// MARK: - Presenter state

struct DrawerItem: Identifiable {
    let id = UUID()
    var content: AnyView
    var detents: [CGFloat]
    var onClose: () -> Void
    var isOpen = false
}

@Observable @MainActor
final class DrawerCenter {
    var items: [DrawerItem] = []
    /// Fraction of the top drawer dragged away, 0 to 1.
    var dragged: CGFloat = 0
    var locked = false
    /// 1 when the top drawer is in full view, 0 in island.
    var fullness: CGFloat = 1

    var progress: CGFloat {
        items.contains { $0.isOpen } ? (1 - dragged) * fullness : 0
    }

    @discardableResult
    func present(content: AnyView, detents: [CGFloat], onClose: @escaping () -> Void) -> UUID {
        let item = DrawerItem(content: content, detents: detents, onClose: onClose)
        items.append(item)
        Task { @MainActor in
            guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
            withAnimation(DrawerMotion.present) { items[index].isOpen = true }
        }
        return item.id
    }

    func close(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].isOpen else { return }
        let onClose = items[index].onClose
        withAnimation(DrawerMotion.dismiss) {
            items[index].isOpen = false
            dragged = 0
        }
        Task { @MainActor in
            try? await Task.sleep(for: DrawerMotion.removeDelay)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                onClose()
                items.removeAll { $0.id == id && !$0.isOpen }
            }
        }
    }
}

// MARK: - Container

/// Hosts drawers above its content, dimming it while one is open.
struct DrawerContainer<Content: View>: View {
    @State private var center = DrawerCenter()
    @ViewBuilder var content: Content

    var body: some View {
        let progress = center.progress
        ZStack {
            Color.black.ignoresSafeArea()
            content
                .environment(center)
                .allowsHitTesting(center.items.isEmpty)
                .accessibilityHidden(!center.items.isEmpty)

            Color.black.opacity(0.32 * progress)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            Color.clear
                .contentShape(.rect)
                .ignoresSafeArea()
                .allowsHitTesting(!center.items.isEmpty)
                .onTapGesture {
                    if !center.locked, let top = center.items.last(where: \.isOpen) { center.close(top.id) }
                }

            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    ForEach(center.items) { item in
                        DrawerPanel(item: item, center: center, containerHeight: geo.size.height)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea(.container)
            .allowsHitTesting(!center.items.isEmpty)
        }
    }
}

// MARK: - Panel
