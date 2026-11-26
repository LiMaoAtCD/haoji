import SwiftUI

enum Theme {
    static let accent = Color(hex: "2BA784")
    static let expense = Color(hex: "EF5B45")
    static let income = Color(hex: "23A26D")
    static let uncategorized = Color(hex: "9AA0A6")

    static let heroGradient = LinearGradient(
        colors: [Color(hex: "124534"), Color(hex: "1E8A68")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let palette: [String] = [
        "2BA784", "4A90E2", "8E7CF5", "E86A92", "F5A623", "EF5B45",
        "45C2C2", "F7B500", "5AC8FA", "E58B5B", "6C8EBF", "9AA0A6"
    ]

    static let cardBackground = Color(.secondarySystemGroupedBackground)
    static let pageBackground = Color(.systemGroupedBackground)
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((value & 0xFF0000) >> 16) / 255
            g = Double((value & 0x00FF00) >> 8) / 255
            b = Double(value & 0x0000FF) / 255
        } else {
            r = 0.6; g = 0.6; b = 0.6
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
