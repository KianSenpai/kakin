//
//  CardArt.swift
//  expense
//

import CoreMotion
import SwiftUI

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Stable across launches.
    static func seed(for text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return hash
    }
}

/// Shared tilt; runs only while shown.
@MainActor
final class TiltSource {
    static let shared = TiltSource()

    private(set) var x: Double = 0
    private(set) var y: Double = 0
    private(set) var isLive = false
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let g = motion?.gravity else { return }
            isLive = true
            x += (max(-1, min(1, g.x * 1.6)) - x) * 0.12
            y += (max(-1, min(1, (g.y + 0.6) * 1.6)) - y) * 0.12
        }
    }

    func stop() {
        users = max(0, users - 1)
        if users == 0 { manager.stopDeviceMotionUpdates(); isLive = false }
    }
}

struct CardArt: View {
    var seed: UInt64 = 0

    private struct Facet {
        let points: [CGPoint]
        let shade: Double
        let holo: Bool
        let phase: Double
        let strength: Double
        let tone: Double
    }

    @Environment(\.colorScheme) private var scheme
    private let facets: [Facet]

    init(seed: UInt64 = 0) {
        self.seed = seed
        var rng = SeededGenerator(seed: seed)
        let cols = 4, rows = 3
        var grid: [[CGPoint]] = []
        for r in 0...rows {
            var row: [CGPoint] = []
            for c in 0...cols {
                var x = Double(c) / Double(cols), y = Double(r) / Double(rows)
                if c > 0 && c < cols { x += Double.random(in: -0.1...0.1, using: &rng) }
                if r > 0 && r < rows { y += Double.random(in: -0.15...0.15, using: &rng) }
                row.append(CGPoint(x: x, y: y))
            }
            grid.append(row)
        }
        var made: [Facet] = []
        for r in 0..<rows {
            for c in 0..<cols {
                let tl = grid[r][c], tr = grid[r][c + 1], bl = grid[r + 1][c], br = grid[r + 1][c + 1]
                let tris = Bool.random(using: &rng) ? [[tl, tr, br], [tl, br, bl]] : [[tl, tr, bl], [tr, br, bl]]
                for pts in tris {
                    made.append(Facet(
                        points: pts,
                        shade: Double.random(in: 0.09...0.22, using: &rng),
                        holo: Double.random(in: 0...1, using: &rng) < 0.62,
                        phase: Double.random(in: 0...1, using: &rng),
                        strength: Double.random(in: 0.45...1, using: &rng),
                        tone: Double.random(in: 0...1, using: &rng)
                    ))
                }
            }
        }
        facets = made
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let live = TiltSource.shared.isLive
            // Idle drift without sensors.
            let tx = live ? TiltSource.shared.x : sin(t * 0.55) * 0.8
            let ty = live ? TiltSource.shared.y : cos(t * 0.42) * 0.5
            Canvas { context, size in
                draw(&context, size: size, tx: tx, ty: ty, light: scheme == .light)
            }
        }
        .onAppear { TiltSource.shared.start() }
        .onDisappear { TiltSource.shared.stop() }
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, tx: Double, ty: Double, light: Bool) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: light ? 0.94 : 0.04)))

        for facet in facets {
            var path = Path()
            let pts = facet.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            path.move(to: pts[0]); path.addLine(to: pts[1]); path.addLine(to: pts[2]); path.closeSubpath()
            let center = CGPoint(x: (pts[0].x + pts[1].x + pts[2].x) / 3, y: (pts[0].y + pts[1].y + pts[2].y) / 3)

            let lit = 0.5 + 0.5 * sin((center.x / size.width * 2.2 + tx * 1.4 + facet.phase * 3) * .pi)
            let bounds = path.boundingRect

            // Plain facets: near-black, or white.
            let plain = light ? 0.86 + facet.tone * 0.11 : 0.025 + facet.tone * 0.075
            let face = facet.holo ? facet.shade + lit * 0.035 : plain + lit * (light ? -0.02 : 0.015)
            let tint: Double = light ? 0.05 : 0.3

            // Soft shadows onto neighbours.
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(light ? 0.22 : 0.55), radius: 9, x: 2, y: 5))
                layer.fill(path, with: .color(Color(white: facet.holo && light ? 0.9 : face)))
            }

            context.drawLayer { layer in
                layer.clip(to: path)
                layer.fill(path, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.07 + 0.06 * lit), .black.opacity(tint)]),
                    startPoint: CGPoint(x: bounds.minX, y: bounds.minY),
                    endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY)))
            }

            if facet.holo {
                // Hue follows tilt smoothly.
                let base = facet.phase + tx * 0.5 + ty * 0.35 + center.x / size.width * 0.35
                let span = size.width * 1.1
                let origin = CGPoint(x: center.x - span / 2 + tx * 50, y: center.y - span * 0.3 + ty * 40)
                let stops = (0...8).map { i -> Gradient.Stop in
                    let h = (base + Double(i) * 0.06).truncatingRemainder(dividingBy: 1)
                    return .init(color: Color(hue: h < 0 ? h + 1 : h, saturation: 0.8, brightness: 1), location: Double(i) / 8)
                }
                context.drawLayer { layer in
                    layer.clip(to: path)
                    layer.opacity = (light ? 0.3 + 0.45 * lit : 0.16 + 0.4 * lit) * facet.strength
                    layer.blendMode = light ? .normal : .plusLighter
                    layer.fill(path, with: .linearGradient(
                        Gradient(stops: stops),
                        startPoint: origin,
                        endPoint: CGPoint(x: origin.x + span, y: origin.y + span * 0.6)))
                }
            }
            context.stroke(path, with: .color(.white.opacity(0.06 + 0.06 * lit)), lineWidth: 0.5)
        }

        let sweepX = size.width * (0.5 + tx * 0.6)
        let sweep = Gradient(colors: [.clear, .white.opacity(0.07), .clear])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            sweep,
            startPoint: CGPoint(x: sweepX - size.width * 0.35, y: 0),
            endPoint: CGPoint(x: sweepX + size.width * 0.35, y: size.height)))
    }
}

struct NetworkMark: View {
    let network: CardNetwork

    /// Sized by width, not height.
    private var isWide: Bool { network == .visa || network == .amex || network == .discover }

    var body: some View {
        if let asset = network.logoAsset {
            Group {
                if isWide {
                    Image(asset)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 58, height: 58)
                        .frame(height: 22)
                } else {
                    Image(asset)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 32)
                }
            }
            .foregroundStyle(.primary)
            .accessibilityLabel(network.name)
        } else {
            Text(network.wordmark)
                .font(.system(size: 20, weight: .heavy).italic())
                .foregroundStyle(.primary)
                .accessibilityLabel(network.name)
        }
    }
}
