import Foundation
import SwiftData

struct BackupDocument: Codable {
    struct CategoryRecord: Codable {
        var name: String
        var icon: String
        var colorHex: String
        var kind: String
        var sortOrder: Int
    }

    struct EntryRecord: Codable {
        var amountCents: Int
        var kind: String
        var date: Date
        var note: String
        var createdAt: Date
        var categoryName: String?
        var categoryKind: String?
    }

    var version: Int
    var createdAt: Date
    /// 年度备份记录的年份；手动导出全量文件与旧版备份为 nil
    var year: Int?
    var categories: [CategoryRecord]
    var entries: [EntryRecord]
}

struct BackupRestoreResult {
    let entries: Int
    let categories: Int
}

enum BackupError: LocalizedError {
    case invalidFile
    case emptyBackup
    case unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return "无法识别这个文件，请选择本 App 导出的 JSON 备份。"
        case .emptyBackup:
            return "这个备份文件里没有任何记录。"
        case .unsupportedVersion:
            return "备份文件版本不受支持，请更新 App 后再试。"
        }
    }
}

enum BackupService {
    static let autoBackupEnabledKey = "jizhang.autoBackup.enabled.v1"
    static let snapshotFolderName = "备份"
    static let yearlyFilePrefix = "好记备份-"

    private static let folderBookmarkKey = "jizhang.backupFolder.bookmark.v1"
    private static let folderNameKey = "jizhang.backupFolder.name.v1"
    private static let lastBackupKey = "jizhang.backup.lastDate.v1"
    private static let signaturesKey = "jizhang.backup.yearSignatures.v1"

    // MARK: - 设置

    static var autoBackupEnabled: Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: autoBackupEnabledKey) == nil { return true }
        return defaults.bool(forKey: autoBackupEnabledKey)
    }

    static var lastBackupAt: Date? {
        UserDefaults.standard.object(forKey: lastBackupKey) as? Date
    }

    static var backupFolderName: String? {
        UserDefaults.standard.string(forKey: folderNameKey)
    }

    // MARK: - 编解码

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    @MainActor
    static func makeDocument(entries: [LedgerEntry], categories: [LedgerCategory], year: Int? = nil) -> BackupDocument {
        let categoryRecords = categories
            .sorted { ($0.kindRaw, $0.sortOrder) < ($1.kindRaw, $1.sortOrder) }
            .map {
                BackupDocument.CategoryRecord(
                    name: $0.name,
                    icon: $0.icon,
                    colorHex: $0.colorHex,
                    kind: $0.kindRaw,
                    sortOrder: $0.sortOrder
                )
            }

        let entryRecords = entries
            .sorted { $0.date < $1.date }
            .map {
                BackupDocument.EntryRecord(
                    amountCents: $0.amountCents,
                    kind: $0.kindRaw,
                    date: $0.date,
                    note: $0.note,
                    createdAt: $0.createdAt,
                    categoryName: $0.category?.name,
                    categoryKind: $0.category?.kindRaw
                )
            }

        return BackupDocument(version: 1, createdAt: .now, year: year, categories: categoryRecords, entries: entryRecords)
    }

    @MainActor
    static func makeBackupData(context: ModelContext) throws -> Data? {
        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        guard !entries.isEmpty else { return nil }
        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        return try encoder.encode(makeDocument(entries: entries, categories: categories))
    }

    static func decode(_ data: Data) throws -> BackupDocument {
        do {
            return try decoder.decode(BackupDocument.self, from: data)
        } catch {
            throw BackupError.invalidFile
        }
    }

    // MARK: - 年度备份文件

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    private static func year(of date: Date) -> Int {
        calendar.component(.year, from: date)
    }

    private static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var snapshotFolderURL: URL {
        documentsURL.appendingPathComponent(snapshotFolderName, isDirectory: true)
    }

    static var currentYear: Int {
        year(of: .now)
    }

    static func yearlyName(for year: Int) -> String {
        "\(yearlyFilePrefix)\(year).json"
    }

    static func fullExportName(for date: Date) -> String {
        "\(yearlyFilePrefix)\(dayFormatter.string(from: date)).json"
    }

    static func snapshotURLs() -> [URL] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: snapshotFolderURL,
            includingPropertiesForKeys: nil
        ) else { return [] }
        return items
            .filter { url in
                let name = url.lastPathComponent
                guard name.hasPrefix(yearlyFilePrefix), url.pathExtension == "json" else { return false }
                let yearPart = name.dropFirst(yearlyFilePrefix.count).dropLast(".json".count)
                return yearPart.count == 4 && yearPart.allSatisfy(\.isNumber)
            }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    // MARK: - 外部文件夹（iCloud Drive 等）

    static func setBackupFolder(_ url: URL) throws {
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: folderBookmarkKey)
        UserDefaults.standard.set(url.lastPathComponent, forKey: folderNameKey)
    }

    static func clearBackupFolder() {
        UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
        UserDefaults.standard.removeObject(forKey: folderNameKey)
    }

    private static func resolvedBackupFolder() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: folderBookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else {
            clearBackupFolder()
            return nil
        }
        if stale, let refreshed = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(refreshed, forKey: folderBookmarkKey)
        }
        return url
    }

    // MARK: - 自动备份

    /// 按年份拆分写入，只重写内容有变化的年份；返回是否真的写了新文件。
    @MainActor
    @discardableResult
    static func performAutoBackup(context: ModelContext, force: Bool = false) -> Bool {
        guard force || autoBackupEnabled else { return false }

        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        guard !entries.isEmpty else { return false }
        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []

        let entriesByYear = Dictionary(grouping: entries, by: { year(of: $0.date) })
        var signatures = storedSignatures()

        let folder = resolvedBackupFolder()
        let accessed = folder?.startAccessingSecurityScopedResource() ?? false
        defer { if let folder, accessed { folder.stopAccessingSecurityScopedResource() } }

        var wrote = false
        var signaturesChanged = false

        for (year, yearEntries) in entriesByYear.sorted(by: { $0.key > $1.key }) {
            let document = makeDocument(entries: yearEntries, categories: categories, year: year)
            var comparable = document
            comparable.createdAt = Date(timeIntervalSince1970: 0)
            guard let signature = try? encoder.encode(comparable),
                  let data = try? encoder.encode(document) else { continue }

            let key = String(year)
            let changed = signatures[key] != signature

            let localURL = snapshotFolderURL.appendingPathComponent(yearlyName(for: year))
            var localOK = true
            if changed || !FileManager.default.fileExists(atPath: localURL.path) {
                if !FileManager.default.fileExists(atPath: snapshotFolderURL.path) {
                    try? FileManager.default.createDirectory(at: snapshotFolderURL, withIntermediateDirectories: true)
                }
                localOK = write(data, to: localURL)
                if localOK { wrote = true }
            }

            var externalOK = true
            if let folder {
                let externalURL = folder.appendingPathComponent(yearlyName(for: year))
                if changed || !FileManager.default.fileExists(atPath: externalURL.path) {
                    externalOK = write(data, to: externalURL)
                    if externalOK { wrote = true }
                }
            }

            // 只有所有目标都写入成功才记录签名，避免失败后下次跳过
            if localOK && externalOK, signatures[key] != signature {
                signatures[key] = signature
                signaturesChanged = true
            }
        }

        if signaturesChanged {
            UserDefaults.standard.set(signatures, forKey: signaturesKey)
        }
        if wrote {
            UserDefaults.standard.set(Date.now, forKey: lastBackupKey)
        }
        return wrote
    }

    private static func storedSignatures() -> [String: Data] {
        guard let raw = UserDefaults.standard.dictionary(forKey: signaturesKey) else { return [:] }
        var result: [String: Data] = [:]
        for (key, value) in raw {
            if let data = value as? Data { result[key] = data }
        }
        return result
    }

    private static func write(_ data: Data, to url: URL) -> Bool {
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 恢复

    /// 备份文件涉及的年份：年度文件取标注年份，全量文件取记录日期所在年份。
    static func affectedYears(for document: BackupDocument) -> [Int] {
        var years = Set(document.entries.map { year(of: $0.date) })
        if let year = document.year { years.insert(year) }
        return years.sorted()
    }

    @MainActor
    static func restore(_ document: BackupDocument, context: ModelContext) throws -> BackupRestoreResult {
        guard document.version <= 1 else { throw BackupError.unsupportedVersion }
        guard !document.entries.isEmpty || !document.categories.isEmpty else {
            throw BackupError.emptyBackup
        }

        let years = Set(affectedYears(for: document))
        for entry in (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? [] where years.contains(year(of: entry.date)) {
            context.delete(entry)
        }

        var categoryLookup: [String: LedgerCategory] = [:]
        for category in (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? [] {
            categoryLookup["\(category.kindRaw)|\(category.name)"] = category
        }
        for record in document.categories {
            let key = "\(record.kind)|\(record.name)"
            if let existing = categoryLookup[key] {
                existing.icon = record.icon
                existing.colorHex = record.colorHex
                existing.sortOrder = record.sortOrder
                continue
            }
            let category = LedgerCategory(
                name: record.name,
                icon: record.icon,
                colorHex: record.colorHex,
                kind: EntryKind(rawValue: record.kind) ?? .expense,
                sortOrder: record.sortOrder
            )
            context.insert(category)
            categoryLookup[key] = category
        }

        for record in document.entries {
            let kind = EntryKind(rawValue: record.kind) ?? .expense
            var category: LedgerCategory?
            if let name = record.categoryName {
                category = categoryLookup["\(record.categoryKind ?? record.kind)|\(name)"]
            }
            let entry = LedgerEntry(
                amountCents: record.amountCents,
                kind: kind,
                date: record.date,
                note: record.note,
                category: category
            )
            entry.createdAt = record.createdAt
            context.insert(entry)
        }
        try context.save()

        // 分类由备份恢复，阻止预设分类再次注入
        UserDefaults.standard.set(true, forKey: PresetCategories.seededKey)
        UserDefaults.standard.set(true, forKey: PresetCategories.childPresetKey)

        return BackupRestoreResult(entries: document.entries.count, categories: document.categories.count)
    }
}
