import SwiftUI
import SwiftData
import Charts

struct StatsView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case month = "月账单"
        case year = "年账单"

        var id: String { rawValue }
    }

    private struct CategorySlice: Identifiable {
        let id: String
        let name: String
        let color: Color
        let amount: Int
    }

    private struct MonthlyBar: Identifiable {
        let month: Int
        let kind: EntryKind
        let amount: Double

        var id: String { "\(month)-\(kind.rawValue)" }
    }

    @Query(sort: \LedgerEntry.date) private var entries: [LedgerEntry]

    @State private var mode: Mode = .month
    @State private var monthAnchor: Date = .now
    @State private var yearAnchor: Date = .now
    @State private var selectedKind: EntryKind = .expense

    private var interval: DateInterval {
        mode == .month
            ? DateRange.monthInterval(containing: monthAnchor)
            : DateRange.yearInterval(containing: yearAnchor)
    }

    private var periodEntries: [LedgerEntry] {
        entries.filter { interval.contains($0.date) }
    }

    private var periodTitle: String {
        mode == .month
            ? Formatters.monthTitle.string(from: monthAnchor)
            : Formatters.yearTitle.string(from: yearAnchor)
    }

    private var periodShort: String {
        mode == .month
            ? Formatters.monthShort.string(from: monthAnchor)
            : "全年"
    }

    private var totalExpense: Int {
        periodEntries.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amountCents }
    }

    private var totalIncome: Int {
        periodEntries.filter { $0.kind == .income }.reduce(0) { $0 + $1.amountCents }
    }

    private var slices: [CategorySlice] {
        let filtered = periodEntries.filter { $0.kind == selectedKind }
        let grouped = Dictionary(grouping: filtered) { $0.category?.id }
        return grouped.map { key, list in
            CategorySlice(
                id: key?.uuidString ?? "uncategorized",
                name: list.first?.categoryName ?? "未分类",
                color: list.first?.categoryColor ?? Theme.uncategorized,
                amount: list.reduce(0) { $0 + $1.amountCents }
            )
        }
        .sorted { $0.amount > $1.amount }
    }

    private var selectedTotal: Int {
        slices.reduce(0) { $0 + $1.amount }
    }

    private var canGoForward: Bool {
        let calendar = Calendar.current
        switch mode {
        case .month:
            return calendar.compare(monthAnchor, to: .now, toGranularity: .month) == .orderedAscending
        case .year:
            return calendar.compare(yearAnchor, to: .now, toGranularity: .year) == .orderedAscending
        }
    }

    private var averageMonths: Int {
        let calendar = Calendar.current
        if calendar.isDate(yearAnchor, equalTo: .now, toGranularity: .year) {
            return max(calendar.component(.month, from: .now), 1)
        }
        return 12
    }

    private var monthlyAverageExpense: Int {
        totalExpense / max(averageMonths, 1)
    }

    private var yearBars: [MonthlyBar] {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: yearAnchor)
        var expenseTotals = [Int](repeating: 0, count: 13)
        var incomeTotals = [Int](repeating: 0, count: 13)

        for entry in entries where calendar.component(.year, from: entry.date) == year {
            let month = calendar.component(.month, from: entry.date)
            guard (1...12).contains(month) else { continue }
            if entry.kind == .expense {
                expenseTotals[month] += entry.amountCents
            } else {
                incomeTotals[month] += entry.amountCents
            }
        }

        var bars: [MonthlyBar] = []
        for month in 1...12 {
            bars.append(MonthlyBar(month: month, kind: .expense, amount: Double(expenseTotals[month]) / 100))
            bars.append(MonthlyBar(month: month, kind: .income, amount: Double(incomeTotals[month]) / 100))
        }
        return bars
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("账单周期", selection: $mode) {
                        ForEach(Mode.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    PeriodSwitcher(
                        title: periodTitle,
                        canGoBack: true,
                        canGoForward: canGoForward,
                        onBack: goBack,
                        onForward: goForward
                    )
                    .padding(.horizontal, 4)

                    summaryCard

                    if mode == .year {
                        trendCard
                    }

                    categoryCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(Theme.pageBackground)
            .navigationTitle("账单")
        }
    }

    private var summaryCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                summaryColumn(title: "\(periodShort)支出", value: totalExpense, color: Theme.expense)
                verticalDivider
                summaryColumn(title: "收入", value: totalIncome, color: Theme.income)
                verticalDivider
                summaryColumn(title: "结余", value: totalIncome - totalExpense, color: .primary)
            }
            if mode == .year {
                Divider()
                HStack {
                    Text("月均支出")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(Formatters.money(cents: monthlyAverageExpense))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardBackground))
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Color(.separator))
            .frame(width: 0.5, height: 32)
    }

    private func summaryColumn(title: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(Formatters.money(cents: value))
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("分类占比")
                    .font(.headline)
                Spacer()
                kindChips
            }

            if slices.isEmpty {
                emptyDonut
            } else {
                ZStack {
                    Chart(slices) { slice in
                        SectorMark(
                            angle: .value("金额", slice.amount),
                            innerRadius: .ratio(0.62),
                            angularInset: 2
                        )
                        .foregroundStyle(slice.color)
                        .cornerRadius(4)
                    }
                    .chartLegend(.hidden)
                    .frame(height: 200)

                    VStack(spacing: 2) {
                        Text("\(selectedKind.title)合计")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Formatters.money(cents: selectedTotal))
                            .font(.headline)
                            .monospacedDigit()
                    }
                }

                VStack(spacing: 12) {
                    ForEach(slices) { slice in
                        sliceRow(slice)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardBackground))
    }

    private var kindChips: some View {
        HStack(spacing: 6) {
            ForEach(EntryKind.allCases) { item in
                Button {
                    // 不加 withAnimation：圆环图扇区身份整体更换，动画过渡会导致颜色闪烁
                    selectedKind = item
                } label: {
                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(selectedKind == item ? item.color.opacity(0.16) : Color(.tertiarySystemFill))
                        )
                        .foregroundStyle(selectedKind == item ? item.color : Color.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy, value: selectedKind)
    }

    private var emptyDonut: some View {
        ZStack {
            Circle()
                .strokeBorder(Color(.tertiarySystemFill), style: StrokeStyle(lineWidth: 18, dash: [6, 6]))
                .frame(width: 156, height: 156)
            Text("暂无\(selectedKind.title)记录")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 200)
    }

    private func sliceRow(_ slice: CategorySlice) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(slice.color)
                .frame(width: 10, height: 10)
            Text(slice.name)
                .font(.subheadline)
            Spacer()
            Text(percentage(slice))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Text(Formatters.money(cents: slice.amount))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
        }
    }

    private func percentage(_ slice: CategorySlice) -> String {
        guard selectedTotal > 0 else { return "0.0%" }
        let value = Double(slice.amount) / Double(selectedTotal) * 100
        return String(format: "%.1f%%", value)
    }

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("月度趋势")
                    .font(.headline)
                Spacer()
                legendDot(title: "支出", color: Theme.expense)
                legendDot(title: "收入", color: Theme.income)
            }

            Chart(yearBars) { bar in
                BarMark(
                    x: .value("月份", bar.month),
                    y: .value("金额", bar.amount)
                )
                .foregroundStyle(by: .value("类型", bar.kind.title))
                .position(by: .value("类型", bar.kind.title))
                .cornerRadius(2)
            }
            .chartForegroundStyleScale(["支出": Theme.expense, "收入": Theme.income])
            .chartXAxis {
                AxisMarks(values: [1, 3, 5, 7, 9, 11, 12]) { value in
                    AxisGridLine().foregroundStyle(Color.clear)
                    AxisTick().foregroundStyle(Color.clear)
                    AxisValueLabel {
                        if let month = value.as(Int.self) {
                            Text("\(month)月")
                                .font(.caption2)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(Formatters.axisMoney(amount))
                                .font(.caption2)
                        }
                    }
                }
            }
            .chartLegend(.hidden)
            .frame(height: 190)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardBackground))
    }

    private func legendDot(title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func goBack() {
        withAnimation(.snappy) {
            if mode == .month {
                monthAnchor = DateRange.adding(months: -1, to: monthAnchor)
            } else {
                yearAnchor = DateRange.adding(years: -1, to: yearAnchor)
            }
        }
    }

    private func goForward() {
        guard canGoForward else { return }
        withAnimation(.snappy) {
            if mode == .month {
                monthAnchor = DateRange.adding(months: 1, to: monthAnchor)
            } else {
                yearAnchor = DateRange.adding(years: 1, to: yearAnchor)
            }
        }
    }
}
