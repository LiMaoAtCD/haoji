import SwiftUI
import SwiftData
import UIKit

struct ExportedFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ExportView: View {
    @Query(sort: \LedgerEntry.date) private var entries: [LedgerEntry]

    @State private var range: ExportRange = .thisMonth
    @State private var shareItem: ExportedFile?
    @State private var errorMessage: String?

    private var filtered: [LedgerEntry] {
        CSVExporter.filter(entries, range: range)
    }

    private var expenseTotal: Int {
        filtered.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amountCents }
    }

    private var incomeTotal: Int {
        filtered.filter { $0.kind == .income }.reduce(0) { $0 + $1.amountCents }
    }

    private var errorAlert: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    var body: some View {
        List {
            Section {
                Picker("范围", selection: $range) {
                    ForEach(ExportRange.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowBackground(Color.clear)
            } header: {
                Text("导出范围")
            }

            Section("内容预览") {
                LabeledContent("记录数", value: "\(filtered.count) 笔")
                LabeledContent("支出合计", value: Formatters.money(cents: expenseTotal))
                LabeledContent("收入合计", value: Formatters.money(cents: incomeTotal))
                LabeledContent("文件名", value: "\(range.fileName).csv")
            }

            Section {
                Button(action: export) {
                    Label("导出 CSV 文件", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .disabled(filtered.isEmpty)
            } footer: {
                Text("CSV 包含「日期、类型、分类、金额、备注」五列，UTF-8 编码，可直接用 Excel、WPS、Numbers 打开，也可以通过微信、邮件分享。")
            }
        }
        .navigationTitle("导出账单")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .alert("导出失败", isPresented: errorAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "请稍后重试")
        }
    }

    private func export() {
        let items = filtered.sorted { $0.date < $1.date }
        guard !items.isEmpty else { return }
        do {
            let url = try CSVExporter.writeTempFile(
                CSVExporter.csv(from: items),
                fileName: "\(range.fileName).csv"
            )
            shareItem = ExportedFile(url: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
