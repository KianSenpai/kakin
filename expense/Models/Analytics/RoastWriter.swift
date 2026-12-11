//  RoastWriter.swift
//  expense

import Foundation
import FoundationModels
import os

@Generable
nonisolated struct RoastCard {
    @Guide(description: "Two short sentences, under 45 words total. Quote at least one provided figure or name.")
    var text: String
}

nonisolated struct RoastResult: Sendable, Equatable {
    var text: String
    var angle: RoastAngle
    var usedModel: Bool
}

nonisolated enum RoastWriter {
    static let instructions = """
        You are a tuxedo cat who lives in the user's budget app, roasting their spending from a cat's point of view.
        Speak in first person as the cat: you nap, watch, knock things off tables and judge your human's wallet.
        Cat touches stay light (paws, naps, treats, litter box); never invent facts for them.

        STYLE:
        - Two short sentences, under 45 words total.
        - Dry, deadpan, a little mean, like a cat judging its human. Lowercase-casual.
        - The first sentence states the fact with a real figure or name from FACTS.
        - The second sentence is the punchline about the habit.

        GROUNDING:
        - Use only values from FACTS, copied exactly as written.
        - Mention only places, categories, days and amounts that appear in FACTS.
        - Target the habit, not the person.

        Leave out emoji, hashtags, exclamation marks, advice and lectures.
        """

    static let maxWords = 45
    static let timeout: Duration = .seconds(20)
    private static let log = Logger(subsystem: "expense", category: "roast")

    static func prompt(for facts: RoastFacts, currency: String, mood: CatMood = .smug) -> String {
        let lines = facts.facts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        let voice = RoastVoice.of(mood)
        return """
            ANGLE: \(facts.angle.label)
            MOOD: \(mood.rawValue)
            VOICE: \(voice.voice)
            FACTS:
            \(lines)

            EXAMPLE (voice only, never reuse its facts):
            facts: \(voice.exampleFacts)
            roast: "\(voice.example)"

            Write the roast for the facts above.
            """
    }

    // MARK: Generation

    static func roast(for facts: RoastFacts, universe: Set<String>, currency: String, mood: CatMood = .smug) async -> RoastResult {
        let prompt = prompt(for: facts, currency: currency, mood: mood)
        let modelReady: Bool = if case .available = SystemLanguageModel.default.availability { true } else { false }
        for attempt in 1...2 where modelReady {
            guard !Task.isCancelled, let text = await generate(prompt: prompt) else { break }
            let failures = validate(text, facts: facts, universe: universe)
            if failures.isEmpty { return RoastResult(text: text, angle: facts.angle, usedModel: true) }
            log.notice("attempt \(attempt) rejected: \(failures.joined(separator: ","), privacy: .public)")
        }
        return RoastResult(text: fallback(for: facts), angle: facts.angle, usedModel: false)
    }

    private static func generate(prompt: String) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask {
                // Fresh session per attempt.
                let session = LanguageModelSession(instructions: instructions)
                let reply = try? await session.respond(to: prompt, generating: RoastCard.self, options: GenerationOptions(temperature: 0.8))
                return reply?.content.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // MARK: Validation

    private static func normalised(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
    }

    private static func hasEmoji(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            $0.properties.isEmojiPresentation || $0.value >= 0x1F000 || (0x2600...0x27BF).contains($0.value)
        }
    }

    private static func mentions(_ text: String, _ name: String) -> Bool {
        let pattern = "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: name))(?![\\p{L}\\p{N}])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // Returns failure reasons; empty means valid.
    static func validate(_ raw: String, facts: RoastFacts, universe: Set<String>) -> [String] {
        let text = normalised(raw)
        var failures: [String] = []

        if text.split(whereSeparator: \.isWhitespace).count > maxWords { failures.append("words") }
        if text.contains("!") || text.contains("#") || hasEmoji(text) { failures.append("symbols") }

        if !SpendingReportWriter.numbers(in: text).allSatisfy(facts.numericTokens().contains) { failures.append("numbers") }

        let allowed = facts.namedEntities.map { $0.lowercased() }
        let foreign = universe.filter { name in
            !name.isEmpty && !allowed.contains { $0.contains(name.lowercased()) } && mentions(text, name)
        }
        if !foreign.isEmpty { failures.append("entities") }

        if facts.facts.keys.contains(where: { $0.count > 3 && text.localizedCaseInsensitiveContains($0) }) { failures.append("keys") }

        let quoted = facts.quotableValues.contains { text.localizedCaseInsensitiveContains(normalised($0)) }
        if !quoted { failures.append("unquoted") }
        return failures
    }

    // MARK: Fallback

    static func fallback(for facts: RoastFacts) -> String {
        let f = facts.facts
        func v(_ key: String) -> String { f[key] ?? "" }
        switch facts.angle {
        case .peakHour:
            return "\(v("amountFormatted")) at \(v("hourLabel")), \(v("shareFormatted")) of everything. noted."
        case .favouriteDay:
            return "\(v("weekday"))s: \(v("amountFormatted")) over \(v("transactionCount")) purchases. noted."
        case .repeatPlaces:
            return "\(v("seller")) \(v("visitCount")) times, \(v("totalFormatted")). noted."
        case .topCategories:
            return "\(v("firstCategory")) \(v("firstShareFormatted")), \(v("secondCategory")) \(v("secondShareFormatted")). noted."
        case .monthComparison:
            let span = f["isPartial"] == "true" ? "so far, against \(v("lastFormatted")) over the same days last month" : "this month, against \(v("lastFormatted")) last month"
            return "\(v("thisFormatted")) \(span), \(v("changePercentFormatted")). noted."
        case .biggestPurchase:
            let place = f["seller"].map { " at \($0)" } ?? ""
            return "\(v("amountFormatted"))\(place) on \(v("date")). noted."
        }
    }
}
