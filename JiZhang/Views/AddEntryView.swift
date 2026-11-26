import SwiftUI
import SwiftData
import UIKit

struct AddEntryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \LedgerCategory.sortOrder) private var categories: [LedgerCategory]

    private let editingEntry: LedgerEntry?
    private let categoryColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    @State private var kind: EntryKind
    @State private var amountText: String
    @State private var date: Date
    @State private var note: String
    @State private var selectedCategoryID: UUID?
    @State private var showDatePicker = false
    @State private var gridContentHeight: CGFloat = 0
    @State private var measuredContentHeight: CGFloat = 0
    @FocusState private var noteFocused: Bool

    /// 除分类区以外的高度：顶部切换栏 + 金额 + 备注 + 键盘
    private let chromeHeight: CGFloat = 404
    private let rowHeight: CGFloat = 78
    private let rowSpacing: CGFloat = 18
    private let gridPadding: CGFloat = 36

    init(entry: LedgerEntry? = nil) {
        editingEntry = entry
        _kind = State(initialValue: entry?.kind ?? .expense)
        if let entry {
            let value = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), entry.amount)
            _amountText = State(initialValue: value == "0.00" ? "" : value)
        } else {
            _amountText = State(initialValue: "")
        }
        _date = State(initialValue: entry?.date ?? .now)
        _note = State(initialValue: entry?.note ?? "")
        _selectedCategoryID = State(initialValue: entry?.category?.id)
    }

    private var availableCategories: [LedgerCategory] {
        categories.filter { $0.kind == kind }
    }

    private var selectedCategory: LedgerCategory? {
        availableCategories.first { $0.id == selectedCategoryID }
    }

    private var amountCents: Int? {
        Formatters.cents(from: amountText)
    }

    private var canSave: Bool {
        amountCents != nil && selectedCategory != nil
    }

    private var displayAmount: String {
        amountText.isEmpty ? "0.00" : amountText
    }

    private var dateKeyTitle: String {
        if Calendar.current.isDateInToday(date) { return "今天" }
        return Formatters.dayKey.string(from: date)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                categoryGrid
                bottomPanel
            }
            .background(Theme.pageBackground)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                }
            }
            .onPreferenceChange(ContentHeightKey.self) { measuredContentHeight = $0 }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if selectedCategoryID == nil {
                    selectedCategoryID = availableCategories.first?.id
                }
            }
            .onChange(of: kind) { _, _ in
                if !availableCategories.contains(where: { $0.id == selectedCategoryID }) {
                    selectedCategoryID = availableCategories.first?.id
                }
            }
            .sheet(isPresented: $showDatePicker) {
                datePickerSheet
            }
        }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color(.secondarySystemGroupedBackground))
    }

    private var sheetHeight: CGFloat {
        let contentHeight = measuredContentHeight > 0 ? measuredContentHeight : estimatedContentHeight
        return contentHeight + bottomSafeInset
    }

    private var estimatedContentHeight: CGFloat {
        chromeHeight + categoryAreaHeight
    }

    private var estimatedGridHeight: CGFloat {
        let rows = CGFloat(max(1, (availableCategories.count + 3) / 4))
        return rows * rowHeight + (rows - 1) * rowSpacing + gridPadding
    }

    private var categoryAreaHeight: CGFloat {
        let content = gridContentHeight > 0 ? gridContentHeight : estimatedGridHeight
        return min(content, maxCategoryAreaHeight)
    }

    /// 分类区最多完整显示三行，再多就靠滚动；同时保证整张弹窗不超过屏幕九成高
    private var maxCategoryAreaHeight: CGFloat {
        let available = windowLongSide * 0.92 - chromeHeight - bottomSafeInset
        let threeRows = 3 * rowHeight + 2 * rowSpacing + gridPadding
        return max(140, min(available, threeRows))
    }

    private var activeWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    private var bottomSafeInset: CGFloat {
        activeWindow?.safeAreaInsets.bottom ?? 0
    }

    private var windowLongSide: CGFloat {
        guard let bounds = activeWindow?.bounds else { return 844 }
        return max(bounds.width, bounds.height)
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 32) {
                ForEach(EntryKind.allCases) { item in
                    Button {
                        withAnimation(.snappy) { kind = item }
                    } label: {
                        VStack(spacing: 6) {
                            Text(item.title)
                                .font(.headline)
                                .foregroundStyle(kind == item ? Color.primary : Color.secondary)
                            Capsule()
                                .fill(kind == item ? item.color : Color.clear)
                                .frame(width: 22, height: 3)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color(.secondarySystemGroupedBackground).ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var categoryGrid: some View {
        ScrollView {
            if availableCategories.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 34))
                        .foregroundStyle(.tertiary)
                    Text("暂无\(kind.title)分类")
                        .font(.headline)
                    Text("请到「我的 - 分类管理」中添加")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 32)
            } else {
                LazyVGrid(columns: categoryColumns, spacing: rowSpacing) {
                    ForEach(availableCategories) { category in
                        categoryButton(category)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: GridHeightKey.self, value: proxy.size.height)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity)
        .frame(height: availableCategories.isEmpty ? 180 : categoryAreaHeight)
        .onPreferenceChange(GridHeightKey.self) { height in
            guard height > 0 else { return }
            gridContentHeight = height
        }
    }

    private func categoryButton(_ category: LedgerCategory) -> some View {
        let isSelected = category.id == selectedCategoryID
        return Button {
            Haptics.tap()
            selectedCategoryID = category.id
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isSelected ? category.color : category.color.opacity(0.12))
                    Image(systemName: category.icon)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(isSelected ? Color.white : category.color)
                }
                .frame(width: 54, height: 54)

                Text(category.name)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private var bottomPanel: some View {
        VStack(spacing: 0) {
            amountRow
                .padding(.horizontal, 20)
                .padding(.top, 12)
            noteRow
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

            if !noteFocused {
                keypad
            }
        }
        .background(Color(.secondarySystemGroupedBackground).ignoresSafeArea(edges: .bottom))
    }

    private var amountRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Spacer()
            Text("¥")
                .font(.system(size: 24, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
            Text(displayAmount)
                .font(.system(size: 44, weight: .semibold, design: .rounded))
                .foregroundStyle(amountText.isEmpty ? Color.secondary.opacity(0.35) : Color.primary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private var noteRow: some View {
        HStack(spacing: 8) {
            Text("备注")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("点击填写备注", text: $note)
                .font(.subheadline)
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
            if noteFocused {
                Button("完成") { noteFocused = false }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(.tertiarySystemFill))
        )
    }

    private var keypad: some View {
        VStack(spacing: 0) {
            Divider()
                .padding(.top, 2)
            Grid(horizontalSpacing: 0.5, verticalSpacing: 0.5) {
                GridRow {
                    digitKey("7")
                    digitKey("8")
                    digitKey("9")
                    dateKey
                }
                GridRow {
                    digitKey("4")
                    digitKey("5")
                    digitKey("6")
                    deleteKey
                }
                GridRow {
                    digitKey("1")
                    digitKey("2")
                    digitKey("3")
                    clearKey
                }
                GridRow {
                    decimalKey
                    digitKey("0")
                    doubleZeroKey
                    confirmKey
                }
            }
            .background(Color(.separator).opacity(0.5))
        }
    }

    private var dateKey: some View {
        keyCell(action: {
            noteFocused = false
            showDatePicker = true
        }) {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                    .font(.system(size: 15, weight: .medium))
                Text(dateKeyTitle)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.primary)
        }
    }

    private var deleteKey: some View {
        keyCell(action: backspace) {
            Image(systemName: "delete.left")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.primary)
        }
    }

    private var clearKey: some View {
        keyCell(action: {
            Haptics.tap()
            amountText = ""
        }) {
            Text("清空")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private var decimalKey: some View {
        keyCell(action: appendDecimal) {
            Text(".")
                .font(.system(size: 24, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
        }
    }

    private var doubleZeroKey: some View {
        keyCell(action: appendDoubleZero) {
            Text("00")
                .font(.system(size: 24, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
        }
    }

    private var confirmKey: some View {
        Button(action: save) {
            Text("完成")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: 56)
                .background(canSave ? Theme.accent : Color(.systemGray4))
        }
        .buttonStyle(KeyButtonStyle())
        .disabled(!canSave)
    }

    private func digitKey(_ digit: String) -> some View {
        keyCell(action: { appendDigit(digit) }) {
            Text(digit)
                .font(.system(size: 24, weight: .regular, design: .rounded))
                .foregroundStyle(.primary)
        }
    }

    private func keyCell<Content: View>(
        action: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Button(action: action) {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(height: 56)
                .background(Color(.secondarySystemGroupedBackground))
        }
        .buttonStyle(KeyButtonStyle())
    }

    private var datePickerSheet: some View {
        NavigationStack {
            DatePicker("日期", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .padding(.horizontal)
                .frame(maxHeight: .infinity, alignment: .top)
                .navigationTitle("选择日期")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showDatePicker = false }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }

    private func appendDigit(_ digit: String) {
        Haptics.tap()
        insertDigit(digit)
    }

    private func appendDoubleZero() {
        Haptics.tap()
        insertDigit("0")
        insertDigit("0")
    }

    private func insertDigit(_ digit: String) {
        if amountText.isEmpty {
            amountText = digit
            return
        }
        if amountText == "0" {
            amountText = digit
            return
        }
        let parts = amountText.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard parts[1].count < 2 else { return }
        } else if parts[0].count >= 9 {
            return
        }
        amountText += digit
    }

    private func appendDecimal() {
        Haptics.tap()
        guard !amountText.contains(".") else { return }
        amountText = amountText.isEmpty ? "0." : amountText + "."
    }

    private func backspace() {
        Haptics.tap()
        guard !amountText.isEmpty else { return }
        amountText.removeLast()
    }

    private func save() {
        guard let cents = amountCents, let category = selectedCategory else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let entry = editingEntry {
            entry.amountCents = cents
            entry.kind = kind
            entry.date = date
            entry.note = trimmedNote
            entry.category = category
        } else {
            context.insert(LedgerEntry(
                amountCents: cents,
                kind: kind,
                date: date,
                note: trimmedNote,
                category: category
            ))
        }
        try? context.save()
        dismiss()
    }
}

private struct KeyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct GridHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
