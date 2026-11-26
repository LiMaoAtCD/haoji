import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [LedgerEntry]
    @Query private var categories: [LedgerCategory]

    @StateObject private var syncStatus = SyncStatus.shared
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
                        CategoriesView()
                    } label: {
                        Label("分类管理", systemImage: "square.grid.2x2")
                    }
                }

                Section {
                    HStack {
                        Label("iCloud 同步", systemImage: "icloud")
                        Spacer()
                        Text(syncStatus.mode == .cloud ? "已开启" : "仅本机")
                            .foregroundStyle(syncStatus.mode == .cloud ? Color.green : Color.secondary)
                    }

                    Text(syncStatus.mode == .cloud
                         ? "数据保存在你的 iCloud 私有空间：删除或重装 App 后可恢复，登录同一 Apple ID 的其他设备也会自动同步。"
                         : "当前为本地存储模式。iCloud 同步需要付费开发者账号开启 iCloud 能力；在此期间可用「导出账单」把 CSV 存到 iCloud Drive 备份，重装后用「导入账单」恢复。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("数据安全")
                } footer: {
                    Text("同步由系统在后台完成，多设备更新可能有短暂延迟。")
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
