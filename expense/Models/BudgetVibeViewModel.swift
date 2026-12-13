//  BudgetVibeViewModel.swift
//  expense

import Foundation
import Observation

nonisolated struct VibeScope: Hashable, Sendable {
    var id: String
    var periodStart: Date
    var currency: String
}

nonisolated struct VibeInput: Equatable, Sendable {
    var scope: VibeScope
    var state: BudgetState
    var intensity: Double
    var transactionCount: Int
    var daysSinceLastTransaction: Int
}

nonisolated struct VibeRoast: Sendable, Equatable {
    var text: String
    var angle: RoastAngle?
}

nonisolated protocol VibeRoastGenerating: Sendable {
    // nil means nothing to say or blocked; the caller shows the mood fallback.
    func generate(mood: CatMood, scope: VibeScope) async -> VibeRoast?
}

nonisolated struct VibeCacheEntry: Sendable, Equatable {
    var text: String
    var mood: CatMood
    var angle: RoastAngle?
    var timestamp: Date
    var transactionCount: Int
}

// Key: scope, period start, currency, budget state.
final class VibeCache {
    private struct Key: Hashable { var scope: VibeScope; var state: BudgetState }
    private var store: [Key: VibeCacheEntry] = [:]

    func entry(for scope: VibeScope, state: BudgetState, transactionCount: Int, now: Date, calendar: Calendar = .current) -> VibeCacheEntry? {
        guard let hit = store[Key(scope: scope, state: state)],
              hit.transactionCount == transactionCount,
              calendar.isDate(hit.timestamp, inSameDayAs: now) else { return nil }
        return hit
    }

    func save(_ entry: VibeCacheEntry, scope: VibeScope, state: BudgetState) {
        store[Key(scope: scope, state: state)] = entry
    }

    func invalidate(scope: VibeScope) {
        store = store.filter { $0.key.scope != scope }
    }
}

@MainActor @Observable
final class BudgetVibeViewModel {
    enum Phase: Equatable {
        case idle
        case thinking(requestId: Int)
        case typing(text: String, startedAt: Date)
        case shown(text: String)
    }

    enum Face: Equatable {
        case mood(CatMood)
        case thinking
    }

    static let minThinking: Duration = .milliseconds(700)
    static let timeout: Duration = .seconds(20)
    static let tapGuard: TimeInterval = 0.4
    static let stateDebounce: Duration = .seconds(1)
    static let regenLimit = 3

    private(set) var phase: Phase = .idle
    private(set) var face: Face = .mood(.smug)
    private(set) var mood: CatMood = .smug
    private(set) var regenCount = 0
    private(set) var roastText = ""
    private(set) var lastGeneratedAt: Date?
    private(set) var typingSeed: UInt64 = 0
    private(set) var requestId = 0

    private(set) var input: VibeInput?
    private let generator: VibeRoastGenerating
    private let cache: VibeCache
    private let now: () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private let nextSeed: () -> UInt64
    private let hour: (Date) -> Int
    private let meow: () -> Void
    private var task: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var lastRegenerate: Date?
    private var generationScope: VibeScope?

    init(
        generator: VibeRoastGenerating,
        cache: VibeCache = VibeCache(),
        now: @escaping () -> Date = { .now },
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        nextSeed: @escaping () -> UInt64 = { .random(in: .min ... .max) },
        hour: @escaping (Date) -> Int = { Calendar.current.component(.hour, from: $0) },
        meow: @escaping () -> Void = { MeowPlayer.play() }
    ) {
        self.generator = generator
        self.cache = cache
        self.now = now
        self.sleep = sleep
        self.nextSeed = nextSeed
        self.hour = hour
        self.meow = meow
    }

    var isThinking: Bool { if case .thinking = phase { true } else { false } }
    var isTyping: Bool { if case .typing = phase { true } else { false } }

    private func resolve(_ input: VibeInput) -> CatMood {
        CatMood.resolve(
            state: input.state, intensity: input.intensity, localHour: hour(now()),
            daysSinceLastTransaction: input.daysSinceLastTransaction, regenCount: regenCount)
    }

    // MARK: Events

    func appear(_ input: VibeInput) {
        self.input = input
        if let hit = cache.entry(for: input.scope, state: input.state, transactionCount: input.transactionCount, now: now()) {
            mood = hit.mood
            face = .mood(hit.mood)
            roastText = hit.text
            lastGeneratedAt = hit.timestamp
            phase = .shown(text: hit.text)
            return
        }
        mood = resolve(input)
        face = .mood(mood)
        startGeneration()
    }

    func regenerate(userInitiated: Bool) {
        guard input != nil else { return }
        let t = now()
        if userInitiated {
            if isThinking { return }
            if let last = lastRegenerate, t.timeIntervalSince(last) < Self.tapGuard { return }
            lastRegenerate = t
            regenCount += 1
        }
        startGeneration()
    }

    func stateChanged(old: BudgetState, new: BudgetState, input updated: VibeInput) {
        input = updated
        guard old != new else { return }
        debounce?.cancel()
        debounce = Task { [weak self, sleep] in
            try? await sleep(Self.stateDebounce)
            guard !Task.isCancelled, let self else { return }
            self.startGeneration()
        }
    }

    // Budget edits always refresh the roast, even if the state is unchanged.
    func budgetChanged(input updated: VibeInput) {
        input = updated
        debounce?.cancel()
        debounce = Task { [weak self, sleep] in
            try? await sleep(Self.stateDebounce)
            guard !Task.isCancelled, let self else { return }
            self.startGeneration()
        }
    }

    // Marks the cache stale; never regenerates.
    func dataChangedWithoutStateChange(_ updated: VibeInput) {
        input = updated
        cache.invalidate(scope: updated.scope)
    }

    func typingFinished() {
        if case .typing(let text, _) = phase { phase = .shown(text: text) }
    }

    func bubbleTapped() { typingFinished() }

    // MARK: Generation

    private func startGeneration() {
        guard let input else { return }
        task?.cancel()
        requestId += 1
        let id = requestId
        phase = .thinking(requestId: id)
        face = .thinking
        let requestMood = resolve(input)
        let started = now()
        task = Task { [weak self] in
            guard let self else { return }
            let roast = await self.race(mood: requestMood, scope: input.scope)
            let elapsed = Duration.seconds(self.now().timeIntervalSince(started))
            if elapsed < Self.minThinking { try? await self.sleep(Self.minThinking - elapsed) }
            self.finish(id: id, roast: roast, input: input)
        }
    }

    private func race(mood: CatMood, scope: VibeScope) async -> VibeRoast? {
        let generator = generator, sleep = sleep
        return await withTaskGroup(of: VibeRoast?.self) { group in
            group.addTask { await generator.generate(mood: mood, scope: scope) }
            group.addTask {
                try? await sleep(Self.timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private func finish(id: Int, roast: VibeRoast?, input: VibeInput) {
        guard id == requestId, !Task.isCancelled else { return }
        let resolved = resolve(self.input ?? input)
        let text = roast?.text ?? resolved.preset.fallback
        mood = resolved
        face = .mood(resolved)
        roastText = text
        lastGeneratedAt = now()
        typingSeed = nextSeed()
        phase = .typing(text: text, startedAt: now())
        meow()
        cache.save(
            VibeCacheEntry(text: text, mood: resolved, angle: roast?.angle, timestamp: now(), transactionCount: input.transactionCount),
            scope: input.scope, state: input.state)
    }

    // Awaits pending debounce and generation (for tests).
    func settle() async {
        await debounce?.value
        await task?.value
    }

    func cancel() {
        task?.cancel()
        debounce?.cancel()
    }
}
