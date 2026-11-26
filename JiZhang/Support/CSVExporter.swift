import Foundation

enum ExportRange: String, CaseIterable, Identifiable {
    case thisMonth
    case thisYear
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thisMonth: return "本月"
        case .thisYear: return "本年"
        case .all: return "全部"
        }
    }

    var fileName: String {
        let now = Date.now
        switch self {
        case .thisMonth: return "记账_\(Formatters.fileMonth.string(from: now))"
        case .thisYear: return "记账_\(Formatters.fileYear.string(from: now))"
        case .all: return "记账_全部"
        }
    }
}

enum CSVExporter {
    static func filter(_ entries: [LedgerEntry], range: ExportRange, reference: Date = .now) -> [LedgerEntry] {
        switch range {
        case .all:
            return entries
        case .thisMonth:
            let interval = DateRange.monthInterval(containing: reference)
            return entries.filter { interval.contains($0.date) }
        case .thisYear:
            let interval = DateRange.yearInterval(containing: reference)
            return entries.filter { interval.contains($0.date) }
        }
    }

    static func csv(from entries: [LedgerEntry]) -> String {
        var rows = ["日期,类型,分类,金额(元),备注"]
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let amount = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), entry.amount)
            let fields = [
                Formatters.csvDate.string(from: entry.date),
                entry.kind.title,
                escape(entry.categoryName),
                amount,
                escape(entry.note)
            ]
            rows.append(fields.joined(separator: ","))
        }
        // UTF-8 BOM 让 Excel / WPS 直接正确识别中文
        return "\u{FEFF}" + rows.joined(separator: "\r\n")
    }

    static func writeTempFile(_ content: String, fileName: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func escape(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
