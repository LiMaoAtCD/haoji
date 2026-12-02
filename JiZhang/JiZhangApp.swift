import SwiftUI
import SwiftData

@main
struct JiZhangApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([LedgerEntry.self, LedgerCategory.self])
        let resolved = Self.makeLocalContainer(schema: schema)
        container = resolved

        PresetCategories.seedIfNeeded(resolved.mainContext)
        PresetCategories.insertChildPresetIfNeeded(resolved.mainContext)

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedDemoData") {
            SampleData.seedDemoIfEmpty(in: resolved.mainContext)
        }
        #endif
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
