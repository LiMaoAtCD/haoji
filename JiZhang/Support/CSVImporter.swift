import Foundation
import SwiftData

struct CSVImportRow {
    let date: Date
    let kind: EntryKind
    let categoryName: String?
    let amountCents: Int
    let note: String
}

struct CSVImportPreview {
    let fileName: String
    let rows: [CSVImportRow]
    let invalidCount: Int
    let skippedDuplicates: Int
    let newCategoryLabels: [String]

    var expenseTotal: Int {
        rows.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amountCents }
    }

    var incomeTotal: Int {
        rows.filter { $0.kind == .income }.reduce(0) { $0 + $1.amountCents }
    }
}

struct CSVImportResult {
    let inserted: Int
    let createdCategories: Int
    let skippedDuplicates: Int
}

enum CSVImportError: LocalizedError {
    case unreadable
    case emptyFile
    case missingColumns

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "无法读取这个文件，请确认它是 CSV 或文本文件。"
        case .emptyFile:
            return "文件是空的，没有找到可导入的记录。"
        case .missingColumns:
            return "没有找到「日期」「金额」等列，请使用本 App 导出的 CSV 格式。"
        }
    }
}

enum CSVImporter {
    // MARK: - 读取文件

    static func parseFile(at url: URL) throws -> (rows: [CSVImportRow], invalid: Int) {
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else { throw CSVImportError.emptyFile }
        return try parse(decode(data))
    }

    private static func decode(_ data: Data) throws -> String {
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        // Excel 在中文系统下可能另存为 GBK/GB18030
        let gb18030 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        if let text = String(data: data, encoding: gb18030) {
            return text
        }
        throw CSVImportError.unreadable
    }

    // MARK: - 解析 CSV

    static func parse(_ rawContent: String) throws -> (rows: [CSVImportRow], invalid: Int) {
        var content = rawContent
        if content.hasPrefix("\u{FEFF}") { content.removeFirst() }
        let table = splitRows(content)
        guard !table.isEmpty else { throw CSVImportError.emptyFile }

        let header = table[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let hasHeader = header.contains(where: { $0.contains("日期") })
            && header.contains(where: { $0.contains("金额") })

        var dateIndex = 0
        var kindIndex = 1
        var categoryIndex = 2
        var amountIndex = 3
        var noteIndex = 4
        var firstDataRow = 0

        if hasHeader {
            firstDataRow = 1
            dateIndex = -1
            kindIndex = -1
            categoryIndex = -1
            amountIndex = -1
            noteIndex = -1
            for (index, title) in header.enumerated() {
                if title.contains("日期") {
                    dateIndex = index
                } else if title.contains("类型") {
                    kindIndex = index
                } else if title.contains("分类") {
                    categoryIndex = index
                } else if title.contains("金额") {
                    amountIndex = index
                } else if title.contains("备注") {
                    noteIndex = index
                }
            }
            guard dateIndex >= 0, amountIndex >= 0 else { throw CSVImportError.missingColumns }
        }

        var rows: [CSVImportRow] = []
        var invalid = 0

        for raw in table.dropFirst(firstDataRow) {
            guard raw.count > max(dateIndex, amountIndex),
                  let date = parseDate(value(raw, dateIndex)),
                  let cents = parseCents(value(raw, amountIndex))
            else {
                invalid += 1
                continue
            }

            let kindText = value(raw, kindIndex).trimmingCharacters(in: .whitespacesAndNewlines)
            let kind: EntryKind
            if let parsed = parseKind(kindText) {
                kind = parsed
            } else if kindIndex >= 0 {
                invalid += 1
                continue
            } else {
                kind = .expense
            }

            var categoryName: String?
            let rawCategory = value(raw, categoryIndex).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rawCategory.isEmpty, rawCategory != "未分类" {
                categoryName = rawCategory
            }

            let note = value(raw, noteIndex).trimmingCharacters(in: .whitespacesAndNewlines)
            rows.append(CSVImportRow(date: date, kind: kind, categoryName: categoryName, amountCents: cents, note: note))
        }

        guard !rows.isEmpty || invalid > 0 else { throw CSVImportError.emptyFile }
        return (rows, invalid)
    }

    private static func splitRows(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = content.startIndex

        while index < content.endIndex {
            let character = content[index]
            if inQuotes {
                if character == "\"" {
                    let next = content.index(after: index)
                    if next < content.endIndex, content[next] == "\"" {
                        field.append("\"")
                        index = content.index(after: next)
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(character)
                }
            } else if character == "\"" {
                inQuotes = true
            } else if character == "," {
                row.append(field)
                field = ""
            } else if character == "\n" || character == "\r" {
                if character == "\r" {
                    let next = content.index(after: index)
                    if next < content.endIndex, content[next] == "\n" {
                        index = next
                    }
                }
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            } else {
                field.append(character)
            }
            index = content.index(after: index)
        }

        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }

        return rows.filter { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
    }

    private static func value(_ row: [String], _ index: Int) -> String {
        guard index >= 0, index < row.count else { return "" }
        return row[index]
    }

    private static let dateFormatters: [DateFormatter] = {
        ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd", "yyyy/MM/dd HH:mm:ss", "yyyy/MM/dd", "yyyy.MM.dd", "yyyy年M月d日"]
            .map { format in
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.calendar = Calendar(identifier: .gregorian)
                formatter.timeZone = .current
                formatter.dateFormat = format
                return formatter
            }
    }()

    private static func parseDate(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        for formatter in dateFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static func parseKind(_ text: String) -> EntryKind? {
        guard !text.isEmpty else { return nil }
        if text.contains("收入") { return .income }
        if text.contains("支出") { return .expense }
        let lower = text.lowercased()
        if lower.contains("income") { return .income }
        if lower.contains("expense") { return .expense }
        return nil
    }

    private static func parseCents(_ text: String) -> Int? {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = cleaned
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
        if cleaned.hasPrefix("+") {
            cleaned.removeFirst()
        } else if cleaned.hasPrefix("-") {
            cleaned.removeFirst()
        }
        guard !cleaned.isEmpty,
              let decimal = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              decimal > 0
        else { return nil }

        var raw = decimal * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .plain)
        guard !rounded.isNaN, rounded < Decimal(999_999_999_999) else { return nil }
        return NSDecimalNumber(decimal: rounded).intValue
    }

    // MARK: - 去重与预览

    private static func dayStart(_ date: Date) -> Date {
        Calendar.current.startOfDay(for: date)
    }

    private static func key(for row: CSVImportRow) -> String {
        "\(dayStart(row.date).timeIntervalSinceReferenceDate)|\(row.kind.rawValue)|\(row.categoryName ?? "未分类")|\(row.amountCents)|\(row.note)"
    }

    private static func key(for entry: LedgerEntry) -> String {
        "\(dayStart(entry.date).timeIntervalSinceReferenceDate)|\(entry.kindRaw)|\(entry.categoryName)|\(entry.amountCents)|\(entry.note.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    private static func categoryKey(kind: EntryKind, name: String) -> String {
        "\(kind.rawValue)|\(name.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    @MainActor
    static func makePreview(
        rows: [CSVImportRow],
        invalid: Int,
        fileName: String,
        context: ModelContext
    ) -> CSVImportPreview {
        let existingEntries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        let existingKeys = Set(existingEntries.map { key(for: $0) })

        var kept: [CSVImportRow] = []
        var skipped = 0
        for row in rows {
            if existingKeys.contains(key(for: row)) {
                skipped += 1
            } else {
                kept.append(row)
            }
        }

        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        let existingCategoryKeys = Set(categories.map { categoryKey(kind: $0.kind, name: $0.name) })

        var planned: [String: String] = [:]
        for row in kept {
            guard let name = row.categoryName else { continue }
            let key = categoryKey(kind: row.kind, name: name)
            if !existingCategoryKeys.contains(key), planned[key] == nil {
                planned[key] = "\(row.kind.title) · \(name)"
            }
        }

        return CSVImportPreview(
            fileName: fileName,
            rows: kept,
            invalidCount: invalid,
            skippedDuplicates: skipped,
            newCategoryLabels: Array(planned.values)
        )
    }

    // MARK: - 写入

    @MainActor
    static func apply(_ rows: [CSVImportRow], context: ModelContext) -> CSVImportResult {
        var categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        let existingEntries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        let existingKeys = Set(existingEntries.map { key(for: $0) })

        var categoryLookup: [String: LedgerCategory] = [:]
        for category in categories {
            categoryLookup[categoryKey(kind: category.kind, name: category.name)] = category
        }

        var inserted = 0
        var created = 0
        var skipped = 0

        for row in rows {
            if existingKeys.contains(key(for: row)) {
                skipped += 1
                continue
            }

            var category: LedgerCategory?
            if let name = row.categoryName {
                let key = categoryKey(kind: row.kind, name: name)
                if let existing = categoryLookup[key] {
                    category = existing
                } else {
                    let preset = preset(for: name, kind: row.kind)
                    let maxOrder = categories.filter { $0.kind == row.kind }.map(\.sortOrder).max() ?? -1
                    let newCategory = LedgerCategory(
                        name: name,
                        icon: preset?.icon ?? "tag.fill",
                        colorHex: preset?.hex ?? "9AA0A6",
                        kind: row.kind,
                        sortOrder: maxOrder + 1
                    )
                    context.insert(newCategory)
                    categories.append(newCategory)
                    categoryLookup[key] = newCategory
                    created += 1
                    category = newCategory
                }
            }

            context.insert(LedgerEntry(
                amountCents: row.amountCents,
                kind: row.kind,
                date: row.date,
                note: row.note,
                category: category
            ))
            inserted += 1
        }

        if inserted > 0 || created > 0 {
            try? context.save()
        }
        return CSVImportResult(inserted: inserted, createdCategories: created, skippedDuplicates: skipped)
    }

    private static func preset(for name: String, kind: EntryKind) -> PresetCategories.Preset? {
        let presets = kind == .expense ? PresetCategories.expensePresets : PresetCategories.incomePresets
        return presets.first { $0.name == name }
    }
}
