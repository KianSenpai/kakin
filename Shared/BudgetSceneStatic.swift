//
//  BudgetSceneStatic.swift
//  expense
//

import SwiftUI

extension View {
    /// Positions within the room.
    func placed(_ r: CGRect) -> some View {
        frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
    }
}

struct SceneBackground: View {
    let progress: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            Scenery.wallColor(progress: progress)
            Scenery.floorColor(progress: progress)
                .frame(height: Scenery.room.height - Scenery.floorY)
                .frame(maxHeight: .infinity, alignment: .bottom)
            Rectangle()
                .fill(.black.opacity(0.18))
                .frame(height: 3)
                .offset(y: Scenery.floorY - 3)
        }
        .frame(width: Scenery.room.width, height: Scenery.room.height)
    }
}

struct SceneVignette: View {
    let progress: Double

    var body: some View {
        RadialGradient(
            colors: [.clear, .black.opacity(Scenery.piece(progress, Scenery.vignetteKeys))],
            center: .center, startRadius: 110, endRadius: 290
        )
        .frame(width: Scenery.room.width, height: Scenery.room.height)
        .allowsHitTesting(false)
    }
}

struct SceneTable: View {
    var body: some View {
        let top = Scenery.tableTop
        let wood = Color(red: 0.55, green: 0.36, blue: 0.22)
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(wood).placed(top)
            Rectangle().fill(wood.opacity(0.85))
                .placed(CGRect(x: top.minX + 8, y: top.maxY, width: 6, height: Scenery.floorY - top.maxY))
            Rectangle().fill(wood.opacity(0.85))
                .placed(CGRect(x: top.maxX - 14, y: top.maxY, width: 6, height: Scenery.floorY - top.maxY))
        }
    }
}

struct SceneBubble: View {
    let text: String

    var body: some View {
        ZStack {
            // Mirrored so tail faces pig.
            Image("bubble").resizable().scaleEffect(x: -1, y: 1)
            Text(text)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(white: 0.12))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .offset(y: -6)
        }
        .placed(Scenery.bubble)
        .accessibilityHidden(true)
    }
}

/// Frozen composition per state.
struct BudgetSceneStatic: View {
    let state: BudgetState
    let intensity: Double
    var showPuffs = true
    var drawsSweat = false
    var showsBubble = false

    var body: some View {
        let p = Scenery.progress(state: state, intensity: intensity)
        let count = Scenery.flameCount(progress: p)
        let life = state == .lifeSupport

        ZStack(alignment: .topLeading) {
            SceneBackground(progress: p)
            Image("ceiling_smoke").resizable()
                .opacity(Scenery.piece(p, Scenery.ceilingSmokeKeys))
                .placed(Scenery.ceiling)
            if life {
                Image("ecg_monitor").resizable().placed(Scenery.monitor)
                Image("iv_drip").resizable().placed(Scenery.drip)
            }
            flames(p: p, count: count, behindChair: true)
            pig
            SceneTable()
            Image("mug").resizable().placed(Scenery.mug)
            flames(p: p, count: count, behindChair: false)
            if showPuffs { puffs(p: p, count: count) }
            SceneVignette(progress: p)
            if life { Color.red.opacity(0.09).frame(width: Scenery.room.width, height: Scenery.room.height) }
            if showsBubble { SceneBubble(text: state.bubbleText) }
        }
        .frame(width: Scenery.room.width, height: Scenery.room.height)
        .clipped()
    }

    private var pig: some View {
        let faces = ["face_calm", "face_alert", "face_danger", "face_lifesupport"]
        let life = state == .lifeSupport
        return ZStack {
            Image("pig_base").resizable()
            Image(faces[state.rawValue]).resizable()
            if drawsSweat && state == .alert { Image("sweat").resizable() }
        }
        .placed(Scenery.pig)
        .rotationEffect(.degrees(life ? -8 : 0), anchor: .bottom)
        .offset(y: life ? 6 : 0)
    }

    private func flames(p: Double, count: Int, behindChair: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<count, id: \.self) { i in
                let slot = Scenery.slots[i]
                if slot.behindChair == behindChair {
                    let s = Scenery.flameScale(progress: p, slot: slot)
                    let size = CGSize(width: slot.size.width * s, height: slot.size.height * s)
                    Image(slot.imageName).resizable()
                        .placed(CGRect(x: slot.x - size.width / 2, y: slot.y - size.height, width: size.width, height: size.height))
                }
            }
        }
    }

    private func puffs(p: Double, count: Int) -> some View {
        let tone = Scenery.lerp(1, 0.517, Scenery.ramp(p, 1, 4))
        return ZStack(alignment: .topLeading) {
            if state == .alert {
                let n = Int((intensity * 2).rounded())
                ForEach(0..<n, id: \.self) { i in
                    Image("smoke_puff").resizable()
                        .opacity(0.25)
                        .placed(CGRect(x: i == 0 ? 60 : 280, y: i == 0 ? 40 : 52, width: 60, height: 45))
                }
            } else if state != .calm {
                ForEach(0..<count, id: \.self) { i in
                    let slot = Scenery.slots[i]
                    let s = 0.9 + 0.12 * Double(i % 4)
                    Image("smoke_puff").resizable()
                        .opacity(0.4)
                        .placed(CGRect(
                            x: slot.x - 24 * s, y: slot.y - slot.size.height * 1.1 - 36 - 12 * Double(i % 3),
                            width: 48 * s, height: 36 * s
                        ))
                }
            }
        }
        .colorMultiply(Color(white: tone))
    }
}

#Preview("Static") {
    VStack {
        ForEach(BudgetState.allCases, id: \.self) { s in
            BudgetSceneStatic(state: s, intensity: 0.5, drawsSweat: true, showsBubble: true)
                .scaleEffect(0.4)
                .frame(width: 160, height: 120)
        }
    }
}
