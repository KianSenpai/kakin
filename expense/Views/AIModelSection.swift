//
//  AIModelSection.swift
//  expense
//

import FoundationModels
import SwiftUI

/// Shows Apple Intelligence status.
struct AIModelSection: View {
    private var status: (text: String, detail: String, symbol: String, color: Color) {
        switch AIEngine.availability {
        case .available:
            return ("Supported and active",
                    "Insights and unknown messages are read on this device. Nothing leaves your phone.",
                    "checkmark.circle.fill", .green)
        case .unavailable(.appleIntelligenceNotEnabled):
            return ("Supported, turned off",
                    "Turn on Apple Intelligence in the Settings app to get insights and smarter message reading.",
                    "exclamationmark.circle.fill", .orange)
        case .unavailable(.modelNotReady):
            return ("Getting ready",
                    "Apple Intelligence is still downloading its model. Check back soon.",
                    "arrow.down.circle.fill", .orange)
        default:
            return ("Not supported",
                    "This device can't run Apple Intelligence, so insights are off.",
                    "xmark.circle.fill", .secondary)
        }
    }

    var body: some View {
        let status = status
        Section {
            HStack(spacing: 12) {
                Image(systemName: "apple.intelligence")
                    .font(.title2)
                    .foregroundStyle(Theme.brand)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple Intelligence").font(.headline)
                    Label(status.text, systemImage: status.symbol)
                        .font(.subheadline)
                        .foregroundStyle(status.color)
                }
            }
            .accessibilityElement(children: .combine)
        } header: {
            Text("Intelligence")
        } footer: {
            Text(status.detail)
        }
    }
}
