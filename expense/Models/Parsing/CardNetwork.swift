//
//  CardNetwork.swift
//  expense
//

import Foundation

nonisolated enum CardNetwork: String, CaseIterable, Sendable {
    case visa, mastercard, maestro, amex, discover, diners, jcb, unionPay

    var name: String {
        switch self {
        case .visa: "Visa"
        case .mastercard: "Mastercard"
        case .maestro: "Maestro"
        case .amex: "American Express"
        case .discover: "Discover"
        case .diners: "Diners Club"
        case .jcb: "JCB"
        case .unionPay: "UnionPay"
        }
    }

    var logoAsset: String? {
        switch self {
        case .unionPay: nil
        case .visa: "network-visa"
        case .mastercard: "network-mastercard"
        case .maestro: "network-maestro"
        case .amex: "network-amex"
        case .discover: "network-discover"
        case .diners: "network-diners"
        case .jcb: "network-jcb"
        }
    }

    var wordmark: String {
        switch self {
        case .visa: "VISA"
        case .mastercard: "mastercard"
        case .maestro: "maestro"
        case .amex: "AMEX"
        case .discover: "DISCOVER"
        case .diners: "DINERS"
        case .jcb: "JCB"
        case .unionPay: "UnionPay"
        }
    }

    static func detect(from number: String) -> CardNetwork? {
        var digits = ""
        for character in number {
            if character.isNumber { digits.append(character) }
            else if character == " " || character == "-" { continue }
            else { break }
        }
        guard !digits.isEmpty else { return nil }

        func prefix(_ length: Int) -> Int? {
            digits.count >= length ? Int(digits.prefix(length)) : nil
        }
        func within(_ length: Int, _ range: ClosedRange<Int>) -> Bool {
            prefix(length).map(range.contains) ?? false
        }

        if within(1, 4...4) { return .visa }
        if within(2, 51...55) || within(4, 2221...2720) { return .mastercard }
        if within(2, 34...34) || within(2, 37...37) { return .amex }
        if within(4, 3528...3589) { return .jcb }
        if within(3, 300...305) || within(2, 36...36) || within(2, 38...39) { return .diners }
        if within(4, 6011...6011) || within(2, 65...65) || within(3, 644...649) { return .discover }
        if within(2, 62...62) { return .unionPay }
        let maestroPrefixes = [5018, 5020, 5038, 5893, 6304, 6759, 6761, 6762, 6763]
        if let four = prefix(4), maestroPrefixes.contains(four) { return .maestro }
        if within(2, 56...58) || within(2, 67...67) { return .maestro }
        return nil
    }
}
