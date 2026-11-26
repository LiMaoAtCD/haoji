import Foundation
import SwiftData
import SwiftUI

enum EntryKind: String, CaseIterable, Identifiable {
    case expense
    case income

    var id: String { rawValue }

    var title: String { self == .expense ? "支出" : "收入" }

    var color: Color { self == .expense ? Theme.expense : Theme.income }
}

// CloudKit 约束：不使用唯一约束，所有属性提供默认值
@Model
final class LedgerCategory {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "tag.fill"
    var colorHex: String = "9AA0A6"
    var kindRaw: String = EntryKind.expense.rawValue
    var sortOrder: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.category)
    var entries: [LedgerEntry] = []

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    var color: Color { Color(hex: colorHex) }

    init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        colorHex: String,
        kind: EntryKind,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.kindRaw = kind.rawValue
        self.sortOrder = sortOrder
    }
}

@Model
final class LedgerEntry {
    var id: UUID = UUID()
    var amountCents: Int = 0
    var kindRaw: String = EntryKind.expense.rawValue
    var date: Date = Date.now
    var note: String = ""
    var createdAt: Date = Date.now
    var category: LedgerCategory?

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    var amount: Double { Double(amountCents) / 100 }
    var categoryName: String { category?.name ?? "未分类" }
    var categoryIcon: String { category?.icon ?? "questionmark.circle.fill" }
    var categoryColor: Color { category?.color ?? Theme.uncategorized }

    init(
        id: UUID = UUID(),
        amountCents: Int,
        kind: EntryKind,
        date: Date = .now,
        note: String = "",
        category: LedgerCategory? = nil
    ) {
        self.id = id
        self.amountCents = amountCents
        self.kindRaw = kind.rawValue
        self.date = date
        self.note = note
        self.createdAt = .now
        self.category = category
    }
}
