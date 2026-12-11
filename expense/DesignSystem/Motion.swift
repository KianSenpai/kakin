//  Motion.swift
//  expense

import SwiftUI

enum Motion {
    /// Interactions: presses, selection, toggles.
    static let snappy = Animation.snappy(duration: 0.28, extraBounce: 0)
    /// Layout and content changes.
    static let smooth = Animation.smooth(duration: 0.4, extraBounce: 0)
    /// Confirmation moments only.
    static let bouncy = Animation.bouncy(duration: 0.5, extraBounce: 0.2)
    /// Opacity changes stay under 0.2 s.
    static let fade = Animation.easeOut(duration: 0.18)

    static let staggerStep: Double = 0.04
    static let staggerLimit = 8
    static let pressedScale: CGFloat = 0.97

    static func staggerDelay(_ index: Int) -> Double {
        Double(min(max(index, 0), staggerLimit - 1)) * staggerStep
    }
}

/// Resolves animations against Reduce Motion.
struct MotionPolicy {
    var reduceMotion = false

    func resolve(_ animation: Animation) -> Animation {
        reduceMotion ? Motion.fade : animation
    }

    func slide(_ edge: Edge = .top) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: edge))
    }

    func perform<Result>(_ animation: Animation = Motion.snappy, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(resolve(animation), body)
    }
}

extension EnvironmentValues {
    @Entry var motion = MotionPolicy()
}

private struct MotionRoot: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.environment(\.motion, MotionPolicy(reduceMotion: reduceMotion))
    }
}

private struct MotionValue<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.motion) private var motion

    func body(content: Content) -> some View {
        content.animation(motion.resolve(animation), value: value)
    }
}

private struct StaggeredReveal: ViewModifier {
    let index: Int
    @Environment(\.motion) private var motion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || motion.reduceMotion ? 0 : Spacing.xs)
            .onAppear {
                guard !shown else { return }
                withAnimation(motion.resolve(Motion.smooth).delay(Motion.staggerDelay(index))) { shown = true }
            }
    }
}

extension View {
    /// Applies the Reduce Motion policy; call once near the root.
    func motionPolicy() -> some View { modifier(MotionRoot()) }

    /// Scoped animation that respects Reduce Motion.
    func motion<Value: Equatable>(_ animation: Animation = Motion.smooth, value: Value) -> some View {
        modifier(MotionValue(animation: animation, value: value))
    }

    /// Fades in once; 40 ms steps, capped at 8.
    func staggeredReveal(_ index: Int = 0) -> some View {
        modifier(StaggeredReveal(index: index))
    }

    /// Animated amount change.
    func numericChange<Value: Equatable>(_ value: Value) -> some View {
        contentTransition(.numericText()).motion(Motion.snappy, value: value)
    }
}

// MARK: - Haptics

extension View {
    func selectionHaptic<Trigger: Equatable>(_ trigger: Trigger) -> some View {
        sensoryFeedback(.selection, trigger: trigger)
    }

    func tapHaptic<Trigger: Equatable>(_ trigger: Trigger) -> some View {
        sensoryFeedback(.impact(flexibility: .soft), trigger: trigger)
    }

    func successHaptic<Trigger: Equatable>(_ trigger: Trigger) -> some View {
        sensoryFeedback(.success, trigger: trigger)
    }

    func warningHaptic<Trigger: Equatable>(_ trigger: Trigger) -> some View {
        sensoryFeedback(.warning, trigger: trigger)
    }
}

// MARK: - Press state

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration)
    }

    private struct PressableBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.motion) private var motion

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !motion.reduceMotion ? Motion.pressedScale : 1)
                .opacity(configuration.isPressed && motion.reduceMotion ? 0.7 : 1)
                .animation(motion.resolve(Motion.snappy), value: configuration.isPressed)
                .sensoryFeedback(.impact(flexibility: .soft), trigger: configuration.isPressed) { _, pressed in pressed }
        }
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

// MARK: - Hero transitions

extension View {
    func heroSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        matchedTransitionSource(id: id, in: namespace)
    }

    func heroDestination(id: some Hashable, in namespace: Namespace.ID) -> some View {
        navigationTransition(.zoom(sourceID: id, in: namespace))
    }
}
