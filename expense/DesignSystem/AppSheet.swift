//  AppSheet.swift
//  expense

import SwiftUI

enum AppSheet {
    static let standardDetents: Set<PresentationDetent> = [.medium, .large]
}

enum DrawerChrome {
    /// Gap from the drawer's top and side edges to header buttons.
    static let edge: CGFloat = 20
    static let button: CGFloat = 44
    static let headerHeight: CGFloat = edge + button + 8
}

/// Solid in full view, clear over the glass island.
private struct DrawerBackground: ViewModifier {
    @Environment(\.drawerFull) private var full

    func body(content: Content) -> some View {
        content
            .containerBackground(full ? Theme.drawer : Color.clear, for: .navigation)
            .background(full ? Theme.drawer : Color.clear)
    }
}

/// Card fill that turns translucent over the glass island.
private struct TileBackground<S: InsettableShape>: ViewModifier {
    let color: Color
    let shape: S
    @Environment(\.drawerFull) private var full

    func body(content: Content) -> some View {
        content.background(full ? color : color.opacity(0.35), in: shape)
    }
}

extension View {
    /// Fixed-height glass header button.
    func drawerButton(circle: Bool = true) -> some View {
        self.font(.body.weight(.semibold))
            .frame(minWidth: DrawerChrome.button, minHeight: DrawerChrome.button)
            .padding(.horizontal, circle ? 0 : 8)
            .contentShape(.capsule)
            .glassEffect(.regular.interactive(), in: .capsule)
    }
}

struct DrawerCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: "xmark").drawerButton() }
            .accessibilityLabel("Close")
            .buttonStyle(.plain)
            .padding(.top, DrawerChrome.edge)
            .padding(.leading, DrawerChrome.edge)
    }
}

/// Title-bar action shown on the trailing side.
struct SheetAction {
    var title: LocalizedStringKey
    var isDisabled = false
    var systemImage = "checkmark"
    var perform: () -> Void
}

private struct AppSheetPresentation: ViewModifier {
    let detents: Set<PresentationDetent>
    @Environment(\.drawerFull) private var full

    func body(content: Content) -> some View {
        content
            .preference(key: DrawerDetentsKey.self, value: DrawerMotion.fractions(from: detents))
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden)
            .background(full ? AppColor.sheet : Color.clear)
            .environment(\.inDrawer, true)
            .tint(Theme.brand)
            .motionPolicy()
    }
}

private struct SheetReveal: ViewModifier {
    @Environment(\.motion) private var motion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear {
                withAnimation(motion.resolve(Motion.fade).delay(Motion.staggerStep)) { shown = true }
            }
    }
}

/// Navigation stack with the shared sheet header: title, close, optional action.
struct AppSheetScaffold<Content: View>: View {
    var dirty = false
    var action: SheetAction?
    @ViewBuilder var content: Content

    @Environment(\.drawerDismiss) private var dismiss
    @Environment(\.drawerFull) private var full
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            content
                .modifier(SheetReveal())
                .containerBackground(full ? AppColor.sheet : Color.clear, for: .navigation)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if full {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Close", systemImage: "xmark") { if dirty { confirmDiscard = true } else { dismiss() } }
                                .labelStyle(.iconOnly)
                        }
                    }
                    if let action {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(action.title, systemImage: action.systemImage, action: action.perform)
                                .labelStyle(.iconOnly)
                                .buttonStyle(.glassProminent)
                                .disabled(action.isDisabled)
                        }
                    }
                }
        }
        .animation(Motion.fade, value: full)
        .preference(key: DrawerLockKey.self, value: dirty)
        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }
}

extension View {
    func tileBackground<S: InsettableShape>(_ color: Color = Theme.tile, in shape: S) -> some View {
        modifier(TileBackground(color: color, shape: shape))
    }

    func drawerBackground() -> some View { modifier(DrawerBackground()) }

    /// Shared sheet chrome. Also apply inside sheets presented elsewhere.
    func appSheetPresentation(detents: Set<PresentationDetent> = AppSheet.standardDetents) -> some View {
        modifier(AppSheetPresentation(detents: detents))
    }

    func appSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        detents: Set<PresentationDetent> = AppSheet.standardDetents,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        drawer(item: item, detents: detents, onDismiss: onDismiss, content: content)
    }

    func appSheet<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = AppSheet.standardDetents,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        drawer(isPresented: isPresented, detents: detents, onDismiss: onDismiss, content: content)
    }
}

#Preview("Sheet") {
    DrawerContainer {
        Text("Host")
            .appSheet(isPresented: .constant(true)) {
                AppSheetScaffold(action: SheetAction(title: "Done") {}) {
                    List { Text("Row") }.navigationTitle("Sheet")
                }
            }
    }
}
