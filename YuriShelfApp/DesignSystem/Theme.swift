import SwiftUI

/// 規格 1.3 視覺設計系統：深暖炭黑底 ＋ 奶油白高對比強調／文字 ＋ 低飽和玫瑰粉強調色。
public enum YuriTheme {
    // 背景色階（深暖炭黑，貼合 Muse 視覺質感）
    public static let background = Color(hex: 0x141211)
    public static let surface = Color(hex: 0x1E1B19)
    public static let surfaceElevated = Color(hex: 0x292522)
    public static let border = Color(hex: 0x36302C)

    // 文字與奶油白高亮色階
    public static let textPrimary = Color(hex: 0xF5F0E8)
    public static let textSecondary = Color(hex: 0xABA199)
    public static let textTertiary = Color(hex: 0x7D746D)

    // 低飽和玫瑰粉強調色
    public static let accent = Color(hex: 0xC98C9B)
    public static let accentSoft = Color(hex: 0xC98C9B).opacity(0.16)
    public static let accentBorder = Color(hex: 0xC98C9B).opacity(0.45)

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

/// 規格 10：輕微按鈕按壓回饋（140ms，尊重系統減少動態效果）。
struct YuriPressButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        PressBody(configuration: configuration, scale: scale)
    }

    private struct PressBody: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let configuration: Configuration
        let scale: CGFloat

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? scale : 1.0)
                .opacity(configuration.isPressed ? 0.88 : 1.0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
        }
    }
}

/// Muse 風格極簡漏斗篩選圖示（全 iOS 版本相容）。
struct FunnelIcon: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.10, y: h * 0.14))
        path.addLine(to: CGPoint(x: w * 0.90, y: h * 0.14))
        path.addLine(to: CGPoint(x: w * 0.58, y: h * 0.50))
        path.addLine(to: CGPoint(x: w * 0.58, y: h * 0.86))
        path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.78))
        path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.50))
        path.closeSubpath()
        return path
    }
}
