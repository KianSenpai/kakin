//  AIEngine.swift
//  expense

import Foundation
import FoundationModels

nonisolated enum AIEngine {
    static var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    // FoundationModels asserts inside Xcode previews, so previews use the template text.
    static var isAvailable: Bool {
        let env = ProcessInfo.processInfo.environment
        guard env["XCODE_RUNNING_FOR_PREVIEWS"] != "1", env["XCODE_RUNNING_FOR_PLAYGROUNDS"] != "1" else { return false }
        if case .available = availability { return true }
        return false
    }
}
