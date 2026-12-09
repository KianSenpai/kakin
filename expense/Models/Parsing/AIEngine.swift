//
//  AIEngine.swift
//  expense
//

import Foundation
import FoundationModels

/// Apple Intelligence is the only model.
nonisolated enum AIEngine {
    static var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    static var isAvailable: Bool {
        if case .available = availability { return true }
        return false
    }

    static func makeSession(instructions: String) -> LanguageModelSession? {
        guard isAvailable else { return nil }
        return LanguageModelSession(instructions: instructions)
    }
}
