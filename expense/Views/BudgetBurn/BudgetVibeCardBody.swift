//  BudgetVibeCardBody.swift
//  expense

import BorderBeamKit
import SwiftUI

struct BudgetVibeCardBody: View {
    let metrics: VibeMetrics
    let vm: BudgetVibeViewModel
    var onSetBudget: () -> Void = {}

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var onScreen = true
    @State private var talking = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var level: Double

    private static let catFraction = 0.38

    init(metrics: VibeMetrics, vm: BudgetVibeViewModel, onSetBudget: @escaping () -> Void = {}) {
        self.metrics = metrics
        self.vm = vm
        self.onSetBudget = onSetBudget
        _level = State(initialValue: Double(FireSpec.make(state: metrics.state, intensity: metrics.intensity).flames))
    }

    private var tint: Color { metrics.state.vibeTint }
    private var large: Bool { typeSize.isAccessibilitySize }
    private var spec: FireSpec { FireSpec.make(state: metrics.state, intensity: metrics.intensity, lowPower: lowPower) }
    private var over: Bool { metrics.leftMinor <= 0 }
    private var animated: Bool { !reduceMotion && onScreen && scenePhase == .active }
    private var catMood: CatMood { if case .mood(let m) = vm.face { m } else { vm.mood } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            bubble
            bottomRow
        }
        .padding(18)
        .background(scheme == .dark ? Color.black : Color.white, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            if scheme == .dark {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
        }
        .borderBeam(.md, colorVariant: .colorful, theme: .auto, active: vm.isThinking, borderRadius: Radius.card)
        .shadow(color: scheme == .dark ? .clear : .black.opacity(0.10), radius: 18, x: 0, y: 8)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onChange(of: spec.flames) { _, new in
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { level = Double(new) }
        }
        .sensoryFeedback(trigger: metrics.state) { old, new in
            guard new > old else { return nil }
            return switch new {
            case .calm: nil
            case .alert: .impact(weight: .light)
            case .danger: .impact(weight: .medium)
            case .lifeSupport: .warning
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: vm.regenCount)
        .onChange(of: vm.roastText) { _, text in
            if !vm.isThinking, !text.isEmpty { AccessibilityNotification.Announcement(text).post() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAction(named: "Roast me again") { vm.regenerate(userInitiated: true) }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Budget").font(.headline).foregroundStyle(Theme.ink)
                Text("\(metrics.daysLeft) \(metrics.daysLeft == 1 ? "day" : "days") left")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Button { vm.regenerate(userInitiated: true) } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            .buttonStyle(VibePressStyle())
            .disabled(vm.isThinking)
            .accessibilityHidden(true)
        }
    }

    // MARK: Bubble

    private static let line: CGFloat = 21

    private var bubble: some View {
        Group {
            switch vm.phase {
            case .idle, .thinking: ThinkingDots(animated: !reduceMotion && onScreen)
            case .typing(let text, let started):
                if reduceMotion {
                    Text(text).transition(.opacity)
                } else {
                    TypewriterText(
                        text: text, startedAt: started,
                        schedule: TypingSchedule.make(text: text, cps: catMood.preset.charsPerSecond, seed: vm.typingSeed, sleepy: catMood == .sleepy),
                        tint: tint, onTalking: { talking = $0 }, onFinished: { vm.typingFinished() })
                }
            case .shown(let text): Text(text)
            }
        }
        .font(.subheadline)
        .lineSpacing(6)
        .foregroundStyle(Color(rgb: 0x2B2536))
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22).padding(.vertical, 18)
                .padding(.bottom, SpeechBubbleShape.tailHeight)
        .background(SpeechBubbleShape(tipFraction: 1 - Self.catFraction / 2).fill(.white))
        .overlay(SpeechBubbleShape(tipFraction: 1 - Self.catFraction / 2).stroke(Color(rgb: 0xB6AED6), lineWidth: 3))
        .contentShape(SpeechBubbleShape(tipFraction: 1 - Self.catFraction / 2))
        .onTapGesture { vm.bubbleTapped() }
        .padding(.bottom, -34)
        .zIndex(1)
        .animation(.smooth(duration: 0.35), value: vm.isThinking)
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : nil, value: vm.roastText)
    }

    // MARK: Bottom row

    private var bottomRow: some View {
        GeometryReader { geo in
            let catWidth = geo.size.width * (large ? 0.3 : Self.catFraction)
            let fireWidth = geo.size.width * 0.55
            ZStack(alignment: .bottomTrailing) {
                scene(catWidth: catWidth, fireWidth: fireWidth, height: geo.size.height)
                metricsColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.trailing, fireWidth)
            }
        }
        .frame(height: max(large ? 260 : 130, 0))
    }

    private func scene(catWidth: CGFloat, fireWidth: CGFloat, height: CGFloat) -> some View {
        let fire = metrics.state != .calm
        return ZStack(alignment: .bottomTrailing) {
            if fire {
                VibeFireView(layer: .back, spec: spec, state: metrics.state, level: level, paused: !animated, animated: !reduceMotion)
                    .frame(width: fireWidth, height: height)
            }
            if fire {
                VibeFireView(layer: .front, spec: spec, state: metrics.state, level: level, paused: !animated, animated: !reduceMotion)
                    .frame(width: fireWidth, height: height)
            }
            if spec.props, !large {
                Image("iv_drip").resizable().scaledToFit().frame(height: height * 0.9)
                    .padding(.trailing, catWidth * 0.8)
                    .opacity(0.9)
                Image("ecg_monitor").resizable().scaledToFit().frame(width: fireWidth * 0.3)
                    .opacity(0.9)
            }
            Button { vm.regenerate(userInitiated: true) } label: {
                CatStackView(mood: catMood, thinking: vm.face == .thinking, talking: talking, animated: animated)
                    .frame(width: catWidth)
            }
            .buttonStyle(VibePressStyle())
            .disabled(vm.isThinking)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityHidden(true)
    }

    private var metricsColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            if metrics.hasBudget {
                Text(metrics.leftMinor < 0 ? "Over budget by" : "Left to spend")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                Text(Money.format(abs(metrics.leftMinor), currency: metrics.currency))
                    .font(.title2.weight(.heavy)).monospacedDigit().foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .minimumScaleFactor(0.7).lineLimit(1)
                Text(over ? "Nothing left to spend per day" : "\(Money.format(metrics.perDayMinor, currency: metrics.currency)) per day")
                    .font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
                    .contentTransition(.numericText())
                Capsule().fill(Theme.muted.opacity(0.2)).frame(height: 8)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in Capsule().fill(tint).frame(width: g.size.width * metrics.spentFraction) }
                    }
                    .clipShape(.capsule)
                Text("\(Int((metrics.spentFraction * 100).rounded()))% used")
                    .font(.caption).foregroundStyle(Theme.muted)
            } else {
                Text("No budget yet").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                Button("Set a budget", action: onSetBudget)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.brand)
            }
        }
    }

    // MARK: Accessibility

    private var accessibilityText: String {
        let perDay = over ? "Nothing left to spend per day." : "You can spend \(Money.format(metrics.perDayMinor, currency: metrics.currency)) per day to stay within budget."
        var parts = ["Budget status: \(metrics.state.label). Cat mood: \(catMood.rawValue). \(perDay)", "Budget.", "\(metrics.daysLeft) days left."]
        if metrics.hasBudget {
            parts.append("\(Money.format(abs(metrics.leftMinor), currency: metrics.currency)) \(metrics.leftMinor < 0 ? "over budget" : "left").")
            parts.append("\(Int((metrics.spentFraction * 100).rounded())) percent used.")
        }
        parts.append(vm.isThinking ? "Cat is thinking." : vm.roastText)
        return parts.joined(separator: " ")
    }
}

struct VibePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

struct ThinkingDots: View {
    var animated = true
    private let color = Color(rgb: 0x9A93B5)

    var body: some View {
        TimelineView(.animation(paused: !animated)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    let p = ((t - 0.15 * Double(i)) / 0.9).truncatingRemainder(dividingBy: 1)
                    let lift = animated ? sin(.pi * min(max(p * 2, 0), 1)) * (p < 0.5 ? 1 : 0) : 0
                    Circle().fill(color).frame(width: 7, height: 7)
                        .scaleEffect(0.75 + 0.25 * lift)
                        .offset(y: -4 * lift)
                        .opacity(animated ? 1 : 0.6)
                }
            }
        }
        .frame(height: 21, alignment: .center)
    }
}

// MARK: Previews

@MainActor
private func previewModel(_ state: BudgetState, _ intensity: Double, mood: CatMood? = nil, text: String? = "34% of your spending, 212.400 OMR, happens at 11 PM. your wallet works the night shift.") -> (VibeMetrics, BudgetVibeViewModel) {
    let metrics = VibeMetrics(state: state, intensity: intensity, leftMinor: state == .lifeSupport ? -25_000 : 180_000, perDayMinor: 9_000, daysLeft: 20, spentFraction: [0.3, 0.55, 0.8, 1][state.rawValue], currency: "OMR", hasBudget: true)
    let vm = BudgetVibeViewModel(
        generator: StaticVibeGenerator(text: text), sleep: { _ in }, hour: { _ in mood == .sleepy ? 2 : 12 })
    vm.appear(VibeInput(scope: VibeScope(id: "p\(state)", periodStart: .now, currency: "OMR"), state: state, intensity: intensity, transactionCount: 1, daysSinceLastTransaction: 0))
    return (metrics, vm)
}

#Preview("Moods light") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach([(BudgetState.calm, 0.2), (.alert, 0.2), (.alert, 0.7), (.danger, 0.2), (.danger, 0.7), (.lifeSupport, 1)], id: \.1) { s, i in
                let m = previewModel(s, i)
                BudgetVibeCardBody(metrics: m.0, vm: m.1)
            }
        }
        .padding()
    }
}

#Preview("Dark XXL") {
    let m = previewModel(.danger, 0.7)
    ScrollView { BudgetVibeCardBody(metrics: m.0, vm: m.1).padding() }
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}

#Preview("No budget") {
    let m = previewModel(.calm, 0)
    BudgetVibeCardBody(metrics: VibeMetrics(state: .calm, intensity: 0, leftMinor: 0, perDayMinor: 0, daysLeft: 20, spentFraction: 0, currency: "OMR", hasBudget: false), vm: m.1).padding()
}
