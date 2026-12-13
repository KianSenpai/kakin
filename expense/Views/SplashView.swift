//  SplashView.swift
//  expense

import SwiftUI

struct SplashView: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var wordmarkSize = 44
    @State private var disc = false
    @State private var cat = false
    @State private var word = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.brandDeep, Theme.brandDeeper], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: Spacing.xxl) {
                ZStack {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 200, height: 200)
                        .scaleEffect(disc ? 1 : 0.3)
                        .opacity(disc ? 1 : 0)
                    CatStackView(mood: .smug, thinking: false, animated: !reduceMotion)
                        .frame(width: 170, height: 170)
                        .scaleEffect(cat ? 1 : 0.85)
                        .offset(y: cat || reduceMotion ? 0 : 36)
                        .opacity(cat ? 1 : 0)
                }
                Text("Kakin")
                    .font(.system(size: wordmarkSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .offset(y: word || reduceMotion ? 0 : 10)
                    .opacity(word ? 1 : 0)
            }
        }
        .opacity(leaving ? 0 : 1)
        .scaleEffect(leaving && !reduceMotion ? 1.06 : 1)
        .accessibilityHidden(true)
        .task {
            withAnimation(reduceMotion ? Motion.fade : Motion.bouncy) { disc = true }
            try? await Task.sleep(for: .milliseconds(140))
            withAnimation(reduceMotion ? Motion.fade : Motion.bouncy) { cat = true }
            try? await Task.sleep(for: .milliseconds(160))
            withAnimation(reduceMotion ? Motion.fade : Motion.smooth) { word = true }
            try? await Task.sleep(for: .milliseconds(1000))
            withAnimation(.easeOut(duration: 0.35)) { leaving = true }
            try? await Task.sleep(for: .milliseconds(350))
            onFinish()
        }
    }
}

#Preview { SplashView {} }
