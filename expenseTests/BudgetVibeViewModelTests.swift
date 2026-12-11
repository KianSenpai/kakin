//  BudgetVibeViewModelTests.swift
//  expenseTests

import Foundation
import Testing
@testable import expense

@MainActor
private final class FakeClock {
    var current = Date(timeIntervalSince1970: 1_800_000_000)
    var timeoutFires = false
    var sleeps: [Duration] = []

    func sleep(_ d: Duration) async throws {
        sleeps.append(d)
        if d == BudgetVibeViewModel.timeout, !timeoutFires { try await Task.sleep(for: .seconds(3600)) }
        current.addTimeInterval(Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18)
    }
}

private final class FakeGenerator: VibeRoastGenerating, @unchecked Sendable {
    var calls = 0
    var moods: [CatMood] = []
    var responses: [@Sendable () async -> VibeRoast?] = []

    func generate(mood: CatMood, scope: VibeScope) async -> VibeRoast? {
        let index = calls
        calls += 1
        moods.append(mood)
        if index < responses.count { return await responses[index]() }
        return VibeRoast(text: "roast \(index)", angle: .repeatPlaces)
    }
}

@MainActor
struct BudgetVibeViewModelTests {
    private let scope = VibeScope(id: "overall", periodStart: Date(timeIntervalSince1970: 1_799_000_000), currency: "OMR")

    private func input(_ state: BudgetState = .calm, intensity: Double = 0.2, txs: Int = 10, idle: Int = 0) -> VibeInput {
        VibeInput(scope: scope, state: state, intensity: intensity, transactionCount: txs, daysSinceLastTransaction: idle)
    }

    private func make(_ gen: FakeGenerator, clock: FakeClock, cache: VibeCache = VibeCache()) -> BudgetVibeViewModel {
        BudgetVibeViewModel(
            generator: gen, cache: cache, now: { clock.current },
            sleep: { try await clock.sleep($0) }, nextSeed: { 1 }, hour: { _ in 12 })
    }

    @Test func thinkingLastsAtLeastMinimum() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        let start = clock.current
        vm.appear(input())
        #expect(vm.face == .thinking)
        #expect(vm.isThinking)
        await vm.settle()
        #expect(clock.current.timeIntervalSince(start) >= 0.7)
        #expect(vm.isTyping)
        #expect(vm.face == .mood(.smug))
        #expect(vm.roastText == "roast 0")
    }

    @Test func staleResultIsDiscarded() async {
        let clock = FakeClock(), gen = FakeGenerator()
        gen.responses = [
            { try? await Task.sleep(for: .milliseconds(150)); return VibeRoast(text: "old", angle: nil) },
            { VibeRoast(text: "new", angle: nil) },
        ]
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await Task.yield()
        vm.stateChanged(old: .calm, new: .alert, input: input(.alert))
        await vm.settle()
        #expect(vm.roastText == "new")
        let firstId = 1
        #expect(vm.requestId > firstId)
    }

    @Test func userRegenerateIsGuardedForPointFourSeconds() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        let tapped = clock.current
        vm.regenerate(userInitiated: true)
        await vm.settle()
        #expect(gen.calls == 2)
        clock.current = tapped.addingTimeInterval(0.2)
        vm.regenerate(userInitiated: true)
        await vm.settle()
        #expect(gen.calls == 2)
        clock.current = tapped.addingTimeInterval(0.5)
        vm.regenerate(userInitiated: true)
        await vm.settle()
        #expect(gen.calls == 3)
    }

    @Test func userRegenerateIgnoredWhileThinking() {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        vm.regenerate(userInitiated: true)
        #expect(vm.regenCount == 0)
    }

    @Test func cacheHitSkipsThinkingAndTyping() async {
        let clock = FakeClock(), gen = FakeGenerator(), cache = VibeCache()
        let first = make(gen, clock: clock, cache: cache)
        first.appear(input())
        await first.settle()
        let second = make(gen, clock: clock, cache: cache)
        second.appear(input())
        #expect(second.phase == .shown(text: "roast 0"))
        #expect(second.face == .mood(.smug))
        #expect(gen.calls == 1)
    }

    @Test func newTransactionInvalidatesCache() async {
        let clock = FakeClock(), gen = FakeGenerator(), cache = VibeCache()
        let vm = make(gen, clock: clock, cache: cache)
        vm.appear(input(txs: 10))
        await vm.settle()
        let other = make(gen, clock: clock, cache: cache)
        other.appear(input(txs: 11))
        #expect(other.isThinking)
    }

    @Test func stateChangeRegeneratesOnceAfterDebounce() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        vm.stateChanged(old: .calm, new: .alert, input: input(.alert))
        vm.stateChanged(old: .alert, new: .danger, input: input(.danger))
        await vm.settle()
        #expect(gen.calls == 2)
        #expect(clock.sleeps.contains(.seconds(1)))
    }

    @Test func intensityOnlyChangeNeverRegenerates() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        vm.stateChanged(old: .calm, new: .calm, input: input(intensity: 0.8))
        await vm.settle()
        #expect(gen.calls == 1)
    }

    @Test func dataChangeOnlyMarksStale() async {
        let clock = FakeClock(), gen = FakeGenerator(), cache = VibeCache()
        let vm = make(gen, clock: clock, cache: cache)
        vm.appear(input())
        await vm.settle()
        vm.dataChangedWithoutStateChange(input(txs: 11))
        #expect(gen.calls == 1)
        let again = make(gen, clock: clock, cache: cache)
        again.appear(input(txs: 10))
        #expect(again.isThinking)
    }

    @Test func thirdRegenerationTurnsBored() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        for _ in 0..<3 {
            clock.current.addTimeInterval(1)
            vm.regenerate(userInitiated: true)
            await vm.settle()
        }
        #expect(vm.regenCount == BudgetVibeViewModel.regenLimit)
        #expect(vm.mood == .bored)
        #expect(vm.face == .mood(.bored))
    }

    @Test func timeoutFallsBackToMoodLine() async {
        let clock = FakeClock(), gen = FakeGenerator()
        clock.timeoutFires = true
        gen.responses = [{ try? await Task.sleep(for: .seconds(3600)); return nil }]
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        #expect(vm.roastText == CatMood.smug.preset.fallback)
    }

    @Test func missingRoastUsesMoodFallback() async {
        let clock = FakeClock(), gen = FakeGenerator()
        gen.responses = [{ nil }]
        let vm = make(gen, clock: clock)
        vm.appear(input(.lifeSupport, intensity: 1))
        await vm.settle()
        #expect(vm.roastText == "send help.")
        #expect(vm.mood == .dead)
    }

    @Test func bubbleTapFinishesTyping() async {
        let clock = FakeClock(), gen = FakeGenerator()
        let vm = make(gen, clock: clock)
        vm.appear(input())
        await vm.settle()
        vm.bubbleTapped()
        #expect(vm.phase == .shown(text: "roast 0"))
    }
}
