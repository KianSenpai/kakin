//  GlassSegmentedControl.swift
//  expense

import SwiftUI

/// Liquid glass segmented control with a sliding glass thumb.
struct GlassSegmentedControl<Value: Hashable>: View {
    let options: [(title: LocalizedStringKey, value: Value)]
    @Binding var selection: Value

    @Namespace private var thumb
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlassEffectContainer(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    let selected = option.value == selection
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15)) {
                            selection = option.value
                        }
                    } label: {
                        Text(option.title)
                            .font(.subheadline.weight(selected ? .semibold : .medium))
                            .foregroundStyle(selected ? Theme.ink : Theme.ink.opacity(0.7))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background {
                                if selected {
                                    Capsule()
                                        .fill(.clear)
                                        .glassEffect(.regular.interactive(), in: .capsule)
                                        .glassEffectID("thumb", in: thumb)
                                }
                            }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(4)
            .background(Theme.ink.opacity(0.06), in: .capsule)
            .glassEffect(.regular, in: .capsule)
        }
        .selectionHaptic(selection)
    }
}
