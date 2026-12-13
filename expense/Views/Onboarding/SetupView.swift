//  SetupView.swift
//  expense

import SwiftUI

struct OnboardingFlow: View {
    let onFinish: () -> Void

    private enum Stage {
        case welcome, shortcut, notifications
    }

    @State private var stage: Stage = .welcome

    var body: some View {
        ZStack {
            switch stage {
            case .welcome:
                OnboardingView { stage = .shortcut }
                    .transition(.opacity)
            case .shortcut:
                ShortcutSetupView { stage = .notifications }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .notifications:
                NotificationSetupView(onFinish: onFinish)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.35), value: stage)
    }
}

// MARK: - Step 1: add the shortcut

enum ShortcutLink {
    static let iCloudLink: String? = nil

    static var installURL: URL {
        if let link = iCloudLink,
           let encoded = link.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "shortcuts://import-shortcut?url=\(encoded)&name=Log%20Bank%20Message") {
            return url
        }
        return URL(string: "shortcuts://create-shortcut")!
    }
}

struct ShortcutSetupView: View {
    let onContinue: () -> Void

    @AppStorage(SetupKeys.shortcutConnected) private var connected = false
    @Environment(\.openURL) private var openURL
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Step 1 of 2")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentText)
                    Text("Add the shortcut")
                        .font(Theme.figure(.largeTitle))
                        .foregroundStyle(Theme.ink)
                    Text("iOS doesn't let apps read your Messages. A Shortcuts automation passes each new bank message to Kakin instead. Messages stay on your device.")
                        .font(.callout)
                        .foregroundStyle(Theme.muted)
                }

                VStack(alignment: .leading, spacing: Spacing.lg) {
                    ForEach(Array(AutomationGuideView.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: Spacing.md) {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(Theme.brandDeep, in: .rect(cornerRadius: Radius.xs, style: .continuous))
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(step.0)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                Text(step.1)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(Rectangle().strokeBorder(Theme.ink, lineWidth: 1))

                VStack(spacing: Spacing.sm) {
                    Button {
                        openURL(ShortcutLink.installURL)
                    } label: {
                        Label("Add shortcut automatically", systemImage: "wand.and.stars")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Theme.brandDeep, in: .rect(cornerRadius: Radius.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Text("Opens Shortcuts. iOS won't let apps create Message automations, so follow the steps above to finish.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)

                    Button {
                        if let url = URL(string: "shortcuts://") { openURL(url) }
                    } label: {
                        Label("Open Shortcuts", systemImage: "arrow.up.forward.app")
                            .font(.headline)
                            .foregroundStyle(Theme.brand)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Theme.tile, in: .rect(cornerRadius: Radius.sm, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) { footer }
    }

    private var footer: some View {
        let compact = verticalSizeClass == .compact
        let layout = compact
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(spacing: 12))

        return layout {
            HStack(spacing: Spacing.sm) {
                if connected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.positive)
                        .symbolEffect(.bounce, value: connected)
                        .successHaptic(connected)
                    Text("Shortcut connected")
                        .foregroundStyle(Theme.ink)
                } else {
                    ProgressView()
                    Text("Waiting for the shortcut to run once")
                        .foregroundStyle(Theme.muted)
                }
            }
            .font(.subheadline.weight(.medium))
            .accessibilityElement(children: .combine)

            Button(action: onContinue) {
                Text("Continue")
                    .font(.headline)
                    .foregroundStyle(connected ? .white : Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(connected ? AnyShapeStyle(Theme.brandDeep) : AnyShapeStyle(Theme.fill), in: .rect(cornerRadius: Radius.sm, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!connected)
            .accessibilityHint(connected ? "" : "Available after the shortcut runs once")

            if !connected {
                VStack(spacing: 0) {
                    Button("Set up later", action: onContinue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.brand)
                        .frame(minHeight: 44)
                    if !compact {
                        Text("Until then, paste your bank messages into the app. You can add the shortcut anytime in Settings.")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, Spacing.md)
        .padding(.bottom, 8)
        .background(.bar)
        .animation(.snappy(duration: 0.3), value: connected)
    }
}

// MARK: - Step 2: notifications

struct NotificationSetupView: View {
    let onFinish: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Step 2 of 2")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentText)
                    Text("Sort new places as they appear")
                        .font(Theme.figure(.largeTitle))
                        .foregroundStyle(Theme.ink)
                    Text("When a message names a place Kakin hasn't seen before, you get a notification to choose its category. Later purchases there use the same category.")
                        .font(.callout)
                        .foregroundStyle(Theme.muted)
                }

                HStack(alignment: .top, spacing: 12) {
                    GlyphTile(symbol: "mappin.and.ellipse", tint: .white, size: 40, shape: .rounded, brandFill: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New place: Royal Food Court LLC")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        Text("You spent OMR 3.250 here. Tap to choose a category.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                    Text("now")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                .padding(16)
                .overlay(Rectangle().strokeBorder(Theme.ink, lineWidth: 1))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Example notification. New place: Royal Food Court LLC. You spent OMR 3.250 here. Tap to choose a category.")
            }
            .padding(20)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) { buttons }
    }

    private var buttons: some View {
        let layout = verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 16))
            : AnyLayout(VStackLayout(spacing: Spacing.xs))

        return layout {
            Button {
                Task {
                    await PlaceNotifier.requestPermission()
                    onFinish()
                }
            } label: {
                Text("Allow notifications")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Theme.brandDeep, in: .rect(cornerRadius: Radius.sm, style: .continuous))
            }
            .buttonStyle(.plain)

            Button("Not now", action: onFinish)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 20)
        .padding(.top, Spacing.sm)
        .padding(.bottom, 8)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

#Preview("Shortcut") {
    ShortcutSetupView(onContinue: {})
}

#Preview("Notifications") {
    NotificationSetupView(onFinish: {})
}
