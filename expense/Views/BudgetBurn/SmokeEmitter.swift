//
//  SmokeEmitter.swift
//  expense
//

import SwiftUI

/// Stateless smoke particles.
final class SmokeEmitter {
    static let capacity = 60
    private var image: GraphicsContext.ResolvedImage?

    func draw(into ctx: inout GraphicsContext, t: Double, progress p: Double, flames: FlameField, cap: Int) {
        let count = min(Scenery.piece(p, Scenery.smokeCountKeys), Double(min(cap, Self.capacity)))
        guard count > 0.01 else { return }
        if image == nil { image = ctx.resolve(Image("smoke_puff")) }
        guard let image else { return }

        // Alert smoke hugs ceiling.
        let ceilingMode = 1 - Scenery.ramp(p, 2.0, 2.6)
        let maxOpacity = Scenery.lerp(0.5, 0.25, ceilingMode)
        let tone = Scenery.lerp(1, 0.517, Scenery.ramp(p, 1, 4))
        let tau = 2 * Double.pi
        let emitters = flames.emitterCount

        ctx.drawLayer { layer in
            layer.addFilter(.colorMultiply(Color(white: tone)))
            for k in 0..<Int(count.rounded(.up)) {
                let id = UInt32(k)
                let life = 3 + 2 * Scenery.rand(id, 0)
                let x = t / life + Scenery.rand(id, 1)
                let cycle = x.rounded(.down)
                let u = x - cycle
                let cs = id &* 2_654_435_761 &+ UInt32(truncatingIfNeeded: Int(cycle))

                var ox = 200.0, oy = 120.0
                if emitters > 0 {
                    let e = flames.emitters[min(Int(Scenery.rand(cs, 2) * Double(emitters)), emitters - 1)]
                    ox = flames.topX[e] + (Scenery.rand(cs, 3) - 0.5) * 10
                    oy = flames.topY[e]
                }
                ox = Scenery.lerp(ox, 40 + 320 * Scenery.rand(cs, 4), ceilingMode)
                oy = Scenery.lerp(oy, 60 + 30 * Scenery.rand(cs, 5), ceilingMode)

                let rise = 40 + 50 * Scenery.rand(cs, 6)
                let px = ox + 20 * sin(tau * u * (0.6 + 0.6 * Scenery.rand(cs, 7)) + tau * Scenery.rand(cs, 8))
                let py = oy - rise * u
                let size = Scenery.lerp(0.6, 1.8, u)
                let rot = (Scenery.rand(cs, 9) - 0.5) * 0.8 + u * 0.4
                let active = min(max(count - Double(k), 0), 1)
                let fade = (1 - u) * (1 - u) * min(1, u / 0.1)

                layer.opacity = maxOpacity * fade * active
                layer.transform = CGAffineTransform(translationX: px, y: py).rotated(by: rot).scaledBy(x: size, y: size)
                layer.draw(image, in: CGRect(x: -24, y: -18, width: 48, height: 36))
            }
        }
    }
}
