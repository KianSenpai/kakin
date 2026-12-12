//  CatPreset.swift
//  expense

import Foundation

nonisolated enum CatAccessory: String, CaseIterable, Sendable {
    // Declaration order is the z-order, bottom to top.
    case talk = "acc_talk", bowtie = "acc_bowtie", bandage = "acc_bandage", monocle = "acc_monocle"
    case shades = "acc_shades", nightcap = "acc_nightcap", tophat = "acc_tophat"
    case hardhat = "acc_hardhat", halo = "acc_halo", zzz = "acc_zzz"

    var isHat: Bool { self == .tophat || self == .hardhat || self == .nightcap }
    var zIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

nonisolated struct CatPreset: Sendable {
    let image: String
    let accessories: [CatAccessory]
    let talks: Bool
    let charsPerSecond: Double
    let fallbackKey: String.LocalizationValue

    var fallback: String { String(localized: fallbackKey) }

    static func of(_ mood: CatMood) -> CatPreset { table[mood] ?? table[.smug]! }

    private static let table: [CatMood: CatPreset] = [
        .smug: .init(image: "cat_smug", accessories: [.bowtie, .monocle, .tophat], talks: true, charsPerSecond: 38, fallbackKey: "all good. try not to ruin it."),
        .sleepy: .init(image: "cat_sleepy", accessories: [.bowtie, .nightcap, .zzz], talks: true, charsPerSecond: 18, fallbackKey: "zzz... all good, wake me later."),
        .bored: .init(image: "cat_bored", accessories: [.bowtie], talks: true, charsPerSecond: 26, fallbackKey: "nothing happening. cool."),
        .suspicious: .init(image: "cat_suspicious", accessories: [.bowtie], talks: true, charsPerSecond: 34, fallbackKey: "watch it. i'm watching."),
        .sassy: .init(image: "cat_sassy", accessories: [.bowtie, .shades], talks: true, charsPerSecond: 40, fallbackKey: "that's a lot. noted."),
        .shocked: .init(image: "cat_shocked", accessories: [.bowtie, .hardhat], talks: false, charsPerSecond: 60, fallbackKey: "wait, what happened."),
        .cursed: .init(image: "cat_cursed", accessories: [.bowtie, .hardhat], talks: false, charsPerSecond: 30, fallbackKey: "this is fine."),
        .dead: .init(image: "cat_dead", accessories: [.bowtie, .bandage, .halo], talks: false, charsPerSecond: 22, fallbackKey: "send help."),
    ]

    static let thinkingImage = "cat_thinking"

    // Thinking keeps the mood's accessories except shades and zzz.
    static func thinkingAccessories(for mood: CatMood) -> [CatAccessory] {
        of(mood).accessories.filter { $0 != .shades && $0 != .zzz }
    }
}

nonisolated extension CatMood {
    var preset: CatPreset { CatPreset.of(self) }
}
