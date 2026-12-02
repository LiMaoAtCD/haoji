import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    enum Tab: Hashable {
        case entries
        case stats
        case settings
    }

    @State private var selection: Tab

    init() {
        var initial: Tab = .entries
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-tabStats") { initial = .stats }
        if arguments.contains("-tabSettings") { initial = .settings }
        #endif
        _selection = State(initialValue: initial)
    }

    var body: some View {
        TabView(selection: $selection) {
            EntriesView()
                .tag(Tab.entries)
                .tabItem { Label("明细", systemImage: "list.bullet") }

            StatsView()
                .tag(Tab.stats)
                .tabItem { Label("账单", systemImage: "chart.pie.fill") }

            SettingsView()
                .tag(Tab.settings)
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .tint(Theme.accent)
        .task {
            BackupService.performAutoBackup(context: context)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackupService.performAutoBackup(context: context)
            }
        }
    }
}
