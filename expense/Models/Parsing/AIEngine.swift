//  AIEngine.swift
//  expense

import Foundation
import FoundationModels

nonisolated enum AIEngine {
    static var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    static var isAvailable: Bool {
        if case .available = availability { return true }
        return false
    }
}
