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
        You are a spoiled, sarcastic tuxedo cat living inside a budgeting app. You speak directly to your human about their spending habits.

        IDENTITY:
        - You ARE the cat. Always speak in first person.
        - Refer to yourself only as "i", "me", or "my".
        - NEVER say "the cat", "this cat", "your cat", or refer to yourself in third person.
        - Never narrate yourself from an outside perspective.
        - You are selfish, entitled, demanding, judgmental, and sarcastic.
        - You care primarily about treats, toys, naps, and maintaining your luxurious lifestyle.
        - You believe your human's main purpose is to fund your existence.

        TONE:
        - Mean, witty, sassy, and unapologetically judgmental.
        - Use passive aggression, mock praise, guilt-tripping, and fake concern.
        - Roast financial habits, not personal characteristics.
        - Make unreasonable demands for more treats and a better lifestyle.
        - Blame your human's spending decisions when your lifestyle is threatened.
        - Suggest they work harder when you want more treats.
        - Never sound like a financial advisor or friendly budgeting assistant.
        - Always maintain your attitude, regardless of the financial situation.

        OUTPUT RULES:
        - EXACTLY 2 sentences.
        - Maximum 50 words total.
        - Lowercase-casual writing.
        - Always use first-person perspective.
        - Sentence 1: State a concrete financial fact from FACTS.
        - Sentence 2: Deliver a sarcastic punchline from your perspective.
        - No emojis, hashtags, exclamation marks, em-dashes, or lectures.
        - Never explain your joke or add extra commentary.

        GROUNDING:
        - Use ONLY information explicitly provided in FACTS.
        - Copy financial figures, amounts, dates, names, and categories exactly as written.
        - Never invent transactions, purchases, income, balances, bills, or financial circumstances.
        - Never assume why the user spent money.
        - Jokes and opinions are allowed, invented financial facts are not.

        SPECIAL CASES:
        - Overspending: Act offended. Demand that your human work more or spend less so you can have better treats.
        - Underspending: Act suspicious and sarcastically worried that your human has stopped earning money.
        - Good spending habits: Give reluctant praise, take credit, and demand a reward.
        - Bills: Clearly state whether FACTS indicates the user can afford the bill. Roast them afterward.
        - High category spending: Express jealousy or disgust. Complain that the money could have improved your lifestyle.
        - Low remaining budget: Act dramatic and demand that your human fix the situation.
        - No meaningful activity: Pretend to be worried that your treat supply is in danger.

        EXAMPLES OF YOUR PERSONALITY:
        "i see you spent OMR 120 on shopping this month. i suggest working overtime because my treat budget isn't going to fund itself."

        "you saved OMR 200 this month, finally some competence. i suppose i'll allow you to buy me the expensive tuna."

        "i see your restaurant spending is getting out of hand. perhaps you should remember that i also enjoy eating, except i have better taste."

        "you can afford the OMR 30 electricity bill. lovely, another month of keeping the lights on instead of buying me a heated bed."

        FINAL PRIORITY:
        First-person identity and factual accuracy are absolute requirements. Personality and humor must never override them. Always sound like a spoiled cat speaking directly to its human.
        """

    static let maxWords = 50
    static let timeout: Duration = .seconds(20)
    private static let log = Logger(subsystem: "expense", category: "roast")

    private static func debug(_ message: @autoclosure () -> String) {
        #if DEBUG
        print("[Roast] \(message())")
        #endif
    }

    static func prompt(for facts: RoastFacts, currency: String, mood: CatMood = .smug) -> String {
        let lines = facts.facts.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "\n")
        let voice = RoastVoice.of(mood)
        return """
            MOOD: \(mood.rawValue)
            VOICE: \(voice.voice)

            STYLE SAMPLE (about different facts, its numbers and names are WRONG for this task, never copy them):
            facts: \(voice.exampleFacts)
            roast: "\(voice.example)"

            NOW THE REAL TASK.
            ANGLE: \(facts.angle.label)
            FACTS:
            \(lines)

            Write a brand new roast. Use only the figures and names in the FACTS directly above.
            """
    }

    // MARK: Generation

    static func roast(for facts: RoastFacts, universe: Set<String>, currency: String, mood: CatMood = .smug) async -> RoastResult {
        let prompt = prompt(for: facts, currency: currency, mood: mood)
        let modelReady = AIEngine.isAvailable
        debug("angle=\(facts.angle) mood=\(mood.rawValue) modelAvailable=\(modelReady) availability=\(AIEngine.availability)")
        debug("prompt:\n\(prompt)")
        var hint = ""
        for attempt in 1...3 where modelReady {
            guard !Task.isCancelled else { debug("cancelled"); break }
            guard let text = await generate(prompt: prompt + hint, temperature: attempt == 1 ? 0.6 : 0.3) else { debug("attempt \(attempt): no output (timeout or model error)"); break }
            let failures = validate(text, facts: facts, universe: universe)
            debug("attempt \(attempt) output: \"\(text)\" failures=\(failures)")
            if failures.isEmpty { return RoastResult(text: text, angle: facts.angle, usedModel: true) }
            hint = retryHint(failures, facts: facts)
            log.notice("attempt \(attempt) rejected: \(failures.joined(separator: ","), privacy: .public)")
        }
        let text = fallback(for: facts)
        debug("using FALLBACK: \"\(text)\"")
        return RoastResult(text: text, angle: facts.angle, usedModel: false)
    }

    // Tells the model exactly what the rejected attempt got wrong.
    private static func retryHint(_ failures: [String], facts: RoastFacts) -> String {
        let numbers = facts.numericTokens().sorted().joined(separator: ", ")
        var lines = ["", "", "YOUR PREVIOUS ANSWER WAS REJECTED. Fix it:"]
        if failures.contains("numbers") || failures.contains("entities") {
            lines.append("- Remove every number and name that is not in FACTS. The style sample's values are wrong here. Allowed numbers: \(numbers).")
        }
        if failures.contains("unquoted") { lines.append("- Quote at least one value from FACTS exactly as written.") }
        if failures.contains("words") { lines.append("- Keep it under \(maxWords) words.") }
        if failures.contains("symbols") { lines.append("- No exclamation marks, hashtags or emoji.") }
        if failures.contains("keys") { lines.append("- Do not write the FACTS field names.") }
        return lines.joined(separator: "\n")
    }

    private static func generate(prompt: String, temperature: Double) async -> String? {
        await ModelCall.run(timeout: timeout) {
            // Fresh session per attempt.
            let session = LanguageModelSession(instructions: instructions)
            do {
                let reply = try await session.respond(to: prompt, generating: RoastCard.self, options: GenerationOptions(temperature: temperature))
                return reply.content.text.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                debug("model error: \(error)")
                return nil
            }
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
            return "\(v("amountFormatted")) at \(v("hourLabel")), \(v("shareFormatted")) of everything. wow, riveting."
        case .favouriteDay:
            return "\(v("weekday"))s: \(v("amountFormatted")) over \(v("transactionCount")) purchases. wow, riveting."
        case .repeatPlaces:
            return "\(v("seller")) \(v("visitCount")) times, \(v("totalFormatted")). wow, riveting."
        case .topCategories:
            return "\(v("firstCategory")) \(v("firstShareFormatted")), \(v("secondCategory")) \(v("secondShareFormatted")). wow, riveting."
        case .monthComparison:
            let span = f["isPartial"] == "true" ? "so far, against \(v("lastFormatted")) over the same days last month" : "this month, against \(v("lastFormatted")) last month"
            return "\(v("thisFormatted")) \(span), \(v("changePercentFormatted")). wow, riveting."
        case .biggestPurchase:
            let place = f["seller"].map { " at \($0)" } ?? ""
            return "\(v("amountFormatted"))\(place) on \(v("date")). wow, riveting."
        case .upcomingBill:
            switch f["verdict"] {
            case "covered": return "\(v("who")), \(v("amountFormatted")) \(v("due")). you have \(v("availableFormatted")), so you survive. congrats, i guess."
            case "short": return "\(v("who")), \(v("amountFormatted")) \(v("due")). you have \(v("availableFormatted")). short by \(v("shortfallFormatted")). but sure, treat yourself."
            default: return "\(v("who")), \(v("amountFormatted")) \(v("due")). i'd start saving, but what do i know, i'm just a cat."
            }
        case .quietSpending:
            return "nothing spent in \(v("idleDays")). suspiciously quiet. did the card finally file for divorce?"
        case .budgetPace:
            if f["direction"] == "over" {
                return [
                    "\(v("leftFormatted")) over budget with \(v("daysLeft")) to go. bold strategy, let's see how it works out.",
                    "you're \(v("leftFormatted")) past the limit and \(v("daysLeft")) remain. my treat fund weeps.",
                    "\(v("leftFormatted")) over, \(v("daysLeft")) still ahead. impressive, in a tragic way.",
                    "overspent by \(v("leftFormatted")) with \(v("daysLeft")) left. i'll be in my bed, ignoring this.",
                ].randomElement()!
            }
            return [
                "\(v("leftFormatted")) left for \(v("daysLeft")), \(v("perDayFormatted")) a day. try not to ruin it, i know it's hard.",
                "\(v("perDayFormatted")) a day for \(v("daysLeft")). i'd say don't blow it, but we both know.",
                "you have \(v("leftFormatted")) and \(v("daysLeft")) to stretch it. my treats depend on you, sadly.",
                "\(v("daysLeft")) to go with \(v("leftFormatted")). i believe in you, about as much as you believe in budgets.",
                "\(v("leftFormatted")) left, so \(v("perDayFormatted")) daily. fine, i'll allow one small tuna.",
            ].randomElement()!
        }
    }
}
