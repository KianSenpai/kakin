//  TypewriterText.swift
//  expense

import SwiftUI

// Reveals text on a precomputed schedule. Only this subtree redraws while typing.
struct TypewriterText: View {
    let text: String
    let startedAt: Date
    let schedule: [TimeInterval]
    let tint: Color
    var onTalking: (Bool) -> Void = { _ in }
    var onFinished: () -> Void = {}

    private let caretDelay: TimeInterval = 0.8
    private let caretFade: TimeInterval = 0.3

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(text).opacity(0)
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                let elapsed = timeline.date.timeIntervalSince(startedAt)
                let count = TypingSchedule.visibleCount(schedule, at: elapsed)
                let typing = count < schedule.count
                let end = schedule.last ?? 0
                let caret = typing
                    ? (Int(max(elapsed, 0) / 0.5) % 2 == 0 ? 1.0 : 0.0)
                    : min(max(1 - (elapsed - end - caretDelay) / caretFade, 0), 1)
                let talking = typing && count > 0 && elapsed - schedule[count - 1] < 0.12

                Text("\(Text(String(text.prefix(count))))\(Text("\u{258F}").foregroundColor(tint.opacity(caret)))")
                    .onChange(of: talking, initial: true) { _, now in onTalking(now) }
                    .onChange(of: typing, initial: true) { _, now in if !now { onFinished() } }
            }
        }
        .accessibilityHidden(true)
    }
}
