//  TypingSchedule.swift
//  expense

import Foundation

nonisolated enum TypingSchedule {
    static let firstDelay: TimeInterval = 0.12

    // Reveal time of each grapheme, in seconds from start.
    static func make(text: String, cps: Double, seed: UInt64, sleepy: Bool = false) -> [TimeInterval] {
        let chars = Array(text)
        guard !chars.isEmpty, cps > 0 else { return [] }
        var rng = SplitMix(seed: seed)
        let base = 1 / cps
        var times: [TimeInterval] = []
        var t = firstDelay
        for (i, ch) in chars.enumerated() {
            if i > 0 { t += base * (1 + (rng.unit() * 2 - 1) * 0.25) }
            times.append(t)
            t += pause(after: i, in: chars, sleepy: sleepy)
        }
        return times
    }

    private static func pause(after i: Int, in chars: [Character], sleepy: Bool) -> TimeInterval {
        let ch = chars[i]
        let next = i + 1 < chars.count ? chars[i + 1] : nil
        switch ch {
        case ".":
            if next == "." { return 0 }
            if i >= 1, chars[i - 1] == "." { return 0.45 }
            if i >= 1, chars[i - 1].isNumber, next?.isNumber == true { return 0 }
            return 0.28 * (sleepy ? 1.5 : 1)
        case "?": return 0.28 * (sleepy ? 1.5 : 1)
        case ",": return 0.14
        default: return 0
        }
    }

    // Number of characters visible at `elapsed`.
    static func visibleCount(_ schedule: [TimeInterval], at elapsed: TimeInterval) -> Int {
        var lo = 0, hi = schedule.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if schedule[mid] <= elapsed { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}

nonisolated struct SplitMix: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
