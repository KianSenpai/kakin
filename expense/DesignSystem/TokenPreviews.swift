//  TokenPreviews.swift
//  expense

import SwiftUI

private struct TokenSheet: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text("Radii").font(.headline)
                HStack(spacing: Spacing.sm) {
                    ForEach([Radius.xxs, Radius.xs, Radius.sm, Radius.md, Radius.lg], id: \.self) { radius in
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(AppColor.fill)
                            .frame(width: 48, height: 48)
                    }
                }
                Text("Elevation").font(.headline)
                HStack(spacing: Spacing.md) {
                    Text("Raised").frame(maxWidth: .infinity).appCard()
                    Text("Card").frame(maxWidth: .infinity).appCard(padding: Spacing.lg)
                }
                Text("Amount").font(.headline)
                Text("OMR 1,234.560")
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(Spacing.lg)
        }
        .background(AppColor.canvas)
    }
}

#Preview("Tokens light") { TokenSheet() }
#Preview("Tokens dark") { TokenSheet().preferredColorScheme(.dark) }
#Preview("Tokens XXL") { TokenSheet().dynamicTypeSize(.accessibility3) }
