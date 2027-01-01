import AudioToolbox
import SwiftUI
import UIKit

/// 外觀模式：深色／淺色／自動跟隨系統。
public enum YuriAppearanceMode: String, CaseIterable, Identifiable, Codable {
    case dark = "dark"
    case light = "light"
    case system = "system"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: return L("深色")
        case .light: return L("淺色")
        case .system: return L("自動")
        }
    }

    public var subtitle: String {
        switch self {
        case .dark: return L("經典深暖炭灰")
        case .light: return L("溫潤奶油書房")
        case .system: return L("跟隨 iOS 外觀")
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

/// 4 款低飽和文青強調色主題（深淺雙色模式皆精心調校對比度）。
public enum YuriAccentTheme: String, CaseIterable, Identifiable, Codable {
    case rose = "rose"
    case lavender = "lavender"
    case sage = "sage"
    case milkTea = "milkTea"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rose: return L("玫瑰粉")
        case .lavender: return L("霧紫薰衣草")
        case .sage: return L("鼠尾草綠")
        case .milkTea: return L("暖奶茶金")
        }
    }

    public var darkHex: UInt32 {
        switch self {
        case .rose: return 0xC98C9B
        case .lavender: return 0xA99AC9
        case .sage: return 0x8EB39D
        case .milkTea: return 0xC9A682
        }
    }

    public var lightHex: UInt32 {
        switch self {
        case .rose: return 0xB86F82
        case .lavender: return 0x7E6EA8
        case .sage: return 0x5A886D
        case .milkTea: return 0xA67B51
        }
    }

    public var adaptiveColor: Color {
        Color.adaptive(darkHex: darkHex, lightHex: lightHex)
    }

    public var swatchColor: Color {
        Color(hex: darkHex)
    }
}

/// 全域視覺設計系統：支援深暖炭灰／溫潤奶油書房雙外觀與 4 款低飽和強調色。
public enum YuriTheme {
    /// 供即時同步更新目前強調色（由 `AppEnvironment` 啟動與變更時同步寫入）。
    public static var activeAccentTheme: YuriAccentTheme = {
        if let raw = UserDefaults.standard.string(forKey: "yuri.accentTheme"),
           let saved = YuriAccentTheme(rawValue: raw) {
            return saved
        }
        return .rose
    }()

    /// 目前啟用的介面語言與字體（由 `AppEnvironment` 同步維護）。
    public static var activeLanguage: YuriAppLanguage = {
        if let raw = UserDefaults.standard.string(forKey: "yuri.appLanguage"),
           let saved = YuriAppLanguage(rawValue: raw) {
            return saved
        }
        return .zhHant
    }()

    public static var activeFont: YuriLanguageFont = .pingfangTC

    /// 依使用者為目前語言挑選的字體動態產生對應字級與粗細的 SwiftUI Font。
    public static func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        activeFont.font(size: size, weight: weight)
    }

    // 背景色階（自適應深色暖炭灰 / 淺色溫潤奶油書房）
    public static let background = Color.adaptive(darkHex: 0x141211, lightHex: 0xF7F2EB)
    public static let surface = Color.adaptive(darkHex: 0x1E1B19, lightHex: 0xFFFFFF)
    public static let surfaceElevated = Color.adaptive(darkHex: 0x292522, lightHex: 0xEFE8DE)
    public static let border = Color.adaptive(darkHex: 0x36302C, lightHex: 0xE2D8CC)

    // 浮動毛玻璃與彈窗專用層次色
    public static let dockGlassTint = Color.adaptive(darkHex: 0x1A1715, darkAlpha: 0.72, lightHex: 0xFFFDF9, lightAlpha: 0.82)
    public static let popupGlassTint = Color.adaptive(darkHex: 0x1E1B19, darkAlpha: 0.88, lightHex: 0xFFFFFF, lightAlpha: 0.92)
    public static let glassBorder = Color.adaptive(darkHex: 0xFFFFFF, darkAlpha: 0.12, lightHex: 0x241E1B, lightAlpha: 0.09)

    // 文字色階
    public static let textPrimary = Color.adaptive(darkHex: 0xF5F0E8, lightHex: 0x241E1B)
    public static let textSecondary = Color.adaptive(darkHex: 0xABA199, lightHex: 0x6A5F58)
    public static let textTertiary = Color.adaptive(darkHex: 0x7D746D, lightHex: 0x998D85)

    // 強調色（依使用者選擇的低飽和配色即時切換）
    public static var accent: Color { activeAccentTheme.adaptiveColor }
    public static var accentSoft: Color { activeAccentTheme.adaptiveColor.opacity(0.15) }
    public static var accentBorder: Color { activeAccentTheme.adaptiveColor.opacity(0.45) }
    /// 強調色實心按鈕上的高對比前景色（深色模式為深炭字、淺色模式為純白字）。
    public static let onAccent = Color.adaptive(darkHex: 0x141211, lightHex: 0xFFFFFF)

    // 語意色（深淺雙模式和諧融入）
    public static let success = Color.adaptive(darkHex: 0x7EB890, lightHex: 0x4E8E63)
    public static let warning = Color.adaptive(darkHex: 0xD9A86C, lightHex: 0xBE843C)
    public static let danger = Color.adaptive(darkHex: 0xD46B70, lightHex: 0xC65359)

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

    public static func gentleSpring(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.85)
    }
}

/// 統一的高質感卡片修飾器：深淺模式自適應底色、細緻描邊與柔和立體陰影。
struct YuriCardSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 14
    var isHighlighted: Bool = false
    var highlightColor: Color? = nil

    func body(content: Content) -> some View {
        let strokeColor: Color = isHighlighted
            ? (highlightColor ?? YuriTheme.accent)
            : YuriTheme.border.opacity(colorScheme == .dark ? 0.65 : 0.8)
        content
            .background(YuriTheme.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: isHighlighted ? 1.35 : 0.75)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.055),
                radius: colorScheme == .dark ? 8 : 7,
                x: 0,
                y: colorScheme == .dark ? 3 : 2.5
            )
    }
}

extension View {
    func yuriCard(cornerRadius: CGFloat = 14, highlighted: Bool = false, highlightColor: Color? = nil) -> some View {
        modifier(YuriCardSurfaceModifier(cornerRadius: cornerRadius, isHighlighted: highlighted, highlightColor: highlightColor))
    }
}

/// 集中式觸覺回饋與掃碼音效管理（尊重系統設定開關 A1 / A2）。
@MainActor
public enum YuriHaptics {
    public static var isEnabled: Bool {
        if UserDefaults.standard.object(forKey: "yuri.hapticsEnabled") == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: "yuri.hapticsEnabled")
    }

    public static var isScanSoundEnabled: Bool {
        UserDefaults.standard.bool(forKey: "yuri.scanSoundEnabled")
    }

    public static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    public static func selection() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    /// 條碼掃描成功回饋：依設定決定震動與書店靜音／提示音。
    public static func scanSuccess() {
        if isEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        if isScanSoundEnabled {
            AudioServicesPlaySystemSound(1057)
        }
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(
        darkHex: UInt32,
        darkAlpha: CGFloat = 1.0,
        lightHex: UInt32,
        lightAlpha: CGFloat = 1.0
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? darkHex : lightHex
            let alpha = isDark ? darkAlpha : lightAlpha
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: alpha)
        })
    }
}

/// 統一的次要標籤膠囊樣式（不溢出、簡潔）。
struct YuriPillTag: View {
    let text: String
    var color: Color? = nil
    var background: Color? = nil

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(color ?? YuriTheme.accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(background ?? YuriTheme.accentSoft, in: Capsule())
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
