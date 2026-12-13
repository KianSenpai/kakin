//  OnboardingView.swift
//  expense

import SwiftUI

struct OnboardingView: View {
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var appeared = false

    var body: some View {
        let layout = verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 32))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxl))

        ZStack {
            Theme.background.ignoresSafeArea()

            layout {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Kakin")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    Text("Every bank message, accounted for.")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Messages are read on this phone and sorted into where your money went. Nothing is typed, nothing leaves the device.")
                        .font(.body)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .offset(y: appeared || reduceMotion ? 0 : 12)
                .opacity(appeared ? 1 : 0)

                PopComposition()
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 340)
                    .layoutPriority(-1)
                    .opacity(appeared ? 1 : 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, Spacing.dock)
            .frame(maxWidth: 600, maxHeight: .infinity, alignment: .top)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onStart) {
                Text("Get started")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Theme.mint, in: .capsule)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .frame(maxWidth: 600)
        }
        .onAppear {
            withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.6)) { appeared = true }
        }
    }
}

private struct PopComposition: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let half = (side - 10) / 2
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    block(Theme.blue, half) {
                        Circle().fill(.black).padding(half * 0.24)
                    }
                    block(Theme.accent, half) {
                        UnevenRoundedRectangle(topTrailingRadius: half)
                            .fill(.black)
                            .frame(width: half * 0.6, height: half * 0.6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                            .padding(half * 0.2)
                    }
                }
                GridRow {
                    block(Theme.rose, half) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: half * 0.4, weight: .light))
                            .foregroundStyle(.black)
                    }
                    block(Theme.pale, half) {
                        Capsule().fill(.black).frame(width: half * 0.56, height: half * 0.2)
                    }
                }
            }
            .frame(width: side, height: side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }

    private func block<Content: View>(_ color: Color, _ size: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        color
            .frame(width: size, height: size)
            .overlay { content() }
            .clipShape(.rect(cornerRadius: Theme.radius, style: .continuous))
    }
}

#Preview {
    OnboardingView(onStart: {})
}
