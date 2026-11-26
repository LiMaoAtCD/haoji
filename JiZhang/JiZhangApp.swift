import SwiftUI
import SwiftData

@main
struct JiZhangApp: App {
    /// iCloud 同步总开关。开启前需要：
    /// 1) 在 Xcode Signing & Capabilities 中添加 iCloud(CloudKit) 能力；
    /// 2) 使用付费开发者账号，确保容器 iCloud.com.limao.haoji 已创建；
    /// 3) 将 CODE_SIGN_ENTITLEMENTS 指回 JiZhang.entitlements，并把这里改为 true。
    /// 配置不完整时容器初始化会失败并自动退回本地存储，不会崩溃。
    private static let cloudSyncEnabled = false

    let container: ModelContainer

    init() {
        let schema = Schema([LedgerEntry.self, LedgerCategory.self])
        let resolved: ModelContainer
        var cloudEnabled = false

        if Self.cloudSyncEnabled,
           let cloudContainer = try? ModelContainer(
               for: schema,
               configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)]
           ) {
            resolved = cloudContainer
            cloudEnabled = true
        } else {
            // 未启用 iCloud（或配置不完整）时使用本地存储，保证 App 可用
            resolved = Self.makeLocalContainer(schema: schema)
        }

        container = resolved
        SyncStatus.shared.configure(cloudEnabled: cloudEnabled)
        PresetCategories.seedIfNeeded(resolved.mainContext)
        PresetCategories.insertChildPresetIfNeeded(resolved.mainContext)

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedDemoData") {
            SampleData.seedDemoIfEmpty(in: resolved.mainContext)
        }
        #endif

        // 等首次云端导入完成后，合并可能重复的预设分类
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            CategoryDeduplicator.mergeExactDuplicates(in: resolved.mainContext)
        }
    }

    private static func makeLocalContainer(schema: Schema) -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("无法初始化数据库: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .modelContainer(container)
        }
    }
}
