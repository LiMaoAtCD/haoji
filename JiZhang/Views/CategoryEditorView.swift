import SwiftUI
import SwiftData

struct CategoryEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allCategories: [LedgerCategory]

    private let draft: CategoryDraft
    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)
    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)

    @State private var name: String
    @State private var kind: EntryKind
    @State private var icon: String
    @State private var colorHex: String

    private static let iconOptions: [String] = [
        "fork.knife", "cup.and.saucer.fill", "cart.fill", "bag.fill", "tshirt.fill",
        "car.fill", "bus.fill", "tram.fill", "fuelpump.fill", "airplane",
        "house.fill", "bolt.fill", "drop.fill", "wifi", "phone.fill",
        "gamecontroller.fill", "film.fill", "music.note", "book.fill", "graduationcap.fill",
        "cross.case.fill", "pills.fill", "stethoscope", "heart.fill", "dumbbell.fill",
        "gift.fill", "party.popper.fill", "pawprint.fill", "leaf.fill", "camera.fill",
        "figure.child",
        "banknote.fill", "creditcard.fill", "chart.line.uptrend.xyaxis", "briefcase.fill",
        "building.2.fill", "star.fill", "crown.fill", "ticket.fill", "suitcase.fill",
        "key.fill", "umbrella.fill", "ellipsis.circle.fill"
    ]

    init(draft: CategoryDraft) {
        self.draft = draft
        _name = State(initialValue: draft.category?.name ?? "")
        _kind = State(initialValue: draft.category?.kind ?? draft.kind)
        _icon = State(initialValue: draft.category?.icon ?? "tag.fill")
        _colorHex = State(initialValue: draft.category?.colorHex ?? Theme.palette[0])
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        CategoryIconView(icon: icon, color: Color(hex: colorHex), size: 52)
                        TextField("分类名称", text: $name)
                            .font(.title3.weight(.semibold))
                    }
                    .padding(.vertical, 6)
                }

                if draft.category == nil {
                    Section("类型") {
                        Picker("类型", selection: $kind) {
                            ForEach(EntryKind.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section("图标") {
                    LazyVGrid(columns: iconColumns, spacing: 12) {
                        ForEach(Self.iconOptions, id: \.self) { symbol in
                            Button {
                                icon = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 16, weight: .medium))
                                    .frame(width: 38, height: 38)
                                    .background(
                                        Circle().fill(icon == symbol ? Color(hex: colorHex) : Color(.tertiarySystemFill))
                                    )
                                    .foregroundStyle(icon == symbol ? Color.white : Color.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("颜色") {
                    LazyVGrid(columns: colorColumns, spacing: 12) {
                        ForEach(Theme.palette, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        if colorHex == hex {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let category = draft.category, !category.entries.isEmpty {
                    Section {
                        Text("该分类下已有 \(category.entries.count) 笔记录")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(draft.category == nil ? "新建分类" : "编辑分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .disabled(!canSave)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let category = draft.category {
            category.name = trimmed
            category.icon = icon
            category.colorHex = colorHex
        } else {
            let maxOrder = allCategories.filter { $0.kind == kind }.map(\.sortOrder).max() ?? -1
            context.insert(LedgerCategory(
                name: trimmed,
                icon: icon,
                colorHex: colorHex,
                kind: kind,
                sortOrder: maxOrder + 1
            ))
        }
        try? context.save()
        dismiss()
    }
}
