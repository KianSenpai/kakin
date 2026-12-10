//
//  EmberEmitter.swift
//  expense
//

import SwiftUI

/// Stateless embers, additive blended.
final class EmberEmitter {
    static let capacity = 40
    private var image: GraphicsContext.ResolvedImage?

    func draw(into ctx: inout GraphicsContext, t: Double, progress p: Double, flames: FlameField, cap: Int) {
        let count = min(Scenery.piece(p, Scenery.emberCountKeys), Double(min(cap, Self.capacity)))
        let emitters = flames.emitterCount
        guard count > 0.01, emitters > 0 else { return }
        if image == nil { image = ctx.resolve(Image("ember")) }
        guard let image else { return }
        let tau = 2 * Double.pi

        ctx.drawLayer { layer in
            layer.blendMode = .plusLighter
            for k in 0..<Int(count.rounded(.up)) {
                let id = UInt32(k) &+ 1000
                let life = 1.4 + 1.2 * Scenery.rand(id, 0)
                let x = t / life + Scenery.rand(id, 1)
                let cycle = x.rounded(.down)
                let u = x - cycle
                let cs = id &* 2_654_435_761 &+ UInt32(truncatingIfNeeded: Int(cycle))

                let e = flames.emitters[min(Int(Scenery.rand(cs, 2) * Double(emitters)), emitters - 1)]
                let rise = 80 + 120 * Scenery.rand(cs, 3)
                let wobble = 8 * sin(tau * u * 1.5 + tau * Scenery.rand(cs, 4))
                let px = flames.topX[e] + (Scenery.rand(cs, 5) - 0.5) * 16 + wobble
                let py = flames.topY[e] + 12 - rise * u
                let size = 9 * (1 - u) * (0.7 + 0.6 * Scenery.rand(cs, 6))
                let active = min(max(count - Double(k), 0), 1)

                layer.opacity = (1 - u) * active
                layer.draw(image, in: CGRect(x: px - size / 2, y: py - size / 2, width: size, height: size))
            }
        }
    }
}
