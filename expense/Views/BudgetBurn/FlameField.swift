//
//  FlameField.swift
//  expense
//

import SwiftUI

/// Fixed flame pool, allocated once.
final class FlameField {
    private let n = Scenery.maxFlames
    private var from: [Double]
    private var to: [Double]
    private var start: [Double]
    private var count = 0
    private var lastTime = -Double.infinity
    private var lastProgress = -1.0

    private(set) var topX: [Double]
    private(set) var topY: [Double]
    private var scale: [Double]
    /// Burning flames.
    private(set) var emitters: [Int]
    private(set) var emitterCount = 0

    // Outer, mid, core per kind.
    private var images = [GraphicsContext.ResolvedImage?](repeating: nil, count: 6)

    private static let layerScale = [1.0, 0.9, 0.8]
    private static let layerPhase = [0.0, 0.1, 0.2]
    private static let names = ["flame_outer", "flame_mid", "flame_core", "flame_tall_outer", "flame_tall_mid", "flame_tall_core"]

    private static let stagger = 0.05
    private static let response = 0.5
    private static let damping = 0.6

    init() {
        let zeros = [Double](repeating: 0, count: Scenery.maxFlames)
        from = zeros
        to = zeros
        start = [Double](repeating: -1000, count: Scenery.maxFlames)
        topX = zeros
        topY = zeros
        scale = zeros
        emitters = [Int](repeating: 0, count: Scenery.maxFlames)
    }

    /// Underdamped spring step response.
    private static func spring(from a: Double, to b: Double, t: Double) -> Double {
        let wn = 2 * Double.pi / response
        let wd = wn * (1 - damping * damping).squareRoot()
        let decay = exp(-damping * wn * t)
        let k = decay * (cos(wd * t) + damping * wn / wd * sin(wd * t))
        return b + (a - b) * k
    }

    private func presence(_ i: Int, _ t: Double) -> Double {
        let e = t - start[i]
        if e <= 0 { return from[i] }
        return max(0, Self.spring(from: from[i], to: to[i], t: e))
    }

    /// Call before drawing.
    func update(t: Double, progress p: Double) {
        guard t != lastTime || p != lastProgress else { return }
        lastTime = t
        lastProgress = p

        let target = Scenery.flameCount(progress: p)
        if target != count {
            let growing = target > count
            for i in 0..<n {
                let want: Double = i < target ? 1 : 0
                guard want != to[i] else { continue }
                from[i] = presence(i, t)
                to[i] = want
                let rank = growing ? i - count : count - 1 - i
                start[i] = t + Self.stagger * Double(rank)
            }
            count = target
        }

        emitterCount = 0
        for i in 0..<n {
            let m = presence(i, t)
            let slot = Scenery.slots[i]
            let s = Scenery.flameScale(progress: p, slot: slot) * m
            scale[i] = s
            topX[i] = Double(slot.x)
            topY[i] = Double(slot.y) - Double(slot.size.height) * s * 0.9
            if to[i] == 1, m > 0.35 {
                emitters[emitterCount] = i
                emitterCount += 1
            }
        }
    }

    func draw(into ctx: inout GraphicsContext, t: Double, behindChair: Bool) {
        if images[0] == nil {
            for k in 0..<6 { images[k] = ctx.resolve(Image(Self.names[k])) }
        }
        let base = ctx.transform
        defer { ctx.transform = base; ctx.opacity = 1; ctx.blendMode = .normal }

        for i in 0..<n {
            let slot = Scenery.slots[i]
            let s = scale[i]
            guard slot.behindChair == behindChair, s > 0.002 else { continue }
            let seed = slot.seed
            let periodY = Scenery.lerp(0.35, 0.7, Scenery.rand(seed, 1))
            let periodSkew = Scenery.lerp(0.9, 1.4, Scenery.rand(seed, 2))
            let periodRot = periodSkew * 1.3
            let tau = 2 * Double.pi
            let w = Double(slot.size.width), h = Double(slot.size.height)

            for layer in 0..<3 {
                guard let image = images[(slot.tall ? 3 : 0) + layer] else { continue }
                let lt = t + Self.layerPhase[layer] + Scenery.rand(seed, 3) * 10
                let wobble = 0.5 + 0.5 * sin(tau * lt / periodY)
                let noise = 0.03 * sin(tau * lt * 1.7 + 1.3) + 0.02 * sin(tau * lt * 3.1 + 0.4)
                let sy = 1 + 0.12 * wobble + noise
                let sx = 1 - 0.08 * wobble
                let skew = tan(4 * Double.pi / 180 * sin(tau * lt / periodSkew))
                let rot = 3 * Double.pi / 180 * sin(tau * lt / periodRot + 0.7)
                let k = s * Self.layerScale[layer]

                // Pivot: bottom centre.
                var m = CGAffineTransform(scaleX: sx * k, y: sy * k)
                m = m.concatenating(CGAffineTransform(a: 1, b: 0, c: skew, d: 1, tx: 0, ty: 0))
                m = m.concatenating(CGAffineTransform(rotationAngle: rot))
                m = m.concatenating(CGAffineTransform(translationX: slot.x, y: slot.y))
                ctx.transform = m.concatenating(base)

                let rect = CGRect(x: -w / 2, y: -h, width: w, height: h)
                ctx.draw(image, in: rect)

                if layer == 2 {
                    ctx.blendMode = .plusLighter
                    ctx.opacity = 0.3 * (0.5 + 0.5 * sin(tau * lt / 0.5))
                    ctx.draw(image, in: rect)
                    ctx.blendMode = .normal
                    ctx.opacity = 1
                }
            }
        }
    }
}
