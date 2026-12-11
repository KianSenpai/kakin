//  VibeFireView.swift
//  expense

import SwiftUI

// Back layer: flames behind the cat and props. Front: flames, smoke, embers.
struct VibeFireView: View, Animatable {
    enum Layer { case back, front }

    let layer: Layer
    let spec: FireSpec
    let state: BudgetState
    var level: Double
    let paused: Bool
    let animated: Bool
    @Environment(\.colorScheme) private var scheme

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: paused || !animated)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                switch layer {
                case .back: drawFlames(&ctx, size, t, behind: true)
                case .front:
                    drawFlames(&ctx, size, t, behind: false)
                    if animated { drawSmoke(&ctx, size, t); drawEmbers(&ctx, size, t) }
                }
            } symbols: {
                Image("flame").resizable().tag("flame")
                Image("flame_tall").resizable().tag("flameTall")
                Image("smoke_puff").resizable().tag("smoke")
                Image("smoke_puff_dark").resizable().tag("smokeDark")
                Image("ember").resizable().tag("ember")
            }
        }
        .allowsHitTesting(false)
    }

    private func tau(_ x: Double) -> Double { 2 * .pi * x }

    private func drawFlames(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, behind: Bool) {
        guard let normal = ctx.resolveSymbol(id: "flame"), let tall = ctx.resolveSymbol(id: "flameTall") else { return }
        let unit = size.height / 180
        for i in 0..<FireSpec.maxFlames where (i % 2 == 0) == behind {
            let presence = min(max(level - Double(i), 0), 1)
            guard presence > 0.01 else { continue }
            let isTall = i % 4 == 3
            let w = (isTall ? 80.0 : 100.0), h = (isTall ? 240.0 : 160.0)
            let s = spec.flameScale * (behind ? 0.45 : 0.4) * unit * presence
            let x = size.width * (0.12 + 0.76 * VibeHash.unit(i, 1))
            let baseY = size.height * (0.86 + 0.1 * VibeHash.unit(i, 2))
            let period = 0.35 + 0.35 * VibeHash.unit(i, 3)
            let skewPeriod = 0.9 + 0.5 * VibeHash.unit(i, 4)
            let lt = t + VibeHash.unit(i, 5) * 10
            let wobble = 0.5 + 0.5 * sin(tau(lt / period))
            let sy = 1 + 0.12 * wobble + 0.03 * sin(tau(lt * 1.7))
            let sx = 1 - 0.08 * wobble
            let skew = tan(4 * .pi / 180 * sin(tau(lt / skewPeriod)))
            let rot = 3 * .pi / 180 * sin(tau(lt / (skewPeriod * 1.3)) + 0.7)

            var m = CGAffineTransform(scaleX: sx * s, y: sy * s)
            m = m.concatenating(CGAffineTransform(a: 1, b: 0, c: skew, d: 1, tx: 0, ty: 0))
            m = m.concatenating(CGAffineTransform(rotationAngle: rot))
            m = m.concatenating(CGAffineTransform(translationX: x, y: baseY))
            var c = ctx
            c.transform = m.concatenating(ctx.transform)
            c.draw(isTall ? tall : normal, in: CGRect(x: -w / 2, y: -h, width: w, height: h))
        }
    }

    private func drawSmoke(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        guard spec.smoke > 0, let light = ctx.resolveSymbol(id: "smoke"), let dark = ctx.resolveSymbol(id: "smokeDark") else { return }
        let unit = size.height / 180
        let ceiling = FireSpec.smokeOpacity(for: state)
        for i in 0..<spec.smoke {
            let life = 3 + 2 * VibeHash.unit(i, 6)
            let p = ((t / life) + VibeHash.unit(i, 7)).truncatingRemainder(dividingBy: 1)
            let scale = (0.4 + 0.7 * p) * unit
            let x = size.width * (0.2 + 0.6 * VibeHash.unit(i, 8)) + 20 * unit * (VibeHash.unit(i, 9) * 2 - 1) * p
            let y = size.height * 0.4 - (30 + 60 * VibeHash.unit(i, 10)) * unit * p
            var c = ctx
            c.opacity = ceiling * (1 - p) * min(p * 6, 1)
            let rect = CGRect(x: x - 60 * scale, y: y - 45 * scale, width: 120 * scale, height: 90 * scale)
            c.draw(light, in: rect)
            if spec.darkSmoke > 0 {
                c.opacity *= spec.darkSmoke
                c.draw(dark, in: rect)
            }
        }
    }

    private func drawEmbers(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        guard spec.embers > 0, let ember = ctx.resolveSymbol(id: "ember") else { return }
        let unit = size.height / 180
        for i in 0..<spec.embers {
            let life = 1.5 + 1.5 * VibeHash.unit(i, 11)
            let p = ((t / life) + VibeHash.unit(i, 12)).truncatingRemainder(dividingBy: 1)
            let rise = (80 + 120 * VibeHash.unit(i, 13)) * unit * p
            let x = size.width * (0.15 + 0.7 * VibeHash.unit(i, 14)) + 6 * unit * sin(tau(t * 0.8 + VibeHash.unit(i, 15) * 6))
            let s = (1 - p) * unit
            var c = ctx
            c.opacity = 1 - p
            if scheme == .dark { c.blendMode = .plusLighter }
            c.draw(ember, in: CGRect(x: x - 10 * s, y: size.height * 0.8 - rise - 10 * s, width: 20 * s, height: 20 * s))
        }
    }
}
