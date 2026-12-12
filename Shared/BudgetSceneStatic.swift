//  BudgetSceneStatic.swift
//  expense

import SwiftUI

extension View {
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

struct BudgetSceneStatic: View {
    let state: BudgetState
    let intensity: Double
    var showPuffs = true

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
            flames(p: p, count: count, isBehind: true)
            cat
            SceneTable()
            Image("mug").resizable().placed(Scenery.mug)
            flames(p: p, count: count, isBehind: false)
            if showPuffs { puffs(p: p, count: count) }
            SceneVignette(progress: p)
            if life { Color.red.opacity(0.09).frame(width: Scenery.room.width, height: Scenery.room.height) }
        }
        .frame(width: Scenery.room.width, height: Scenery.room.height)
        .clipped()
    }

    private var cat: some View {
        let mood = CatMood.resolve(state: state, intensity: intensity, localHour: 12, daysSinceLastTransaction: 0, regenCount: 0)
        let preset = mood.preset
        let life = state == .lifeSupport
        return ZStack {
            Image(preset.image).resizable()
            ForEach(preset.accessories.sorted { $0.zIndex < $1.zIndex }, id: \.self) { accessory in
                Image(accessory.rawValue).resizable()
            }
        }
        .placed(Scenery.cat)
        .rotationEffect(.degrees(life ? -8 : 0), anchor: .bottom)
        .offset(y: life ? 6 : 0)
    }

    private func flames(p: Double, count: Int, isBehind: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<count, id: \.self) { i in
                let slot = Scenery.slots[i]
                if slot.isBehind == isBehind {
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
            BudgetSceneStatic(state: s, intensity: 0.5)
                .scaleEffect(0.4)
                .frame(width: 160, height: 120)
        }
    }
}
