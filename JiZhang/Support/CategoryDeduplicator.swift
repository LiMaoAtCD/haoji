import Foundation
import SwiftData

@MainActor
enum CategoryDeduplicator {
    /// CloudKit 新设备首次启动时，预设分类可能先于云端数据写入造成重复，
    /// 这里合并「类型 + 名称 + 图标 + 颜色」完全一致的分类，保留有记录的那个。
    static func mergeExactDuplicates(in context: ModelContext) {
        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        guard categories.count > 1 else { return }

        let grouped = Dictionary(grouping: categories) { category in
            [category.kindRaw, category.name, category.icon, category.colorHex].joined(separator: "|")
        }

        var didChange = false
        for group in grouped.values where group.count > 1 {
            let sorted = group.sorted { $0.entries.count > $1.entries.count }
            guard let keeper = sorted.first else { continue }
            for duplicate in sorted.dropFirst() {
                let entries = duplicate.entries
                for entry in entries {
                    entry.category = keeper
                }
                context.delete(duplicate)
                didChange = true
            }
        }

        if didChange {
            try? context.save()
        }
    }
}
