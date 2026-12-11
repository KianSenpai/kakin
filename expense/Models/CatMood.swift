//  CatMood.swift
//  expense

import Foundation

nonisolated enum CatMood: String, CaseIterable, Sendable {
    case smug, sleepy, bored, suspicious, sassy, shocked, cursed, dead

    static func resolve(
        state: BudgetState,
        intensity: Double,
        localHour: Int,
        daysSinceLastTransaction: Int,
        regenCount: Int
    ) -> CatMood {
        let restless = regenCount >= 3 || daysSinceLastTransaction >= 3
        switch state {
        case .lifeSupport:
            return .dead
        case .danger:
            return intensity < 0.35 ? .shocked : .cursed
        case .alert:
            if restless { return .bored }
            return intensity >= 0.5 ? .sassy : .suspicious
        case .calm:
            if localHour >= 23 || localHour < 6 { return .sleepy }
            return restless ? .bored : .smug
        }
    }
}
