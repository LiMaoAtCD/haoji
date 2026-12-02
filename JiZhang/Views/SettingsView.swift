import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [LedgerEntry]
    @Query private var categories: [LedgerCategory]

    @State private var showClearAlert = false
    @State private var showDemoAlert = false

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

                Section {
                    HStack {
                        Label("存储方式", systemImage: "internaldrive")
                        Spacer()
                        Text("仅本机")
                            .foregroundStyle(.secondary)
                    }

                    Text("数据保存在本机。可用「备份与恢复」自动备份到本机或 iCloud Drive 文件夹，也可导出 CSV 存档。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据安全")
                }

                Section {
                    Button {
                        if entries.isEmpty {
                            SampleData.insertDemo(in: context)
                        } else {
                            showDemoAlert = true
                        }
                    } label: {
                        Label("生成示例数据", systemImage: "wand.and.stars")
                    }

                    Button(role: .destructive) {
                        showClearAlert = true
                    } label: {
                        Label("清空所有记录", systemImage: "trash")
                    }
                } header: {
                    Text("演示与清理")
                } footer: {
                    Text("示例数据用于快速预览账单效果，可随时清空。")
                }

                Section("关于") {
                    LabeledContent("记账笔数", value: "\(entries.count)")
                    LabeledContent("分类数量", value: "\(categories.count)")
                    LabeledContent("版本", value: "1.0.0")
                }
            }
            .navigationTitle("我的")
            .alert("清空所有记录？", isPresented: $showClearAlert) {
                Button("清空", role: .destructive) {
                    SampleData.clearEntries(in: context)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将删除本机保存的全部记账记录，分类会保留，此操作无法撤销。")
            }
            .alert("已有记账记录", isPresented: $showDemoAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text("生成示例数据前请先清空现有记录，避免数据混杂。")
            }
        }
    }
}
