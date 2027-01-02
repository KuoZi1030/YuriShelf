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

/// 3 款底色氛圍（同時提供深／淺雙模式協調底色）。
public enum YuriSurfaceMood: String, CaseIterable, Identifiable, Codable {
    case warm = "warm"
    case pure = "pure"
    case midnight = "midnight"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .warm: return L("溫潤書房")
        case .pure: return L("極簡純粹")
        case .midnight: return L("靜謐暮色")
        }
    }

    public var subtitle: String {
        switch self {
        case .warm: return L("暖炭灰／奶油紙")
        case .pure: return L("純黑 OLED／純白")
        case .midnight: return L("午夜藍黑／冷霧紙")
        }
    }

    public var darkBackgroundHex: UInt32 {
        switch self {
        case .warm: return 0x141211
        case .pure: return 0x000000
        case .midnight: return 0x10141D
        }
    }

    public var darkSurfaceHex: UInt32 {
        switch self {
        case .warm: return 0x1E1B19
        case .pure: return 0x141416
        case .midnight: return 0x181E2B
        }
    }

    public var darkElevatedHex: UInt32 {
        switch self {
        case .warm: return 0x292522
        case .pure: return 0x202024
        case .midnight: return 0x22293A
        }
    }

    public var darkBorderHex: UInt32 {
        switch self {
        case .warm: return 0x36302C
        case .pure: return 0x2C2C30
        case .midnight: return 0x2E374B
        }
    }

    public var lightBackgroundHex: UInt32 {
        switch self {
        case .warm: return 0xF7F2EB
        case .pure: return 0xF8F8FA
        case .midnight: return 0xEFF3F8
        }
    }

    public var lightSurfaceHex: UInt32 {
        switch self {
        case .warm: return 0xFFFFFF
        case .pure: return 0xFFFFFF
        case .midnight: return 0xFCFDFE
        }
    }

    public var lightElevatedHex: UInt32 {
        switch self {
        case .warm: return 0xEFE8DE
        case .pure: return 0xEEEEF2
        case .midnight: return 0xE3E9F1
        }
    }

    public var lightBorderHex: UInt32 {
        switch self {
        case .warm: return 0xE2D8CC
        case .pure: return 0xE1E1E7
        case .midnight: return 0xD2DBE7
        }
    }
}

/// 8 款低飽和文青強調色主題（深淺雙色模式皆精心調校對比度）。
public enum YuriAccentTheme: String, CaseIterable, Identifiable, Codable {
    case rose = "rose"
    case lavender = "lavender"
    case sage = "sage"
    case milkTea = "milkTea"
    case slateBlue = "slateBlue"
    case terracotta = "terracotta"
    case camellia = "camellia"
    case graphite = "graphite"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rose: return L("玫瑰粉")
        case .lavender: return L("霧紫薰衣草")
        case .sage: return L("鼠尾草綠")
        case .milkTea: return L("暖奶茶金")
        case .slateBlue: return L("海霧藍")
        case .terracotta: return L("赤陶琥珀")
        case .camellia: return L("山茶梅紅")
        case .graphite: return L("暮影銀灰")
        }
    }

    public var darkHex: UInt32 {
        switch self {
        case .rose: return 0xC98C9B
        case .lavender: return 0xA99AC9
        case .sage: return 0x8EB39D
        case .milkTea: return 0xC9A682
        case .slateBlue: return 0x89A7C2
        case .terracotta: return 0xD18E78
        case .camellia: return 0xC87A8E
        case .graphite: return 0xABA9B2
        }
    }

    public var lightHex: UInt32 {
        switch self {
        case .rose: return 0xB86F82
        case .lavender: return 0x7E6EA8
        case .sage: return 0x5A886D
        case .milkTea: return 0xA67B51
        case .slateBlue: return 0x52789A
        case .terracotta: return 0xB5684F
        case .camellia: return 0xA84E68
        case .graphite: return 0x62606B
        }
    }

    public var adaptiveColor: Color {
        Color.adaptive(darkHex: darkHex, lightHex: lightHex)
    }

    public var swatchColor: Color {
        Color(hex: darkHex)
    }
}

/// 語意字級規格（統一走使用者所選字體，確保全 App 切換字體有明顯變化）。
public enum YuriTextStyle {
    case title
    case title3
    case headline
    case subheadline
    case body
    case caption
    case caption2

    public var pointSize: CGFloat {
        switch self {
        case .title: return 26
        case .title3: return 20
        case .headline: return 17
        case .subheadline: return 15
        case .body: return 16
        case .caption: return 12.5
        case .caption2: return 11
        }
    }

    public var defaultWeight: Font.Weight {
        switch self {
        case .title, .title3: return .bold
        case .headline: return .semibold
        default: return .regular
        }
    }
}

/// 全域視覺設計系統：支援深暖炭灰／純黑 OLED／午夜藍黑 × 奶油書房／純白 × 8 款低飽和強調色與真自訂字體。
public enum YuriTheme {
    public static var activeAccentTheme: YuriAccentTheme = {
        if let raw = UserDefaults.standard.string(forKey: "yuri.accentTheme"),
           let saved = YuriAccentTheme(rawValue: raw) {
            return saved
        }
        return .rose
    }()

    public static var activeSurfaceMood: YuriSurfaceMood = {
        if let raw = UserDefaults.standard.string(forKey: "yuri.surfaceMood"),
           let saved = YuriSurfaceMood(rawValue: raw) {
            return saved
        }
        return .warm
    }()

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

    public static func font(_ style: YuriTextStyle, weight: Font.Weight? = nil) -> Font {
        activeFont.font(size: style.pointSize, weight: weight ?? style.defaultWeight)
    }

    // 背景色階（依底色氛圍動態切換）
    public static var background: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkBackgroundHex, lightHex: activeSurfaceMood.lightBackgroundHex)
    }
    public static var surface: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkSurfaceHex, lightHex: activeSurfaceMood.lightSurfaceHex)
    }
    public static var surfaceElevated: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkElevatedHex, lightHex: activeSurfaceMood.lightElevatedHex)
    }
    public static var border: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkBorderHex, lightHex: activeSurfaceMood.lightBorderHex)
    }

    // 浮動毛玻璃與彈窗專用層次色
    public static var dockGlassTint: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkSurfaceHex, darkAlpha: 0.74, lightHex: activeSurfaceMood.lightSurfaceHex, lightAlpha: 0.84)
    }
    public static var popupGlassTint: Color {
        Color.adaptive(darkHex: activeSurfaceMood.darkSurfaceHex, darkAlpha: 0.90, lightHex: activeSurfaceMood.lightSurfaceHex, lightAlpha: 0.94)
    }
    public static let glassBorder = Color.adaptive(darkHex: 0xFFFFFF, darkAlpha: 0.12, lightHex: 0x241E1B, lightAlpha: 0.09)

    // 文字色階
    public static let textPrimary = Color.adaptive(darkHex: 0xF5F0E8, lightHex: 0x241E1B)
    public static let textSecondary = Color.adaptive(darkHex: 0xABA199, lightHex: 0x6A5F58)
    public static let textTertiary = Color.adaptive(darkHex: 0x7D746D, lightHex: 0x998D85)

    // 強調色（依使用者選擇的低飽和配色即時切換）
    public static var accent: Color { activeAccentTheme.adaptiveColor }
    public static var accentSoft: Color { activeAccentTheme.adaptiveColor.opacity(0.15) }
    public static var accentBorder: Color { activeAccentTheme.adaptiveColor.opacity(0.45) }
    public static let onAccent = Color.adaptive(darkHex: 0x141211, lightHex: 0xFFFFFF)

    // 語意色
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

private struct YuriAppearanceTokenKey: EnvironmentKey {
    static let defaultValue: String = ""
}

extension EnvironmentValues {
    var yuriAppearanceToken: String {
        get { self[YuriAppearanceTokenKey.self] }
        set { self[YuriAppearanceTokenKey.self] = newValue }
    }
}

private struct YuriFontModifier: ViewModifier {
    @Environment(\.yuriAppearanceToken) private var appearanceToken
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        let _ = appearanceToken
        content.font(YuriTheme.font(size: size, weight: weight))
    }
}

/// 統一的高質感卡片修飾器：深淺模式自適應底色、細緻描邊與柔和立體陰影。
struct YuriCardSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.yuriAppearanceToken) private var appearanceToken
    var cornerRadius: CGFloat = 14
    var isHighlighted: Bool = false
    var highlightColor: Color? = nil

    func body(content: Content) -> some View {
        let _ = appearanceToken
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

    func yuriFont(_ style: YuriTextStyle, weight: Font.Weight? = nil) -> some View {
        modifier(YuriFontModifier(size: style.pointSize, weight: weight ?? style.defaultWeight))
    }

    func yuriFont(size: CGFloat, weight: Font.Weight = .regular) -> some View {
        modifier(YuriFontModifier(size: size, weight: weight))
    }
}

private struct YuriScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// 輕量捲動偵測探針：置於 ScrollView 頂端即可偵測上下滑動（位移 >= 24pt），觸發底部毛玻璃導覽膠囊向右收合為圓球。
struct YuriScrollDockProbe: View {
    let coordinateSpaceName: String
    var isDisabled: Bool = false
    let onScrolled: () -> Void

    @State private var anchorY: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: YuriScrollOffsetPreferenceKey.self,
                value: proxy.frame(in: .named(coordinateSpaceName)).minY
            )
        }
        .frame(height: 0.1)
        .onPreferenceChange(YuriScrollOffsetPreferenceKey.self) { minY in
            guard !isDisabled else {
                anchorY = minY
                return
            }
            if let anchor = anchorY {
                if abs(minY - anchor) >= 24 {
                    anchorY = minY
                    onScrolled()
                }
            } else {
                anchorY = minY
            }
        }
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

/// 統一的次要標籤膠囊樣式（自動套用目前語言自訂字體）。
struct YuriPillTag: View {
    let text: String
    var color: Color? = nil
    var background: Color? = nil

    var body: some View {
        Text(text)
            .yuriFont(.caption2, weight: .medium)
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
