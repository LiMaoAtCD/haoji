import Foundation
import SwiftData

@MainActor
enum SampleData {
    private static let expenseNotes = [
        "午饭", "地铁通勤", "咖啡", "超市采购", "水果", "外卖", "打车",
        "电影票", "话费充值", "买书", "健身房", "朋友聚餐", "奶茶", "早餐", "便利店"
    ]

    static func seedDemoIfEmpty(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<LedgerEntry>())) ?? 0
        guard count == 0 else { return }
        insertDemo(in: context)
    }

    static func insertDemo(in context: ModelContext) {
        let categories = (try? context.fetch(FetchDescriptor<LedgerCategory>())) ?? []
        let expenseCategories = categories.filter { $0.kind == .expense }
        let incomeCategories = categories.filter { $0.kind == .income }
        guard !expenseCategories.isEmpty else { return }

        let calendar = Calendar.current
        let now = Date.now

        for monthOffset in 0..<4 {
            guard let monthDate = calendar.date(byAdding: .month, value: -monthOffset, to: now) else { continue }
            let dayCount = calendar.range(of: .day, in: .month, for: monthDate)?.count ?? 28

            for _ in 0..<Int.random(in: 16...26) {
                var components = calendar.dateComponents([.year, .month], from: monthDate)
                components.day = Int.random(in: 1...dayCount)
                components.hour = Int.random(in: 7...22)
                components.minute = Int.random(in: 0...59)
                guard var date = calendar.date(from: components) else { continue }
                if date > now { date = now }

                let category = expenseCategories.randomElement()
                let cents = Int.random(in: 6...320) * 100 + [0, 50, 80, 90][Int.random(in: 0..<4)]
                context.insert(LedgerEntry(
                    amountCents: cents,
                    kind: .expense,
                    date: date,
                    note: expenseNotes.randomElement() ?? "",
                    category: category
                ))
            }

            if let salary = incomeCategories.first(where: { $0.name == "工资" }) {
                var components = calendar.dateComponents([.year, .month], from: monthDate)
                components.day = 10
                components.hour = 9
                if let date = calendar.date(from: components), date <= now {
                    context.insert(LedgerEntry(
                        amountCents: 1280000,
                        kind: .income,
                        date: date,
                        note: "工资",
                        category: salary
                    ))
                }
            }

            if monthOffset == 1, let bonus = incomeCategories.first(where: { $0.name == "奖金" }) {
                var components = calendar.dateComponents([.year, .month], from: monthDate)
                components.day = 20
                components.hour = 15
                if let date = calendar.date(from: components) {
                    context.insert(LedgerEntry(
                        amountCents: 200000,
                        kind: .income,
                        date: date,
                        note: "季度奖金",
                        category: bonus
                    ))
                }
            }
        }

        try? context.save()
    }

    static func clearEntries(in context: ModelContext) {
        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        for entry in entries {
            context.delete(entry)
        }
        try? context.save()
    }
}
