import Foundation

enum Formatters {
    private static func dateFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    static let monthTitle = dateFormatter("yyyy年M月")
    static let monthShort = dateFormatter("M月")
    static let yearTitle = dateFormatter("yyyy年")
    static let dayHeader = dateFormatter("M月d日 EEEE")
    static let dayKey = dateFormatter("M/d")
    static let csvDate = dateFormatter("yyyy-MM-dd")
    static let fileMonth = dateFormatter("yyyy-MM")
    static let fileYear = dateFormatter("yyyy")

    private static let currency: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.currencySymbol = "¥"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    static func money(_ value: Double) -> String {
        currency.string(from: NSNumber(value: value)) ?? "¥0.00"
    }

    static func money(cents: Int) -> String {
        money(Double(cents) / 100)
    }

    static func amountText(cents: Int, kind: EntryKind) -> String {
        let sign = kind == .expense ? "-" : "+"
        return sign + money(cents: cents)
    }

    static func axisMoney(_ value: Double) -> String {
        if value >= 10000 {
            return String(format: "%.1f万", value / 10000)
        }
        return String(format: "%.0f", value)
    }

    static func cents(from text: String) -> Int? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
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
}

enum DateRange {
    static func monthInterval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .month, for: date) ?? DateInterval(start: date, duration: 0)
    }

    static func yearInterval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .year, for: date) ?? DateInterval(start: date, duration: 0)
    }

    static func adding(months: Int, to date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .month, value: months, to: date) ?? date
    }

    static func adding(years: Int, to date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .year, value: years, to: date) ?? date
    }

    static func isCurrentMonth(_ date: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: .now, toGranularity: .month)
    }

    static func isCurrentYear(_ date: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: .now, toGranularity: .year)
    }
}
