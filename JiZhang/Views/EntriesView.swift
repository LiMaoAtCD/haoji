import SwiftUI
import SwiftData

struct EntriesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]

    @State private var anchor = Date.now
    @State private var searchText = ""
    @State private var showAdd = false
    @State private var didShowInitialAdd = false
    @State private var editingEntry: LedgerEntry?
    @State private var pendingDelete: LedgerEntry?

    private var interval: DateInterval { DateRange.monthInterval(containing: anchor) }

    private var monthEntries: [LedgerEntry] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            guard interval.contains(entry.date) else { return false }
            guard !query.isEmpty else { return true }
            return entry.note.localizedCaseInsensitiveContains(query)
                || entry.categoryName.localizedCaseInsensitiveContains(query)
        }
    }

    private var dayGroups: [(day: Date, items: [LedgerEntry])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: monthEntries) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            (day, (grouped[day] ?? []).sorted { $0.date > $1.date })
        }
    }

    private var monthExpense: Int {
        entries.filter { interval.contains($0.date) && $0.kind == .expense }
            .reduce(0) { $0 + $1.amountCents }
    }

    private var monthIncome: Int {
        entries.filter { interval.contains($0.date) && $0.kind == .income }
            .reduce(0) { $0 + $1.amountCents }
    }

    private var canGoForward: Bool {
        Calendar.current.compare(anchor, to: .now, toGranularity: .month) == .orderedAscending
    }

    private var deleteAlert: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PeriodSwitcher(
                        title: Formatters.monthTitle.string(from: anchor),
                        subtitle: DateRange.isCurrentMonth(anchor) ? nil : "点击回到本月",
                        canGoBack: true,
                        canGoForward: canGoForward,
                        onBack: { shiftMonth(-1) },
                        onForward: { shiftMonth(1) },
                        onTapTitle: { anchor = .now }
                    )
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 4, trailing: 20))
                    .listRowBackground(Color.clear)

                    heroCard
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                }

                if dayGroups.isEmpty {
                    emptySection
                } else {
                    ForEach(dayGroups, id: \.day) { group in
                        Section {
                            ForEach(group.items) { entry in
                                entryRow(entry)
                            }
                        } header: {
                            dayHeader(group)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .contentMargins(.bottom, 84, for: .scrollContent)
            .navigationTitle("明细")
            .searchable(text: $searchText, prompt: "搜索备注或分类")
            .overlay(alignment: .bottomTrailing) {
                addEntryButton
                    .padding(.trailing, 20)
                    .padding(.bottom, 16)
            }
            .sheet(isPresented: $showAdd) {
                AddEntryView()
            }
            .task {
                // 冷启动默认直接弹出记账弹窗；仅首次进入触发，避免切回标签页时重复弹出
                guard !didShowInitialAdd else { return }
                didShowInitialAdd = true
                // 稍微等待根视图完成首帧布局，确保首次展示不会丢失
                try? await Task.sleep(for: .milliseconds(150))
                showAdd = true
            }
            .sheet(item: $editingEntry) { entry in
                AddEntryView(entry: entry)
            }
            .alert("删除这笔记录？", isPresented: deleteAlert, presenting: pendingDelete) { entry in
                Button("删除", role: .destructive) { delete(entry) }
                Button("取消", role: .cancel) {}
            } message: { entry in
                Text("\(entry.categoryName) \(Formatters.money(cents: entry.amountCents))")
            }
        }
    }

    private var addEntryButton: some View {
        Button {
            showAdd = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.accent))
                .shadow(color: Theme.accent.opacity(0.35), radius: 12, x: 0, y: 6)
        }
        .buttonStyle(FloatingButtonStyle())
        .accessibilityLabel("记一笔")
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(Formatters.monthShort.string(from: anchor))支出")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            Text(Formatters.money(cents: monthExpense))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 28) {
                summaryColumn(title: "收入", value: monthIncome)
                summaryColumn(title: "结余", value: monthIncome - monthExpense)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.heroGradient))
        .overlay(alignment: .topTrailing) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.08))
                .padding(10)
                .offset(x: 10, y: -10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func summaryColumn(title: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
            Text(Formatters.money(cents: value))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
    }

    private var emptySection: some View {
        Section {
            ContentUnavailableView {
                Label("本月还没有记录", systemImage: "tray")
            } description: {
                Text(searchText.isEmpty ? "点左下角 + 记下第一笔" : "没有找到匹配的记录")
            } actions: {
                if searchText.isEmpty {
                    Button("记一笔") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                }
            }
            .listRowBackground(Color.clear)
        }
    }

    private func dayHeader(_ group: (day: Date, items: [LedgerEntry])) -> some View {
        let expense = group.items.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amountCents }
        let income = group.items.filter { $0.kind == .income }.reduce(0) { $0 + $1.amountCents }
        return HStack {
            Text(Formatters.dayHeader.string(from: group.day))
            Spacer()
            if expense > 0 {
                Text("支出 \(Formatters.money(cents: expense))")
            }
            if income > 0 {
                Text("收入 \(Formatters.money(cents: income))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .textCase(nil)
    }

    private func entryRow(_ entry: LedgerEntry) -> some View {
        HStack(spacing: 12) {
            CategoryIconView(icon: entry.categoryIcon, color: entry.categoryColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.categoryName)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(Formatters.amountText(cents: entry.amountCents, kind: entry.kind))
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .foregroundStyle(entry.kind.color)
                .monospacedDigit()
        }
        .contentShape(Rectangle())
        .onTapGesture { editingEntry = entry }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = entry
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                editingEntry = entry
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    private func shiftMonth(_ delta: Int) {
        withAnimation(.snappy) {
            anchor = DateRange.adding(months: delta, to: anchor)
        }
    }

    private func delete(_ entry: LedgerEntry) {
        withAnimation {
            context.delete(entry)
            try? context.save()
        }
        pendingDelete = nil
    }
}

private struct FloatingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
