//
//  BudgetScenery.swift
//  expense
//

import CoreGraphics
import SwiftUI

/// Shared layout, palette and curves.
nonisolated enum Scenery {
    static let room = CGSize(width: 400, height: 300)

    static let pig = CGRect(x: 100, y: 70, width: 200, height: 180)
    static let tableTop = CGRect(x: 292, y: 198, width: 102, height: 8)
    static let mug = CGRect(x: 322, y: 158, width: 40, height: 40)
    static let steam = CGRect(x: 329, y: 122, width: 24, height: 36)
    static let bubble = CGRect(x: 143, y: 26, width: 120, height: 66)
    static let monitor = CGRect(x: 298, y: 34, width: 98, height: 70)
    static let drip = CGRect(x: 20, y: 76, width: 56, height: 154)
    static let floorY: CGFloat = 240
    static let ceiling = CGRect(x: 0, y: 0, width: 400, height: 90)

    static func progress(state: BudgetState, intensity: Double) -> Double {
        Double(state.rawValue) + min(max(intensity, 0), 1)
    }

    static func split(progress p: Double) -> (state: BudgetState, intensity: Double) {
        let clamped = min(max(p, 0), 4)
        let index = min(Int(clamped), 3)
        return (BudgetState(rawValue: index) ?? .calm, clamped - Double(index))
    }

    // MARK: Curves

    static func ramp(_ x: Double, _ from: Double, _ to: Double) -> Double {
        min(max((x - from) / (to - from), 0), 1)
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    /// Piecewise-linear lookup, sorted points.
    static func piece(_ x: Double, _ points: [(Double, Double)]) -> Double {
        guard let first = points.first, let last = points.last else { return 0 }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        var i = 1
        while points[i].0 < x { i += 1 }
        let (x0, y0) = points[i - 1], (x1, y1) = points[i]
        return lerp(y0, y1, (x - x0) / (x1 - x0))
    }

    // MARK: Deterministic noise

    /// Stateless hash in 0..<1.
    static func rand(_ seed: UInt32, _ channel: UInt32 = 0) -> Double {
        var x = seed &* 0x9E37_79B1 ^ (channel &+ 1) &* 0x85EB_CA6B
        x ^= x >> 15
        x = x &* 0x2C1B_3C6D
        x ^= x >> 12
        x = x &* 0x297A_2D39
        x ^= x >> 15
        return Double(x) / 4_294_967_296.0
    }

    // MARK: Flames

    struct Slot: Sendable {
        let x: CGFloat
        let y: CGFloat
        let tall: Bool
        let behindChair: Bool
        let seed: UInt32

        var size: CGSize { tall ? CGSize(width: 26, height: 78) : CGSize(width: 34, height: 54.4) }
        var imageName: String { tall ? "flame_tall" : "flame" }
    }

    static let maxFlames = 14

    /// Ordered by ignition.
    static let slots: [Slot] = {
        let layout: [(CGFloat, CGFloat, Bool, Bool)] = [
            (30, 246, false, false), (372, 248, false, false),
            (68, 262, true, false), (338, 270, true, false),
            (14, 282, false, false), (388, 286, false, false),
            (146, 236, true, true), (292, 236, false, true),
            (178, 252, false, true), (252, 258, true, false),
            (120, 274, false, false), (212, 276, false, false),
            (310, 282, false, false), (226, 246, true, true),
        ]
        return layout.enumerated().map { i, s in
            Slot(x: s.0, y: s.1, tall: s.2, behindChair: s.3, seed: UInt32(i + 1) &* 7919)
        }
    }()

    static func flameCount(progress p: Double) -> Int {
        let (state, i) = split(progress: p)
        switch state {
        case .calm: return 0
        case .alert: return 2
        case .danger: return 5 + Int((i * 3).rounded())
        case .lifeSupport: return 10 + Int((i * 4).rounded())
        }
    }

    /// Scale keys per progress.
    static let flameScaleKeys: [(Double, Double)] = [(0, 0.4), (1, 0.4), (2, 0.6), (3, 1.2), (4, 1.6)]

    static func flameScale(progress p: Double, slot: Slot) -> Double {
        let variance = 0.75 + 0.5 * rand(slot.seed, 40)
        return min(piece(p, flameScaleKeys) * variance, 1.6)
    }

    // MARK: Smoke, embers, overlays

    static let smokeCountKeys: [(Double, Double)] = [(0, 0), (1, 0), (2, 2), (3, 32), (4, 60)]
    static let emberCountKeys: [(Double, Double)] = [(0, 0), (2, 0), (2.15, 10), (3, 20), (3.1, 25), (4, 40)]
    static let ceilingSmokeKeys: [(Double, Double)] = [(0, 0), (2, 0), (3, 0.8), (3.3, 1), (4, 1)]
    static let vignetteKeys: [(Double, Double)] = [(0, 0), (1, 0), (2, 0.15), (3, 0.5), (3.1, 0.6), (4, 0.85)]

    // MARK: Palette

    struct RGB: Sendable {
        var r: Double, g: Double, b: Double
        var color: Color { Color(red: r, green: g, blue: b) }
        func mixed(with o: RGB, _ t: Double) -> RGB {
            RGB(r: Scenery.lerp(r, o.r, t), g: Scenery.lerp(g, o.g, t), b: Scenery.lerp(b, o.b, t))
        }
    }

    private static let orange = RGB(r: 1, g: 0.55, b: 0.2)
    private static let calmWall = RGB(r: 0.96, g: 0.91, b: 0.83)
    private static let calmFloor = RGB(r: 0.85, g: 0.75, b: 0.62)
    private static let wallKeys: [RGB] = [
        calmWall, calmWall.mixed(with: orange, 0.10), calmWall.mixed(with: orange, 0.35),
        RGB(r: 0.30, g: 0.07, b: 0.07), RGB(r: 0.10, g: 0.01, b: 0.02),
    ]
    private static let floorKeys: [RGB] = [
        calmFloor, calmFloor.mixed(with: orange, 0.10), calmFloor.mixed(with: orange, 0.35),
        RGB(r: 0.20, g: 0.04, b: 0.05), RGB(r: 0.05, g: 0.005, b: 0.01),
    ]

    private static func color(_ keys: [RGB], _ p: Double) -> RGB {
        let clamped = min(max(p, 0), 4)
        let i = min(Int(clamped), 3)
        return keys[i].mixed(with: keys[i + 1], clamped - Double(i))
    }

    static func wallColor(progress p: Double) -> Color { color(wallKeys, p).color }
    static func floorColor(progress p: Double) -> Color { color(floorKeys, p).color }
}
