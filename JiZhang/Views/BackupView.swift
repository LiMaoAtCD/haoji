import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupView: View {
    @Environment(\.modelContext) private var context

    @AppStorage(BackupService.autoBackupEnabledKey) private var autoBackupEnabled = true
    @State private var lastBackupAt: Date? = BackupService.lastBackupAt
    @State private var snapshotCount = BackupService.snapshotURLs().count
    @State private var folderName: String? = BackupService.backupFolderName

    @State private var showFolderPicker = false
    @State private var showRestorePicker = false
    @State private var shareItem: ExportedFile?
    @State private var alert: BackupAlert?

    private var lastBackupText: String {
        guard let lastBackupAt else { return "从未备份" }
        return Self.displayFormatter.string(from: lastBackupAt)
    }

    var body: some View {
        List {
            Section {
                Toggle("自动备份", isOn: $autoBackupEnabled)

                LabeledContent("上次备份", value: lastBackupText)
                LabeledContent("本机备份", value: "\(snapshotCount) 个年度文件")

                Button {
                    backupNow()
                } label: {
                    Label("立即备份一次", systemImage: "arrow.clockwise")
                }
            } header: {
                Text("自动备份")
            } footer: {
                Text("打开 App 或切到后台时，如果有新记录会自动按年份备份到本机「备份」文件夹（如 \(BackupService.yearlyName(for: BackupService.currentYear))），只重写内容有变化的年份，旧年份文件保持不动。本机备份在删除 App 时会一起消失。")
            }

            Section {
                Button {
                    showFolderPicker = true
                } label: {
                    Label(folderName == nil ? "选择备份文件夹（如 iCloud Drive）" : "更换备份文件夹", systemImage: "folder.badge.plus")
                }

                if let folderName {
                    LabeledContent("自动写入到", value: folderName)
                    Button(role: .destructive) {
                        BackupService.clearBackupFolder()
                        self.folderName = nil
                    } label: {
                        Text("停止写入该文件夹")
                    }
                }
            } header: {
                Text("文件夹同步")
            } footer: {
                Text("进入目标文件夹（例如 iCloud Drive 里的「好记」）后点右上角「打开」选中它。之后每次自动备份都会按年份把「\(BackupService.yearlyFilePrefix)年份.json」写入其中，只更新有变化的年份；删除或重装 App 后需要重新选择。")
            }

            Section {
                Button {
                    shareBackup()
                } label: {
                    Label("导出完整备份文件", systemImage: "square.and.arrow.up")
                }

                Button {
                    showRestorePicker = true
                } label: {
                    Label("从备份文件恢复", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("手动导出与恢复")
            } footer: {
                Text("手动导出生成包含全部年份的单个 JSON 文件，备份含全部记录和分类设置（名称、图标、颜色、排序）。恢复年度文件只替换对应年份的记录，其他年份保留；恢复全量文件会替换备份涉及的年份。也可以在「文件」App → 我的 iPhone → 好记 → \(BackupService.snapshotFolderName) 里找到自动备份并拖到 iCloud Drive 或电脑上。")
            }
        }
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            handleFolderResult(result)
        }
        .fileImporter(
            isPresented: $showRestorePicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleRestoreResult(result)
        }
        .alert(item: $alert) { item in
            switch item {
            case .error(let message):
                return Alert(
                    title: Text("操作失败"),
                    message: Text(message),
                    dismissButton: .default(Text("好"))
                )
            case .success(let message):
                return Alert(
                    title: Text("完成"),
                    message: Text(message),
                    dismissButton: .default(Text("好"))
                )
            case .confirmRestore(let pending):
                return Alert(
                    title: Text("恢复备份？"),
                    message: Text(restoreMessage(for: pending)),
                    primaryButton: .destructive(Text("恢复")) {
                        runRestore(pending)
                    },
                    secondaryButton: .cancel(Text("取消"))
                )
            }
        }
    }

    private func refresh() {
        lastBackupAt = BackupService.lastBackupAt
        snapshotCount = BackupService.snapshotURLs().count
        folderName = BackupService.backupFolderName
    }

    private func showAlert(_ item: BackupAlert) {
        // 等文件选择器 / 确认弹窗完全收起后再弹出，避免被系统忽略
        DispatchQueue.main.async { alert = item }
    }

    private func backupNow() {
        let wrote = BackupService.performAutoBackup(context: context, force: true)
        refresh()
        showAlert(.success(wrote ? "已写入一份新备份。" : "数据没有变化，已有备份就是最新的。"))
    }

    private func shareBackup() {
        do {
            guard let data = try BackupService.makeBackupData(context: context) else {
                showAlert(.error("还没有任何记录，暂时不需要备份。"))
                return
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(BackupService.fullExportName(for: .now))
            try data.write(to: url, options: .atomic)
            shareItem = ExportedFile(url: url)
        } catch {
            showAlert(.error(error.localizedDescription))
        }
    }

    private func handleFolderResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                try BackupService.setBackupFolder(url)
                _ = BackupService.performAutoBackup(context: context)
                refresh()
                showAlert(.success("已选择「\(url.lastPathComponent)」。之后每次自动备份都会把各年份备份写入这个文件夹。"))
            } catch {
                showAlert(.error(error.localizedDescription))
            }
        case .failure(let error):
            showAlert(.error(error.localizedDescription))
        }
    }

    private func handleRestoreResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let document = try BackupService.decode(data)
                showAlert(.confirmRestore(PendingRestore(document: document, fileName: url.lastPathComponent)))
            } catch {
                showAlert(.error(error.localizedDescription))
            }
        case .failure(let error):
            showAlert(.error(error.localizedDescription))
        }
    }

    private func restoreMessage(for pending: PendingRestore) -> String {
        let years = BackupService.affectedYears(for: pending.document)
        let content = "\(pending.document.entries.count) 笔记录、\(pending.document.categories.count) 个分类"
        guard !years.isEmpty else {
            return "将用「\(pending.fileName)」合并分类设置（\(content)），现有记录不变。此操作无法撤销。"
        }
        let yearText = years.map { "\($0) 年" }.joined(separator: "、")
        return "将用「\(pending.fileName)」替换当前 \(yearText) 的记录（备份含 \(content)），其他年份的数据保留。此操作无法撤销。"
    }

    private func runRestore(_ pending: PendingRestore) {
        do {
            let result = try BackupService.restore(pending.document, context: context)
            refresh()
            showAlert(.success("已恢复 \(result.entries) 笔记录、\(result.categories) 个分类。"))
        } catch {
            showAlert(.error(error.localizedDescription))
        }
    }

    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()
}

private struct PendingRestore {
    let document: BackupDocument
    let fileName: String
}

private enum BackupAlert: Identifiable {
    case error(String)
    case success(String)
    case confirmRestore(PendingRestore)

    var id: String {
        switch self {
        case .error(let message): return "error-\(message)"
        case .success(let message): return "success-\(message)"
        case .confirmRestore(let pending): return "restore-\(pending.fileName)"
        }
    }
}
