//  LiveVibeRoastGenerator.swift
//  expense

import Foundation

nonisolated struct LiveVibeRoastGenerator: VibeRoastGenerating {
    // Snapshot read on the main actor at call time.
    let entries: @MainActor @Sendable () -> [RoastEntry]
    let situation: @MainActor @Sendable () -> VibeSituation?

    func generate(mood: CatMood, scope: VibeScope) async -> VibeRoast? {
        let all = await entries()
        let current = await situation()
        let candidates = RoastFactBuilder.candidates(entries: all, currency: scope.currency)
            + (current.map { RoastFactBuilder.situation($0, currency: scope.currency) } ?? [])
        guard let facts = RoastPicker.pick(from: candidates, recent: RoastHistory.recent()) else { return nil }
        let universe = Set(all.compactMap(\.seller) + all.compactMap(\.category) + Calendar.current.weekdaySymbols)
        let result = await RoastWriter.roast(for: facts, universe: universe, currency: scope.currency, mood: mood)
        guard !Task.isCancelled else { return nil }
        RoastHistory.record(result.angle)
        return VibeRoast(text: result.text, angle: result.angle)
    }
}

nonisolated struct StaticVibeGenerator: VibeRoastGenerating {
    var text: String?

    func generate(mood: CatMood, scope: VibeScope) async -> VibeRoast? {
        text.map { VibeRoast(text: $0, angle: nil) }
    }
}
