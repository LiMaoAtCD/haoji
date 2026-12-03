import SwiftUI
import SwiftData

struct CategoryDraft: Identifiable {
    let id = UUID()
    let category: LedgerCategory?
    let kind: EntryKind

    init(category: LedgerCategory? = nil, kind: EntryKind) {
        self.category = category
        self.kind = kind
    }
}

struct CategoriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.editMode) private var editMode
    @Query(sort: [SortDescriptor(\LedgerCategory.kindRaw), SortDescriptor(\LedgerCategory.sortOrder)])
    private var categories: [LedgerCategory]

    @State private var draft: CategoryDraft?
    @State private var pendingDelete: LedgerCategory?

    private var expenseCategories: [LedgerCategory] { categories.filter { $0.kind == .expense } }
    private var incomeCategories: [LedgerCategory] { categories.filter { $0.kind == .income } }

    private var isEditing: Bool { editMode?.wrappedValue.isEditing == true }

    private var deleteAlert: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    var body: some View {
        List {
            categorySection(title: "支出分类", items: expenseCategories)
            categorySection(title: "收入分类", items: incomeCategories)
            Section {
            } footer: {
                Text("点击分类可编辑，左滑可删除；点击「编辑」后可拖动调整分类顺序。删除分类后，原有记录会显示为「未分类」。")
            }
        }
        .navigationTitle("分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                EditButton()
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        draft = CategoryDraft(kind: .expense)
                    } label: {
                        Label("添加支出分类", systemImage: "arrow.up.right")
                    }
                    Button {
                        draft = CategoryDraft(kind: .income)
                    } label: {
                        Label("添加收入分类", systemImage: "arrow.down.left")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $draft) { CategoryEditorView(draft: $0) }
        .alert("删除分类？", isPresented: deleteAlert, presenting: pendingDelete) { category in
            Button("删除", role: .destructive) { delete(category) }
            Button("取消", role: .cancel) {}
        } message: { category in
            if category.entries.isEmpty {
                Text("确定删除「\(category.name)」？")
            } else {
                Text("「\(category.name)」下有 \(category.entries.count) 笔记录，删除后这些记录将变为未分类。")
            }
        }
    }

    @ViewBuilder
    private func categorySection(title: String, items: [LedgerCategory]) -> some View {
        Section(title) {
            if items.isEmpty {
                Text("还没有分类")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { category in
                    row(category)
                }
                .onMove { source, destination in
                    move(items, from: source, to: destination)
                }
            }
        }
    }

    /// 拖动排序后把该类型的 sortOrder 重排为 0...n，保证顺序持久化
    private func move(_ items: [LedgerCategory], from source: IndexSet, to destination: Int) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, category) in reordered.enumerated() {
            category.sortOrder = index
        }
        try? context.save()
    }

    private func row(_ category: LedgerCategory) -> some View {
        HStack(spacing: 12) {
            CategoryIconView(icon: category.icon, color: category.color, size: 34)
            Text(category.name)
            Spacer()
            Text("\(category.entries.count) 笔")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !isEditing {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isEditing else { return }
            draft = CategoryDraft(category: category, kind: category.kind)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = category
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func delete(_ category: LedgerCategory) {
        withAnimation {
            context.delete(category)
            try? context.save()
        }
        pendingDelete = nil
    }
}
