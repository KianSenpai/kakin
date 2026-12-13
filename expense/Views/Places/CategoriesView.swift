//  CategoriesView.swift
//  expense

import SwiftData
import SwiftUI

struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]
    @State private var editing: SpendCategory?
    @State private var creating = false

    var body: some View {
        List {
            ForEach(categories) { category in
                Button {
                    editing = category
                } label: {
                    HStack(spacing: 12) {
                        CategoryGlyph(category: category, size: 32)
                        Text(category.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(category.merchants.count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .accessibilityLabel("\(category.merchants.count) places")
                    }
                }
            }
            .onMove(perform: move)
            .onDelete { offsets in
                for index in offsets { context.delete(categories[index]) }
            }
        }
        .themedList()
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New category", systemImage: "plus") { creating = true }
            }
            ToolbarItem(placement: .secondaryAction) { EditButton() }
        }
        .appSheet(item: $editing) { CategoryEditor(category: $0) }
        .appSheet(isPresented: $creating) { CategoryEditor(category: nil) }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = categories
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, category) in ordered.enumerated() { category.sortOrder = index }
    }
}

struct CategoryEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.drawerDismiss) private var dismiss
    @Query(sort: \SpendCategory.sortOrder) private var categories: [SpendCategory]

    let category: SpendCategory?

    @State private var name = ""
    @State private var symbol = "tag"
    @State private var colorHex = "FF3B30"
    @State private var isSensitive = false

    static let symbols = [
        "fork.knife", "cup.and.saucer", "takeoutbag.and.cup.and.straw", "cart", "car", "fuelpump",
        "bus", "airplane", "house", "bolt", "wifi", "iphone", "bag", "tshirt", "gift", "cross.case",
        "pills", "dumbbell", "popcorn", "gamecontroller", "graduationcap", "pawprint", "figure.2.and.child.holdinghands",
        "wrench.and.screwdriver", "creditcard", "arrow.left.arrow.right", "banknote", "tag", "ellipsis",
    ]

    static let colors = [
        "FF3B30", "FF7A00", "FFD400", "00B86B", "00B8FF", "2547FF",
        "8A3FFC", "FF5FB0", "8B5A2B", "5C5C61", "A1A1A6", "000000",
    ]

    var body: some View {
        AppSheetScaffold(dirty: isDirty, action: SheetAction(title: "Save", isDisabled: name.trimmingCharacters(in: .whitespaces).isEmpty, perform: save)) {
            Form {
                Section {
                    HStack(spacing: Spacing.md) {
                        GlyphTile(symbol: symbol, tint: Color(hex: colorHex), size: 44)
                        TextField("Name", text: $name)
                            .font(.title3.weight(.medium))
                    }
                }

                Section {
                    Toggle("Keep out of roasts", isOn: $isSensitive)
                } footer: {
                    Text("Spending here never appears in Spending vibes.")
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(Self.colors, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay {
                                        if hex == colorHex {
                                            Circle().strokeBorder(.background, lineWidth: 3).padding(Spacing.xxs)
                                        }
                                    }
                                .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(hex)")
                            .accessibilityAddTraits(hex == colorHex ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { item in
                            Button {
                                symbol = item
                            } label: {
                                GlyphTile(
                                    symbol: item,
                                    tint: item == symbol ? Color(hex: colorHex) : .secondary,
                                    size: 40
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(item)
                            .accessibilityAddTraits(item == symbol ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .themedList()
            .navigationTitle(category == nil ? "New Category" : "Edit Category")
            .onAppear {
                if let category {
                    name = category.name
                    symbol = category.symbol
                    colorHex = category.colorHex
                    isSensitive = category.isSensitive
                }
            }
        }
    }

    private var isDirty: Bool {
        guard let category else { return !name.isEmpty }
        return name != category.name || symbol != category.symbol || colorHex != category.colorHex || isSensitive != category.isSensitive
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let category {
            category.name = trimmed
            category.symbol = symbol
            category.colorHex = colorHex
            category.isSensitive = isSensitive
        } else {
            let order = (categories.map(\.sortOrder).max() ?? -1) + 1
            context.insert(SpendCategory(name: trimmed, symbol: symbol, colorHex: colorHex, sortOrder: order, isSensitive: isSensitive))
        }
        dismiss()
    }
}

#Preview {
    NavigationStack { CategoriesView() }
        .modelContainer(LedgerStore.preview)
}
