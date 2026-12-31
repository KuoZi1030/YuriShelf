import SwiftUI

/// 規格 2.1 視覺設計系統：深暖灰／炭黑底 ＋ 奶油白主要文字 ＋ 低飽和玫瑰粉強調色。
public enum YuriTheme {
    // 背景色階
    public static let background = Color(hex: 0x1A1718)
    public static let surface = Color(hex: 0x252122)
    public static let surfaceElevated = Color(hex: 0x2F2A2C)
    public static let border = Color(hex: 0x3D3537)

    // 文字色階（奶油白為主）
    public static let textPrimary = Color(hex: 0xF6EFEA)
    public static let textSecondary = Color(hex: 0xB5AAA4)
    public static let textTertiary = Color(hex: 0x867B76)

    // 低飽和玫瑰粉強調色
    public static let accent = Color(hex: 0xD88C9A)
    public static let accentSoft = Color(hex: 0xD88C9A).opacity(0.16)
    public static let accentBorder = Color(hex: 0xD88C9A).opacity(0.38)

    // 語意色（低飽和、和諧融入暖炭灰底）
    public static let success = Color(hex: 0x7EB890)
    public static let warning = Color(hex: 0xD9A86C)
    public static let danger = Color(hex: 0xD46B70)

    // 微動畫規範（150ms–280ms，尊重系統減少動態效果）
    public static func standardAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.22)
    }

    public static func springAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86)
    }

    public static func fastAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.16)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// 統一的次要標籤膠囊樣式（不溢出、簡潔）。
struct YuriPillTag: View {
    let text: String
    var color: Color = YuriTheme.accent
    var background: Color = YuriTheme.accentSoft

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
            .lineLimit(1)
    }
}
