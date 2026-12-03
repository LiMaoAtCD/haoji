import SwiftUI
import SwiftData

struct SettingsView: View {
    @Query private var entries: [LedgerEntry]
    @Query private var categories: [LedgerCategory]

    var body: some View {
        NavigationStack {
            List {
                Section("数据") {
                    NavigationLink {
                        ExportView()
                    } label: {
                        Label("导出账单（CSV）", systemImage: "square.and.arrow.up")
                    }

                    NavigationLink {
                        ImportView()
                    } label: {
                        Label("导入账单（CSV）", systemImage: "square.and.arrow.down")
                    }

                    NavigationLink {
                        BackupView()
                    } label: {
                        Label("备份与恢复", systemImage: "externaldrive.badge.checkmark")
                    }

                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Label("分类管理", systemImage: "square.grid.2x2")
                    }
                }

                Section("关于") {
                    LabeledContent("记账笔数", value: "\(entries.count)")
                    LabeledContent("分类数量", value: "\(categories.count)")
                    LabeledContent("版本", value: "1.0.0")
                }
            }
            .navigationTitle("我的")
        }
    }
}
