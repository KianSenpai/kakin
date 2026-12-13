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

private struct DrawerPanel: View {
    let item: DrawerItem
    let center: DrawerCenter
    let containerHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detentIndex = 0
    @State private var drag: CGFloat = 0
    @State private var dragStartedInHeader: Bool?
    @State private var panelTop: CGFloat = 0
    @State private var preferredDetents: [CGFloat]?
    @State private var locked = false
    @State private var forceFull = false

    private let headerZone: CGFloat = 76

    private var detents: [CGFloat] {
        forceFull ? [0.94] : (preferredDetents ?? item.detents).sorted()
    }

    private var index: Int { min(detentIndex, detents.count - 1) }
    private var baseHeight: CGFloat { containerHeight * detents[index] }
    private var maxHeight: CGFloat { containerHeight * (detents.last ?? 0.94) }

    private var isFull: Bool { detents[index] >= 0.9 }

    private func rubber(_ x: CGFloat) -> CGFloat { 40 * log(1 + max(0, x) / 40) }

    var body: some View {
        let up = max(0, -drag)
        let down = max(0, drag)
        let raw = baseHeight + up
        let height = raw <= maxHeight ? raw : maxHeight + rubber(raw - maxHeight)
        let hidden = containerHeight + 80
        let offset = item.isOpen ? (locked ? rubber(down) : down) : hidden

        let inset: CGFloat = isFull ? 0 : 8
        let bottom = isFull ? Edge.Corner.Style.fixed(0) : .concentric(minimum: 20)
        let shape = ConcentricRectangle(
            topLeadingCorner: .fixed(Radius.sheet), topTrailingCorner: .fixed(Radius.sheet),
            bottomLeadingCorner: bottom, bottomTrailingCorner: bottom
        )

        item.content
            .environment(\.drawerDismiss, DrawerDismiss { center.close(item.id) })
            .environment(\.drawerFull, isFull)
            .environment(\.drawerForceFull, DrawerForceFull { forceFull = $0 })
            .onPreferenceChange(DrawerDetentsKey.self) { preferredDetents = $0 }
            .onPreferenceChange(DrawerLockKey.self) { locked = $0 }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(.secondary.opacity(0.5))
                    .frame(width: 36, height: 5)
                    .padding(.top, 6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .background {
            if isFull {
                shape.fill(AppColor.sheet)
            } else {
                Color.clear.glassEffect(.regular, in: shape)
            }
        }
        .clipShape(shape)
        .shadow(color: .black.opacity(isFull ? 0.18 : 0.12), radius: 24, y: -4)
        .animation(DrawerMotion.snap, value: isFull)
        .padding(.horizontal, inset)
        .padding(.bottom, inset)
        .opacity(reduceMotion && !item.isOpen ? 0 : 1)
        .offset(y: reduceMotion && !item.isOpen ? 0 : offset)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { newValue in
            if dragStartedInHeader == nil { panelTop = newValue }
        }
        .simultaneousGesture(dragGesture)
        .background {
            DrawerBodyPan(
                isActive: item.isOpen && center.items.last?.id == item.id,
                panelTop: panelTop,
                headerZone: headerZone,
                onChange: { drag = $0 },
                onEnd: { finishDrag(translation: $0, velocity: $1) }
            )
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { if !locked { center.close(item.id) } }
        .onChange(of: drag) { _, value in
            center.dragged = containerHeight > 0 ? min(1, max(0, value) / max(baseHeight, 1)) : 0
        }
        .onChange(of: forceFull) { _, on in
            detentIndex = on ? 0 : detents.count - 1
        }
        .animation(DrawerMotion.snap, value: detents)
        .onChange(of: isFull, initial: true) { _, value in
            withAnimation(DrawerMotion.snap) { center.fullness = value ? 1 : 0 }
        }
        .onChange(of: locked, initial: true) { _, value in center.locked = value }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                if dragStartedInHeader == nil {
                    dragStartedInHeader = value.startLocation.y - panelTop < headerZone
                }
                guard dragStartedInHeader == true else { return }
                drag = value.translation.height
            }
            .onEnded { value in
                defer { dragStartedInHeader = nil }
                guard dragStartedInHeader == true else { return }
                finishDrag(translation: value.translation.height, velocity: value.velocity.height)
            }
    }

    private func finishDrag(translation: CGFloat, velocity: CGFloat) {
        let projected = baseHeight - translation - velocity * 0.2
        var candidates = detents.map { containerHeight * $0 }
        if !locked { candidates.append(0) }
        let target = candidates.min { abs($0 - projected) < abs($1 - projected) } ?? baseHeight
        if target == 0 {
            center.close(item.id)
        } else {
            withAnimation(DrawerMotion.snap) {
                detentIndex = detents.firstIndex { containerHeight * $0 == target } ?? index
                drag = 0
            }
        }
    }
}

// MARK: - Presenting modifiers

private struct DrawerPresenter<Item: Identifiable, Drawer: View>: ViewModifier {
    @Binding var item: Item?
    let detents: Set<PresentationDetent>
    let onDismiss: (() -> Void)?
    let drawer: (Item) -> Drawer

    @Environment(DrawerCenter.self) private var center: DrawerCenter?
    @State private var token: UUID?

    func body(content: Content) -> some View {
        content.onChange(of: item?.id, initial: true) { _, _ in sync() }
    }

    private func sync() {
        guard let center else { return }
        if let token {
            center.close(token)
            self.token = nil
        }
        guard let current = item else { return }
        let binding = $item
        let presentedID = current.id
        let dismiss = onDismiss
        token = center.present(
            content: AnyView(drawer(current).appSheetPresentation(detents: detents)),
            detents: DrawerMotion.fractions(from: detents)
        ) {
            if binding.wrappedValue?.id == presentedID { binding.wrappedValue = nil }
            dismiss?()
        }
    }
}

extension View {
    func drawer<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        detents: Set<PresentationDetent> = AppSheet.standardDetents,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(DrawerPresenter(item: item, detents: detents, onDismiss: onDismiss, drawer: content))
    }

    func drawer<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = AppSheet.standardDetents,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        drawer(
            item: Binding<DrawerFlag?>(
                get: { isPresented.wrappedValue ? DrawerFlag() : nil },
                set: { isPresented.wrappedValue = $0 != nil }
            ),
            detents: detents,
            onDismiss: onDismiss
        ) { _ in content() }
    }
}

private struct DrawerFlag: Identifiable {
    let id = 0
}

// MARK: - Body pan

/// Drags the drawer down when a swipe starts on content already scrolled to its top.
private struct DrawerBodyPan: UIViewRepresentable {
    var isActive: Bool
    var panelTop: CGFloat
    var headerZone: CGFloat
    var onChange: (CGFloat) -> Void
    var onEnd: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Anchor {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: Anchor, context: Context) {
        context.coordinator.parent = self
    }

    final class Anchor: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.attach(to: window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: DrawerBodyPan?
        private weak var window: UIWindow?
        private weak var scrollView: UIScrollView?
        private lazy var pan: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
            recognizer.delegate = self
            recognizer.cancelsTouchesInView = false
            return recognizer
        }()

        func attach(to newWindow: UIWindow?) {
            window?.removeGestureRecognizer(pan)
            window = newWindow
            newWindow?.addGestureRecognizer(pan)
        }

        deinit { window?.removeGestureRecognizer(pan) }

        // Content must not be pulled down past its top.
        private func pinToTop() {
            guard let scroll = scrollView else { return }
            let top = -scroll.adjustedContentInset.top
            if scroll.contentOffset.y < top { scroll.contentOffset.y = top }
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let parent, parent.isActive, let window else { return false }
            let point = pan.location(in: window)
            let velocity = pan.velocity(in: window)
            guard point.y - parent.panelTop >= parent.headerZone else { return false }
            scrollView = nil
            var view = window.hitTest(point, with: nil)
            while let current = view {
                if let scroll = current as? UIScrollView,
                   scroll.alwaysBounceVertical || scroll.contentSize.height > scroll.bounds.height {
                    guard velocity.y > 0, velocity.y > abs(velocity.x),
                          scroll.contentOffset.y <= -scroll.adjustedContentInset.top + 0.5 else { return false }
                    scrollView = scroll
                    return true
                }
                view = current.superview
            }
            return velocity.y > 0 && velocity.y > abs(velocity.x)
        }

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }

        @objc private func handle(_ recognizer: UIPanGestureRecognizer) {
            guard let parent else { return }
            let y = recognizer.translation(in: recognizer.view).y
            switch recognizer.state {
            case .began:
                // Cancel the scroll view's own pan so it doesn't bounce.
                scrollView?.panGestureRecognizer.isEnabled = false
                scrollView?.panGestureRecognizer.isEnabled = true
                pinToTop()
                parent.onChange(max(0, y))
            case .changed:
                pinToTop()
                parent.onChange(max(0, y))
            case .ended, .cancelled, .failed:
                pinToTop()
                parent.onEnd(max(0, y), recognizer.velocity(in: recognizer.view).y)
                scrollView = nil
            default:
                break
            }
        }
    }
}
