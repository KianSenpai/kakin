//
//  BudgetBurnView.swift
//  expense
//

import SwiftUI
import UIKit

/// Animated budget-health scene.
struct BudgetBurnView: View {
    let state: BudgetState
    let intensity: Double
    /// Preformatted amount.
    var remainingPerDay: String?
    var showsPill = true
    var cornerRadius: CGFloat = 24

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progress: Double
    @State private var onScreen = true
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var kit = FireKit()

    init(state: BudgetState, intensity: Double, remainingPerDay: String? = nil, showsPill: Bool = true, cornerRadius: CGFloat = 24) {
        self.showsPill = showsPill
        self.cornerRadius = cornerRadius
        self.state = state
        self.intensity = intensity
        self.remainingPerDay = remainingPerDay
        _progress = State(initialValue: Scenery.progress(state: state, intensity: intensity))
    }

    private var target: Double { Scenery.progress(state: state, intensity: intensity) }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / Scenery.room.width, geo.size.height / Scenery.room.height)
            Group {
                if reduceMotion {
                    BudgetSceneStatic(state: state, intensity: intensity, drawsSweat: true, showsBubble: true)
                } else {
                    BudgetBurnScene(
                        progress: progress, state: state, kit: kit,
                        paused: scenePhase != .active || !onScreen, lowPower: lowPower
                    )
                }
            }
            .frame(width: Scenery.room.width, height: Scenery.room.height)
            .scaleEffect(s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(Scenery.room.width / Scenery.room.height, contentMode: .fit)
        .overlay(alignment: .bottom) { remainingPill }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onChange(of: state) { old, new in
            if new > old { Self.haptic(for: new) }
        }
        .onChange(of: target) { _, new in
            let crossing = Scenery.split(progress: progress).state != state
            withAnimation(.easeInOut(duration: crossing ? 1.2 : 0.6)) { progress = new }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var remainingPill: some View {
        if showsPill, let remainingPerDay {
            Text("\(remainingPerDay) / day")
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.black.opacity(0.55), in: Capsule())
                .padding(.bottom, 10)
        }
    }

    private var accessibilityText: String {
        var text = "Budget status: \(state.label)."
        if let remainingPerDay { text += " You can spend \(remainingPerDay) per day to stay within budget." }
        return text
    }

    private static func haptic(for state: BudgetState) {
        switch state {
        case .calm: break
        case .alert: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .danger: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .lifeSupport:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
}

/// Long-lived particle pools.
final class FireKit {
    let flames = FlameField()
    let smoke = SmokeEmitter()
    let embers = EmberEmitter()
    let origin = Date()
}

/// Interpolates `progress` per frame.
private struct BudgetBurnScene: View, Animatable {
    var progress: Double
    let state: BudgetState
    let kit: FireKit
    let paused: Bool
    let lowPower: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private let tau = 2 * Double.pi

    var body: some View {
        let p = progress
        TimelineView(.animation(minimumInterval: lowPower ? 1.0 / 30.0 : nil, paused: paused)) { timeline in
            let t = timeline.date.timeIntervalSince(kit.origin)
            ZStack(alignment: .topLeading) {
                SceneBackground(progress: p)
                Image("ceiling_smoke").resizable()
                    .opacity(Scenery.piece(p, Scenery.ceilingSmokeKeys))
                    .placed(Scenery.ceiling)
                props(t: t)
                Canvas { ctx, _ in
                    kit.flames.update(t: t, progress: p)
                    kit.flames.draw(into: &ctx, t: t, behindChair: true)
                }
                pig(t: t, p: p)
                SceneTable()
                Image("mug").resizable().placed(Scenery.mug)
                steam(t: t, p: p)
                Canvas { ctx, _ in
                    kit.flames.update(t: t, progress: p)
                    kit.flames.draw(into: &ctx, t: t, behindChair: false)
                    kit.smoke.draw(into: &ctx, t: t, progress: p, flames: kit.flames, cap: lowPower ? 30 : SmokeEmitter.capacity)
                    kit.embers.draw(into: &ctx, t: t, progress: p, flames: kit.flames, cap: lowPower ? 20 : EmberEmitter.capacity)
                }
                SceneVignette(progress: p)
                Color.red
                    .opacity(0.18 * (0.5 - 0.5 * cos(tau * t / 1.5)) * Scenery.ramp(p, 2.8, 3.0))
                    .frame(width: Scenery.room.width, height: Scenery.room.height)
                SceneBubble(text: state.bubbleText)
                    .animation(.easeInOut(duration: 0.4), value: state)
            }
            .frame(width: Scenery.room.width, height: Scenery.room.height)
            .clipped()
        }
    }

    // MARK: Pig

    private func pig(t: Double, p: Double) -> some View {
        let life = state == .lifeSupport
        let bob = 2 * sin(tau * t / 3.5) * (1 - Scenery.ramp(p, 1.5, 2.0))
        let shakeWeight = Scenery.ramp(p, 1.8, 2.0) * (1 - Scenery.ramp(p, 3.0, 3.05))
        let window = (t / 0.9).rounded(.down)
        let bursting = Scenery.rand(UInt32(truncatingIfNeeded: Int(window)), 50) > 0.35 && t / 0.9 - window < 0.45
        let bucket = UInt32(truncatingIfNeeded: Int((t / 0.08).rounded(.down)))
        let dx = bursting ? (Scenery.rand(bucket, 51) * 2 - 1) * shakeWeight : 0
        let dy = bursting ? (Scenery.rand(bucket, 52) * 2 - 1) * shakeWeight : 0
        let drip = t / 4 - (t / 4).rounded(.down)
        let sweatY = 40 * Scenery.ramp(drip, 0, 0.35)
        let sweatOpacity = min(Scenery.ramp(drip, 0, 0.05), 1 - Scenery.ramp(drip, 0.3, 0.35))
        let faces = ["face_calm", "face_alert", "face_danger", "face_lifesupport"]

        return ZStack {
            Image("pig_base").resizable()
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Image(faces[i]).resizable().opacity(state.rawValue == i ? 1 : 0)
                }
                Image("sweat").resizable()
                    .offset(y: sweatY)
                    .opacity(state == .alert ? sweatOpacity : 0)
            }
            .animation(.easeInOut(duration: 0.4), value: state)
        }
        .placed(Scenery.pig)
        .offset(x: dx, y: bob + dy)
        .rotationEffect(.degrees(life ? -8 : 0), anchor: .bottom)
        .offset(y: life ? 6 : 0)
        .animation(.spring(response: 0.6, dampingFraction: 0.7), value: life)
    }

    // MARK: Mug steam

    private func steam(t: Double, p: Double) -> some View {
        let rapid = Scenery.ramp(p, 1.7, 2.0)
        return ZStack {
            wisp(t: t, period: 3.2, offset: 0, opacity: 1 - rapid)
            wisp(t: t, period: 0.9, offset: 0, opacity: rapid)
            wisp(t: t, period: 0.9, offset: 0.45, opacity: rapid)
        }
    }

    private func wisp(t: Double, period: Double, offset: Double, opacity: Double) -> some View {
        let x = (t + offset) / period
        let u = x - x.rounded(.down)
        return Image("steam").resizable()
            .placed(Scenery.steam)
            .offset(y: -16 * u)
            .opacity(opacity * sin(Double.pi * u))
    }

    // MARK: Life support props

    private func props(t: Double) -> some View {
        let life = state == .lifeSupport
        return ZStack(alignment: .topLeading) {
            monitor(t: t)
                .placed(Scenery.monitor)
                .offset(x: life ? 0 : 40)
                .opacity(life ? 1 : 0)
            drip(t: t)
                .placed(Scenery.drip)
                .offset(x: life ? 0 : -40)
                .opacity(life ? 1 : 0)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: life)
    }

    private func monitor(t: Double) -> some View {
        let cycle = t.truncatingRemainder(dividingBy: 8)
        let sweep = cycle / 2.5 - (cycle / 2.5).rounded(.down)
        let beating = cycle < 5
        return ZStack(alignment: .topLeading) {
            Image("ecg_monitor").resizable()
            RoundedRectangle(cornerRadius: 3).fill(Color(red: 0.043, green: 0.165, blue: 0.078))
                .frame(width: 81.2, height: 42)
                .offset(x: 8.4, y: 8.4)
            EcgShape(flat: !beating)
                .trim(from: beating ? max(0, sweep - 0.45) : 0, to: beating ? sweep : 1)
                .stroke(Color(red: 0.21, green: 1, blue: 0.48), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 81.2, height: 42)
                .offset(x: 8.4, y: 8.4)
                .opacity(beating || cycle.truncatingRemainder(dividingBy: 0.6) < 0.3 ? 1 : 0.15)
        }
    }

    private func drip(t: Double) -> some View {
        let x = t / 1.2
        let u = x - x.rounded(.down)
        return ZStack(alignment: .topLeading) {
            Image("iv_drip").resizable()
            Circle().fill(Color(red: 0.5, green: 0.82, blue: 1))
                .overlay(Circle().stroke(Color(white: 0.12), lineWidth: 1))
                .frame(width: 6, height: 6)
                .offset(x: 25, y: 52 + 52 * u * u)
                .opacity(1 - Scenery.ramp(u, 0.85, 1))
        }
    }
}

private struct EcgShape: Shape {
    let flat: Bool
    private static let points: [(Double, Double)] = [
        (16, 44), (40, 44), (46, 44), (52, 24), (60, 62), (66, 44),
        (84, 44), (90, 44), (96, 30), (102, 56), (106, 44), (124, 44),
    ]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func map(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + (x - 12) / 116 * rect.width, y: rect.minY + (y - 12) / 60 * rect.height)
        }
        if flat {
            path.move(to: map(16, 44))
            path.addLine(to: map(124, 44))
        } else {
            path.move(to: map(Self.points[0].0, Self.points[0].1))
            for pt in Self.points.dropFirst() { path.addLine(to: map(pt.0, pt.1)) }
        }
        return path
    }
}

#Preview("Calm") { previewColumn(.calm) }
#Preview("Alert") { previewColumn(.alert) }
#Preview("Danger") { previewColumn(.danger) }
#Preview("Life support") { previewColumn(.lifeSupport) }

private func previewColumn(_ state: BudgetState) -> some View {
    ScrollView {
        VStack(spacing: 16) {
            ForEach([0.0, 0.5, 1.0], id: \.self) { i in
                BudgetBurnView(state: state, intensity: i, remainingPerDay: "OMR 12.500")
            }
        }
        .padding()
    }
}
