import Foundation
import SwiftData

enum PresetCategories {
    struct Preset {
        let name: String
        let icon: String
        let hex: String
    }

    static let seededKey = "jizhang.didSeedPresetCategories.v1"
    static let childPresetKey = "jizhang.insertedChildPreset.v1"

    static let expensePresets: [Preset] = [
        Preset(name: "餐饮", icon: "fork.knife", hex: "F5A623"),
        Preset(name: "交通", icon: "car.fill", hex: "4A90E2"),
        Preset(name: "购物", icon: "bag.fill", hex: "E86A92"),
        Preset(name: "居住", icon: "house.fill", hex: "8E7CF5"),
        Preset(name: "娱乐", icon: "gamecontroller.fill", hex: "45C2C2"),
        Preset(name: "医疗", icon: "cross.case.fill", hex: "EF5B45"),
        Preset(name: "教育", icon: "book.fill", hex: "6C8EBF"),
        Preset(name: "人情", icon: "gift.fill", hex: "E58B5B"),
        Preset(name: "孩子", icon: "figure.child", hex: "FF9F43"),
        Preset(name: "通讯", icon: "phone.fill", hex: "5AC8FA"),
        Preset(name: "旅行", icon: "airplane", hex: "4C7DF5"),
        Preset(name: "其他", icon: "ellipsis.circle.fill", hex: "9AA0A6")
    ]

    static let incomePresets: [Preset] = [
        Preset(name: "工资", icon: "banknote.fill", hex: "23A26D"),
        Preset(name: "奖金", icon: "star.fill", hex: "F7B500"),
        Preset(name: "兼职", icon: "briefcase.fill", hex: "4A90E2"),
        Preset(name: "理财", icon: "chart.line.uptrend.xyaxis", hex: "45C2A8"),
        Preset(name: "红包", icon: "gift.fill", hex: "EF5B45"),
        Preset(name: "其他", icon: "ellipsis.circle.fill", hex: "9AA0A6")
    ]

    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        let ubiquity = NSUbiquitousKeyValueStore.default

        // 本机或同一 iCloud 账号任意设备已生成过预设，就不重复写入
        if defaults.bool(forKey: seededKey) || ubiquity.bool(forKey: seededKey) {
            return
        }

        let existing = (try? context.fetchCount(FetchDescriptor<LedgerCategory>())) ?? 0
        if existing == 0 {
            for (index, preset) in expensePresets.enumerated() {
                context.insert(LedgerCategory(
                    name: preset.name,
                    icon: preset.icon,
                    colorHex: preset.hex,
                    kind: .expense,
                    sortOrder: index
                ))
            }
            for (index, preset) in incomePresets.enumerated() {
                context.insert(LedgerCategory(
                    name: preset.name,
                    icon: preset.icon,
                    colorHex: preset.hex,
                    kind: .income,
                    sortOrder: index
                ))
            }
            try? context.save()
        }

        defaults.set(true, forKey: seededKey)
        ubiquity.set(true, forKey: seededKey)
        ubiquity.synchronize()
    }

    @MainActor
    static func insertChildPresetIfNeeded(_ context: ModelContext) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: childPresetKey) else { return }

        let existing = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        // 本地还没有任何分类时，说明数据尚未从 iCloud 导入，等云端数据到达即可
        guard !existing.isEmpty else { return }
        let hasChild = existing.contains { $0.kindRaw == EntryKind.expense.rawValue && $0.name == "孩子" }
        if !hasChild {
            let maxOrder = existing.filter { $0.kind == .expense }.map(\.sortOrder).max() ?? -1
            context.insert(LedgerCategory(
                name: "孩子",
                icon: "figure.child",
                colorHex: "FF9F43",
                kind: .expense,
                sortOrder: maxOrder + 1
            ))
            try? context.save()
        }

        defaults.set(true, forKey: childPresetKey)
    }
}
