import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(\.modelContext) private var context

    @State private var showPicker = false
    @State private var preview: CSVImportPreview?
    @State private var alert: ImportAlert?

    var body: some View {
        List {
            Section {
                Button {
                    showPicker = true
                } label: {
                    Label("选择 CSV 文件", systemImage: "doc.badge.plus")
                }

                if let preview {
                    LabeledContent("已选择", value: preview.fileName)
                }
            } footer: {
                Text("支持本 App 导出的「日期、类型、分类、金额、备注」格式，用 Excel、WPS 另存的 CSV 也能识别。")
            }

            if let preview {
                Section("导入预览") {
                    LabeledContent("可导入记录", value: "\(preview.rows.count) 笔")
                    LabeledContent("支出合计", value: Formatters.money(cents: preview.expenseTotal))
                    LabeledContent("收入合计", value: Formatters.money(cents: preview.incomeTotal))
                    if preview.skippedDuplicates > 0 {
                        LabeledContent("跳过重复", value: "\(preview.skippedDuplicates) 条")
                    }
                    if preview.invalidCount > 0 {
                        LabeledContent("无法识别", value: "\(preview.invalidCount) 行")
                    }
                }

                if !preview.newCategoryLabels.isEmpty {
                    Section("将新增分类") {
                        Text(preview.newCategoryLabels.joined(separator: "、"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button(action: importNow) {
                        Label("导入 \(preview.rows.count) 笔记录", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(preview.rows.isEmpty)
                } footer: {
                    Text("与现有记录完全相同的条目会自动跳过，重复导入同一个文件不会产生重复账单。")
                }
            }
        }
        .navigationTitle("导入账单")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.commaSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { load(url) }
            case .failure(let error):
                preview = nil
                alert = .error(error.localizedDescription)
            }
        }
        .alert(item: $alert) { item in
            switch item {
            case .error(let message):
                return Alert(title: Text("导入失败"), message: Text(message), dismissButton: .default(Text("好")))
            case .success(let message):
                return Alert(title: Text("导入完成"), message: Text(message), dismissButton: .default(Text("好")))
            }
        }
    }

    private func load(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let parsed = try CSVImporter.parseFile(at: url)
            preview = CSVImporter.makePreview(
                rows: parsed.rows,
                invalid: parsed.invalid,
                fileName: url.lastPathComponent,
                context: context
            )
        } catch {
            preview = nil
            alert = .error(error.localizedDescription)
        }
    }

    private func importNow() {
        guard let current = preview else { return }
        let result = CSVImporter.apply(current.rows, context: context)
        preview = nil

        if result.inserted == 0 {
            alert = .success("没有新增记录，这 \(result.skippedDuplicates) 条与现有账单完全相同。")
            return
        }

        var parts = ["共导入 \(result.inserted) 笔记录"]
        if result.createdCategories > 0 {
            parts.append("新增 \(result.createdCategories) 个分类")
        }
        if result.skippedDuplicates > 0 {
            parts.append("跳过 \(result.skippedDuplicates) 条重复记录")
        }
        alert = .success(parts.joined(separator: "，") + "。")
    }
}

private enum ImportAlert: Identifiable {
    case error(String)
    case success(String)

    var id: String {
        switch self {
        case .error(let message): return "error-\(message)"
        case .success(let message): return "success-\(message)"
        }
    }
}
