//  Typography.swift
//  expense

import SwiftUI

/// Dynamic Type text styles only; no fixed sizes.
enum AppFont {
    static let screenTitle = Font.title2.weight(.bold)
    static let sectionTitle = Font.title3.weight(.semibold)
    static let body = Font.body
    static let bodyStrong = Font.body.weight(.semibold)
    static let label = Font.subheadline.weight(.medium)
    static let caption = Font.caption
    static let footnote = Font.footnote

    static let amountHero = Font.system(.largeTitle, design: .rounded, weight: .semibold).monospacedDigit()
    static let amountLarge = Font.system(.title2, design: .rounded, weight: .medium).monospacedDigit()
    static let amount = Font.body.weight(.semibold).monospacedDigit()
    static let amountSmall = Font.subheadline.weight(.medium).monospacedDigit()
}
