//
//  InsightsView.swift
//  expense
//

import SwiftUI

struct InsightRow: View {
    let insight: Insight

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            GlyphTile(symbol: insight.symbol, tint: .black, size: 40, shape: .rounded, filled: fill)
            VStack(alignment: .leading, spacing: 3) {
                Text(insight.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(insight.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var fill: Color {
        switch insight.tone {
        case .warning: Theme.accent
        case .good: Theme.mint
        case .neutral: Theme.pale
        }
    }
}

struct InsightsView: View {
    let insights: [Insight]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if insights.isEmpty {
                    Text("Nothing to flag yet. Insights appear as the month fills in.")
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 24)
                }
                ForEach(insights) { insight in
                    InsightRow(insight: insight)
                        .padding(20)
                        .background(Theme.tile, in: .rect(cornerRadius: Theme.radius, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.background)
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct InsightsPill: View {
    let insights: [Insight]

    var body: some View {
        if let first = insights.first {
            NavigationLink {
                InsightsView(insights: insights)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.body.weight(.medium))
                    Text(first.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    if insights.count > 1 {
                        Text("+\(insights.count - 1)")
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .opacity(0.7)
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                }
                .foregroundStyle(Theme.background)
                .padding(.horizontal, 20)
                .frame(minHeight: 56)
                .background(Theme.ink, in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .accessibilityHint("Opens all insights")
        }
    }
}
