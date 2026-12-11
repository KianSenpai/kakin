//  AppSheet.swift
//  expense

import SwiftUI

enum AppSheet {
    static let standardDetents: Set<PresentationDetent> = [.medium, .large]
}

/// Title-bar action shown on the trailing side.
struct SheetAction {
    var title: LocalizedStringKey
    var isDisabled = false
    var perform: () -> Void
}

private struct AppSheetPresentation: ViewModifier {
    let detents: Set<PresentationDetent>

    func body(content: Content) -> some View {
        content
            .presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(Radius.sheet)
            .presentationBackgroundInteraction(.disabled)
            .scrollDismissesKeyboard(.interactively)
            .tint(Theme.brand)
            .motionPolicy()
            .modifier(LegacySheetBackground())
    }
}

/// iOS 26 uses the system sheet material.
private struct LegacySheetBackground: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content.presentationBackground(AppColor.sheet)
        }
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

    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            content
                .modifier(SheetReveal())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) {
                            if dirty { confirmDiscard = true } else { dismiss() }
                        }
                    }
                    if let action {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(action.title, action: action.perform)
                                .disabled(action.isDisabled)
                        }
                    }
                }
        }
        .interactiveDismissDisabled(dirty)
        .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }
}

extension View {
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
        sheet(item: item, onDismiss: onDismiss) { item in
            content(item).appSheetPresentation(detents: detents)
        }
    }

    func appSheet<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = AppSheet.standardDetents,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().appSheetPresentation(detents: detents)
        }
    }
}

#Preview("Sheet") {
    Text("Host")
        .appSheet(isPresented: .constant(true)) {
            AppSheetScaffold(action: SheetAction(title: "Done") {}) {
                List { Text("Row") }.navigationTitle("Sheet")
            }
        }
}
