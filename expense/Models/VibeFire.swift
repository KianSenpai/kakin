//  VibeFire.swift
//  expense

import Foundation

nonisolated struct FireSpec: Equatable, Sendable {
    var flames: Int
    var flameScale: Double
    var embers: Int
    var smoke: Int
    var darkSmoke: Double
    var props: Bool

    static let none = FireSpec(flames: 0, flameScale: 0, embers: 0, smoke: 0, darkSmoke: 0, props: false)

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    private static func count(_ a: Double, _ b: Double, _ t: Double) -> Int { Int(lerp(a, b, t).rounded()) }

    static func make(state: BudgetState, intensity: Double, lowPower: Bool = false) -> FireSpec {
        let i = min(max(intensity, 0), 1)
        var spec: FireSpec
        switch state {
        case .calm:
            spec = .none
        case .alert:
            spec = FireSpec(flames: count(2, 3, i), flameScale: lerp(0.4, 0.6, i), embers: 0, smoke: count(0, 2, i), darkSmoke: 0, props: false)
        case .danger:
            spec = FireSpec(flames: count(5, 8, i), flameScale: lerp(0.6, 1.2, i), embers: count(8, 16, i), smoke: count(8, 12, i), darkSmoke: i * 0.5, props: false)
        case .lifeSupport:
            spec = FireSpec(flames: count(10, 14, i), flameScale: lerp(1.2, 1.5, i), embers: count(16, 24, i), smoke: count(20, 30, i), darkSmoke: 0.5 + i * 0.5, props: true)
        }
        if lowPower {
            spec.flames = (spec.flames + 1) / 2
            spec.embers /= 2
            spec.smoke /= 2
        }
        spec.flames = min(spec.flames, maxFlames)
        spec.embers = min(spec.embers, maxEmbers)
        spec.smoke = min(spec.smoke, maxSmoke)
        return spec
    }

    static let maxFlames = 14
    static let maxSmoke = 16
    static let maxEmbers = 30

    // Smoke opacity ceiling per state.
    static func smokeOpacity(for state: BudgetState) -> Double { state == .alert ? 0.25 : 0.4 }
}

nonisolated enum VibeHash {
    // Deterministic 0...1 value per (index, channel).
    static func unit(_ i: Int, _ channel: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 0x9E37_79B1 &+ channel &* 0x85EB_CA77) &+ 0x9E37_79B9_7F4A_7C15
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((x ^ (x >> 31)) >> 11) / Double(1 << 53)
    }
}
