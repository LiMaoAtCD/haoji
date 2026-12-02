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
    static let maxSnapshots = 14
    static let snapshotFolderName = "备份"
    static let externalFileName = "好记备份.json"

    private static let folderBookmarkKey = "jizhang.backupFolder.bookmark.v1"
    private static let folderNameKey = "jizhang.backupFolder.name.v1"
    private static let lastBackupKey = "jizhang.backup.lastDate.v1"
    private static let signatureKey = "jizhang.backup.lastSignature.v1"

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
    static func makeDocument(entries: [LedgerEntry], categories: [LedgerCategory]) -> BackupDocument {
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

        return BackupDocument(version: 1, createdAt: .now, categories: categoryRecords, entries: entryRecords)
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

    // MARK: - 本机快照

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var snapshotFolderURL: URL {
        documentsURL.appendingPathComponent(snapshotFolderName, isDirectory: true)
    }

    static func snapshotURLs() -> [URL] {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: snapshotFolderURL,
            includingPropertiesForKeys: nil
        ) else { return [] }
        return items
            .filter { $0.lastPathComponent.hasPrefix("好记备份-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func snapshotName(for date: Date) -> String {
        "好记备份-\(dayFormatter.string(from: date)).json"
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

    /// 内容有变化或目标文件缺失时写入；返回是否真的写了新文件。
    @MainActor
    @discardableResult
    static func performAutoBackup(context: ModelContext, force: Bool = false) -> Bool {
        guard force || autoBackupEnabled else { return false }

        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        guard !entries.isEmpty else { return false }
        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []

        let document = makeDocument(entries: entries, categories: categories)
        var comparable = document
        comparable.createdAt = Date(timeIntervalSince1970: 0)
        guard let signature = try? encoder.encode(comparable) else { return false }
        guard let data = try? encoder.encode(document) else { return false }

        let changed = UserDefaults.standard.data(forKey: signatureKey) != signature
        var wrote = false

        let snapshotURL = snapshotFolderURL.appendingPathComponent(snapshotName(for: .now))
        if changed || !FileManager.default.fileExists(atPath: snapshotURL.path) {
            try? FileManager.default.createDirectory(at: snapshotFolderURL, withIntermediateDirectories: true)
            if write(data, to: snapshotURL) { wrote = true }
        }

        if let folder = resolvedBackupFolder() {
            let accessed = folder.startAccessingSecurityScopedResource()
            defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
            let externalURL = folder.appendingPathComponent(externalFileName)
            if changed || !FileManager.default.fileExists(atPath: externalURL.path) {
                if write(data, to: externalURL) { wrote = true }
            }
        }

        pruneSnapshots()
        if wrote {
            UserDefaults.standard.set(Date.now, forKey: lastBackupKey)
            UserDefaults.standard.set(signature, forKey: signatureKey)
        }
        return wrote
    }

    private static func write(_ data: Data, to url: URL) -> Bool {
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private static func pruneSnapshots() {
        let urls = snapshotURLs()
        guard urls.count > maxSnapshots else { return }
        for url in urls.dropFirst(maxSnapshots) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - 恢复

    @MainActor
    static func restore(_ document: BackupDocument, context: ModelContext) throws -> BackupRestoreResult {
        guard document.version <= 1 else { throw BackupError.unsupportedVersion }
        guard !document.entries.isEmpty || !document.categories.isEmpty else {
            throw BackupError.emptyBackup
        }

        for entry in (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? [] {
            context.delete(entry)
        }
        for category in (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? [] {
            context.delete(category)
        }
        try context.save()

        var categoryLookup: [String: LedgerCategory] = [:]
        for record in document.categories {
            let category = LedgerCategory(
                name: record.name,
                icon: record.icon,
                colorHex: record.colorHex,
                kind: EntryKind(rawValue: record.kind) ?? .expense,
                sortOrder: record.sortOrder
            )
            context.insert(category)
            categoryLookup["\(record.kind)|\(record.name)"] = category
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
