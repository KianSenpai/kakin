//  CatStackView.swift
//  expense

import SwiftUI

nonisolated struct CatIdle: Equatable {
    var dx = 0.0, dy = 0.0, rotation = 0.0, scaleY = 1.0

    static func at(_ t: Double, mood: CatMood, thinking: Bool) -> CatIdle {
        let tau = 2 * Double.pi
        if thinking { return CatIdle(rotation: -4 + 1.5 * sin(tau * t / 1.2)) }
        switch mood {
        case .smug: return CatIdle(dy: 2 * sin(tau * t / 3.5))
        case .sleepy: return CatIdle(scaleY: 1.01 + 0.01 * sin(tau * t / 4.5 - .pi / 2))
        case .bored:
            let p = t.truncatingRemainder(dividingBy: 8)
            let tilt: Double = p < 2 ? p / 2 : p < 5 ? 1 : p < 7 ? (7 - p) / 2 : 0
            return CatIdle(rotation: 3 * tilt)
        case .suspicious: return CatIdle(dy: 1.5 * sin(tau * t / 3))
        case .sassy: return CatIdle(dy: 2 * sin(tau * t / 3))
        case .shocked: return CatIdle(dx: 0.5 * sin(tau * 14 * t))
        case .cursed:
            let burst = t.truncatingRemainder(dividingBy: 2) < 0.6
            let step = Int(t / 0.08)
            return CatIdle(dx: burst ? (VibeHash.unit(step, 20) * 2 - 1) : 0, dy: burst ? (VibeHash.unit(step, 21) * 2 - 1) * 0.5 : 0)
        case .dead: return CatIdle(dy: 6, rotation: -8)
        }
    }
}

struct CatStackView: View {
    let mood: CatMood
    let thinking: Bool
    var talking = false
    var animated = true

    @State private var jolt = false

    private var preset: CatPreset { mood.preset }
    private var image: String { thinking ? CatPreset.thinkingImage : preset.image }
    private var accessories: [CatAccessory] {
        (thinking ? CatPreset.thinkingAccessories(for: mood) : preset.accessories).sorted { $0.zIndex < $1.zIndex }
    }
    private var showsTalk: Bool { talking && preset.talks && !thinking }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !animated)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 0
            let idle = animated ? CatIdle.at(t, mood: mood, thinking: thinking) : CatIdle()
            let bounce = (animated && talking && !preset.talks && !thinking) ? -1.0 : 0
            ZStack {
                Image(image).resizable().id(image).transition(.opacity)
                if showsTalk { Image(CatAccessory.talk.rawValue).resizable() }
                ForEach(Array(accessories.enumerated()), id: \.element) { index, accessory in
                    Image(accessory.rawValue).resizable()
                        .offset(y: accessory == .zzz && animated ? -6 * (t / 2.4).truncatingRemainder(dividingBy: 1) : 0)
                        .transition(
                            .asymmetric(
                                insertion: .offset(y: accessory.isHat ? -12 : 0).combined(with: .opacity).animation(.snappy.delay(0.05 * Double(index))),
                                removal: .opacity.animation(.easeOut(duration: 0.2))))
                }
            }
            .scaleEffect(jolt ? 1.06 : 1)
            .scaleEffect(y: idle.scaleY, anchor: .bottom)
            .rotationEffect(.degrees(idle.rotation), anchor: .bottom)
            .offset(x: idle.dx, y: idle.dy + bounce)
        }
        .aspectRatio(200.0 / 180.0, contentMode: .fit)
        .animation(.easeInOut(duration: 0.2), value: image)
        .animation(.snappy, value: accessories)
        .onChange(of: mood) { _, new in
            guard animated, new == .shocked else { return }
            withAnimation(.snappy) { jolt = true } completion: { withAnimation(.snappy) { jolt = false } }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Moods") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))]) {
            ForEach(CatMood.allCases, id: \.self) { mood in
                VStack { CatStackView(mood: mood, thinking: false, talking: true); Text(mood.rawValue).font(.caption) }
            }
            VStack { CatStackView(mood: .smug, thinking: true); Text("thinking").font(.caption) }
        }
        .padding()
    }
}
