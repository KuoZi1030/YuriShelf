import CoreText
import SwiftUI
import UIKit
import YuriShelfCore

/// App 支援的四種顯示語言（預設繁體中文，支援即時免重啟切換）。
public enum YuriAppLanguage: String, CaseIterable, Identifiable, Codable {
    case zhHant = "zh-Hant"
    case zhHans = "zh-Hans"
    case en = "en"
    case ja = "ja"

    public var id: String { rawValue }

    public var nativeName: String {
        switch self {
        case .zhHant: return "繁體中文"
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }

    public var shortTag: String {
        switch self {
        case .zhHant: return "繁中"
        case .zhHans: return "简中"
        case .en: return "EN"
        case .ja: return "日本語"
        }
    }

    public var locale: Locale {
        switch self {
        case .zhHant: return Locale(identifier: "zh-Hant-TW")
        case .zhHans: return Locale(identifier: "zh-Hans-CN")
        case .en: return Locale(identifier: "en-US")
        case .ja: return Locale(identifier: "ja-JP")
        }
    }

    public var defaultFont: YuriLanguageFont {
        switch self {
        case .zhHant: return .pingfangTC
        case .zhHans: return .pingfangSC
        case .en: return .sfPro
        case .ja: return .hiraginoSans
        }
    }

    public var availableFonts: [YuriLanguageFont] {
        switch self {
        case .zhHant: return [.pingfangTC, .songtiTC, .roundedTC, .kaitiTC, .lightTC]
        case .zhHans: return [.pingfangSC, .songtiSC, .roundedSC, .kaitiSC, .lightSC]
        case .en: return [.sfPro, .newYork, .sfRounded, .georgia, .sfMono]
        case .ja: return [.hiraginoSans, .hiraginoMincho, .hiraginoMaru, .lightJA]
        }
    }

    public var sampleTitle: String {
        switch self {
        case .zhHant: return "上伊那牡丹，醉姿如百合 1"
        case .zhHans: return "上伊那牡丹，醉姿如百合 1"
        case .en: return "Bloom Into You Vol. 1"
        case .ja: return "やがて君になる 1"
        }
    }

    public var sampleSubtitle: String {
        switch self {
        case .zhHant: return "深暖炭灰與溫潤紙本質感，收藏每一本心動的百合作品。"
        case .zhHans: return "深暖炭灰与温润纸本质感，收藏每一本心动的百合作品。"
        case .en: return "A calm personal bookshelf crafted for your Yuri manga & light novel collection."
        case .ja: return "落ち着いた書斎の質感で、大切な百合漫画・小説コレクションを美しく管理。"
        }
    }
}

/// App 內建開源字體註冊中心（100% 離線打包於 `YuriShelf.app/Fonts/`，支援可變字體全字重軸）。
public final class BundledFontRegistry {
    private static let lock = NSLock()
    private static var didRegister = false
    private static var postScriptByStem: [String: String] = [:]

    public static func ensureRegistered() {
        lock.lock()
        defer { lock.unlock() }
        guard !didRegister else { return }
        didRegister = true

        var urls: [URL] = []
        if let dirURLs = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") {
            urls.append(contentsOf: dirURLs)
        }
        if let rootURLs = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) {
            urls.append(contentsOf: rootURLs)
        }

        var seen = Set<URL>()
        for url in urls where seen.insert(url).inserted {
            let stem = url.deletingPathExtension().lastPathComponent
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
               let first = descriptors.first,
               let psName = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String {
                postScriptByStem[stem] = psName
            }
        }
    }

    public static var loadedCount: Int {
        ensureRegistered()
        lock.lock()
        defer { lock.unlock() }
        return postScriptByStem.count
    }

    public static func postScriptName(forStem stem: String) -> String? {
        ensureRegistered()
        lock.lock()
        defer { lock.unlock() }
        return postScriptByStem[stem]
    }

    /// 建構支援可變字體（`wght` 軸 300–700）與靜態字體的真實 UIFont。
    public static func makeUIFont(stem: String, size: CGFloat, variableWeight: CGFloat? = nil) -> UIFont? {
        guard let psName = postScriptName(forStem: stem) else { return nil }
        if let wght = variableWeight {
            // 'wght' FourCC = 0x77676874
            let wghtAxis = NSNumber(value: 0x77676874 as UInt32)
            let attrs: [UIFontDescriptor.AttributeName: Any] = [
                .name: psName,
                UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [
                    wghtAxis: NSNumber(value: Double(wght))
                ]
            ]
            let descriptor = UIFontDescriptor(fontAttributes: attrs)
            return UIFont(descriptor: descriptor, size: size)
        }
        return UIFont(name: psName, size: size)
    }
}

/// 各語言精選 100% App 自帶開源字體（SIL OFL 1.1，全離線打包不依賴 iOS 系統字體）。
/// 保留既有 rawValue 以完全相容舊版使用者已儲存的偏好設定。
public enum YuriLanguageFont: String, CaseIterable, Identifiable, Codable {
    // 繁體中文
    case pingfangTC = "pingfangTC"
    case songtiTC = "songtiTC"
    case roundedTC = "roundedTC"
    case lightTC = "lightTC"
    case kaitiTC = "kaitiTC"

    // 简体中文
    case pingfangSC = "pingfangSC"
    case songtiSC = "songtiSC"
    case roundedSC = "roundedSC"
    case lightSC = "lightSC"
    case kaitiSC = "kaitiSC"

    // English
    case sfPro = "sfPro"
    case newYork = "newYork"
    case sfRounded = "sfRounded"
    case avenirNext = "avenirNext"
    case georgia = "georgia"
    case sfMono = "sfMono"

    // 日本語
    case hiraginoSans = "hiraginoSans"
    case hiraginoMincho = "hiraginoMincho"
    case hiraginoMaru = "hiraginoMaru"
    case lightJA = "lightJA"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pingfangTC: return "思源黑體"
        case .songtiTC: return "思源宋體"
        case .roundedTC: return "jf 粉圓體"
        case .kaitiTC: return "霞鶩文楷"
        case .lightTC: return "思源細黑"
        case .pingfangSC: return "思源黑体"
        case .songtiSC: return "思源宋体"
        case .roundedSC: return "温润圆体"
        case .kaitiSC: return "霞鹜文楷"
        case .lightSC: return "思源细黑"
        case .sfPro, .avenirNext: return "Inter"
        case .newYork: return "Lora"
        case .sfRounded: return "Nunito"
        case .georgia: return "Playfair Display"
        case .sfMono: return "JetBrains Mono"
        case .hiraginoSans: return "Zen 角ゴシック"
        case .hiraginoMincho: return "Zen オールド明朝"
        case .hiraginoMaru: return "Zen 丸ゴシック"
        case .lightJA: return "クレー One"
        }
    }

    public var styleHint: String {
        switch self {
        case .pingfangTC: return "Noto Sans TC・俐落均衡"
        case .songtiTC: return "Noto Serif TC・典雅書卷"
        case .roundedTC: return "台灣開源粉圓・溫潤可愛"
        case .kaitiTC: return "手寫楷書韻・輕小說絕配"
        case .lightTC: return "極細輕盈・雜誌畫冊感"
        case .pingfangSC: return "Noto Sans SC・利落均衡"
        case .songtiSC: return "Noto Serif SC・典雅书卷"
        case .roundedSC: return "Zen 丸体笔画・柔和圆润"
        case .kaitiSC: return "手写楷书韵・轻小说绝配"
        case .lightSC: return "极细轻盈・杂志画册感"
        case .sfPro, .avenirNext: return "Clean Geometric Sans"
        case .newYork: return "Warm Editorial Book Serif"
        case .sfRounded: return "Soft Friendly Rounded"
        case .georgia: return "Classic Literary Magazine"
        case .sfMono: return "Crisp Developer Monospace"
        case .hiraginoSans: return "すっきりモダン角ゴ"
        case .hiraginoMincho: return "小説のような上品明朝"
        case .hiraginoMaru: return "やわらかい丸ゴシック"
        case .lightJA: return "教科書・手書き風の繊細さ"
        }
    }

    public var swiftUIDesign: Font.Design {
        switch self {
        case .songtiTC, .songtiSC, .kaitiTC, .kaitiSC, .newYork, .georgia, .hiraginoMincho:
            return .serif
        case .roundedTC, .roundedSC, .sfRounded, .hiraginoMaru:
            return .rounded
        case .sfMono:
            return .monospaced
        case .pingfangTC, .pingfangSC, .lightTC, .lightSC, .sfPro, .avenirNext, .hiraginoSans, .lightJA:
            return .default
        }
    }

    private struct BundledSpec {
        let regularStem: String
        let boldStem: String?
        let isVariableWeight: Bool
        let lightBias: Bool
    }

    private var bundledSpec: BundledSpec {
        switch self {
        case .pingfangTC:
            return BundledSpec(regularStem: "NotoSansTC-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .lightTC:
            return BundledSpec(regularStem: "NotoSansTC-VF", boldStem: nil, isVariableWeight: true, lightBias: true)
        case .songtiTC:
            return BundledSpec(regularStem: "NotoSerifTC-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .roundedTC:
            return BundledSpec(regularStem: "jf-openhuninn-2.1", boldStem: nil, isVariableWeight: false, lightBias: false)
        case .kaitiTC:
            return BundledSpec(regularStem: "LXGWWenKaiTC-Regular", boldStem: nil, isVariableWeight: false, lightBias: false)

        case .pingfangSC:
            return BundledSpec(regularStem: "NotoSansSC-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .lightSC:
            return BundledSpec(regularStem: "NotoSansSC-VF", boldStem: nil, isVariableWeight: true, lightBias: true)
        case .songtiSC:
            return BundledSpec(regularStem: "NotoSerifSC-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .roundedSC:
            return BundledSpec(regularStem: "ZenMaruGothic-Regular", boldStem: "ZenMaruGothic-Bold", isVariableWeight: false, lightBias: false)
        case .kaitiSC:
            return BundledSpec(regularStem: "LXGWWenKaiLite-Regular", boldStem: nil, isVariableWeight: false, lightBias: false)

        case .sfPro, .avenirNext:
            return BundledSpec(regularStem: "Inter-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .newYork:
            return BundledSpec(regularStem: "Lora-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .sfRounded:
            return BundledSpec(regularStem: "Nunito-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .georgia:
            return BundledSpec(regularStem: "PlayfairDisplay-VF", boldStem: nil, isVariableWeight: true, lightBias: false)
        case .sfMono:
            return BundledSpec(regularStem: "JetBrainsMono-VF", boldStem: nil, isVariableWeight: true, lightBias: false)

        case .hiraginoSans:
            return BundledSpec(regularStem: "ZenKakuGothicNew-Regular", boldStem: "ZenKakuGothicNew-Bold", isVariableWeight: false, lightBias: false)
        case .hiraginoMincho:
            return BundledSpec(regularStem: "ZenOldMincho-Regular", boldStem: "ZenOldMincho-Bold", isVariableWeight: false, lightBias: false)
        case .hiraginoMaru:
            return BundledSpec(regularStem: "ZenMaruGothic-Regular", boldStem: "ZenMaruGothic-Bold", isVariableWeight: false, lightBias: false)
        case .lightJA:
            return BundledSpec(regularStem: "KleeOne-Regular", boldStem: nil, isVariableWeight: false, lightBias: false)
        }
    }

    private func uiWeight(from weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }

    private func variableWeightNumber(for uiWeight: UIFont.Weight, lightBias: Bool) -> CGFloat {
        if lightBias {
            if uiWeight.rawValue >= UIFont.Weight.semibold.rawValue { return 450 }
            if uiWeight.rawValue >= UIFont.Weight.medium.rawValue { return 360 }
            return 300
        }
        if uiWeight.rawValue >= UIFont.Weight.bold.rawValue { return 700 }
        if uiWeight.rawValue >= UIFont.Weight.semibold.rawValue { return 600 }
        if uiWeight.rawValue >= UIFont.Weight.medium.rawValue { return 500 }
        if uiWeight.rawValue <= UIFont.Weight.light.rawValue { return 300 }
        return 400
    }

    public func uiFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let spec = bundledSpec
        let isBold = weight.rawValue >= UIFont.Weight.semibold.rawValue
        let stem = (isBold ? spec.boldStem : nil) ?? spec.regularStem
        let varWeight: CGFloat? = spec.isVariableWeight ? variableWeightNumber(for: weight, lightBias: spec.lightBias) : nil
        if let bundled = BundledFontRegistry.makeUIFont(stem: stem, size: size, variableWeight: varWeight) {
            return bundled
        }
        // 僅在開發環境尚未執行 fetch_bundled_fonts.sh 時回退系統字體
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let uiDesign: UIFontDescriptor.SystemDesign = switch swiftUIDesign {
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        default: .default
        }
        if let desc = base.fontDescriptor.withDesign(uiDesign) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }

    public func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font(uiFont(size: size, weight: uiWeight(from: weight)))
    }

    /// 供外層 `.environment(\.font, ...)` 作為預設體系，凡未寫死字級的 Text 皆自動繼承 App 自帶字體。
    public var environmentDefaultFont: Font? {
        font(size: 15, weight: .regular)
    }

    @MainActor
    public func applyNavigationBarTypography() {
        let titleFont = uiFont(size: 17, weight: .semibold)
        let largeFont = uiFont(size: 32, weight: .bold)
        let appearance = UINavigationBar.appearance()
        var titleAttrs = appearance.titleTextAttributes ?? [:]
        titleAttrs[.font] = titleFont
        appearance.titleTextAttributes = titleAttrs

        var largeAttrs = appearance.largeTitleTextAttributes ?? [:]
        largeAttrs[.font] = largeFont
        appearance.largeTitleTextAttributes = largeAttrs
    }
}

// MARK: - Reactive 4-Language Localization Table

public enum YuriL10n {
    public static func string(_ key: String, language: YuriAppLanguage = YuriTheme.activeLanguage) -> String {
        if language == .zhHant {
            return key
        }
        guard let entry = table[key] else {
            return key
        }
        switch language {
        case .zhHant: return key
        case .zhHans: return entry.0
        case .en: return entry.1
        case .ja: return entry.2
        }
    }

    /// tuple order: (简体中文, English, 日本語)
    private static let table: [String: (String, String, String)] = [
        // MARK: App & Tabs & Header
        "百合書架": ("百合书架", "YuriShelf", "百合書架"),
        "百合書架 YuriShelf": ("百合书架 YuriShelf", "YuriShelf", "百合書架 YuriShelf"),
        "我的書架": ("我的书架", "My Shelf", "マイ本棚"),
        "本": ("本", "vols", "冊"),
        "張": ("张", "imgs", "枚"),
        "書架": ("书架", "Shelf", "本棚"),
        "待買清單": ("待买清单", "To-Buy", "購入予定"),
        "購買檢查": ("购买检查", "Check", "購入確認"),
        "價格整理": ("价格整理", "Stats", "価格集計"),
        "系統設定": ("系统设置", "Settings", "システム設定"),
        "我的書架共 %d 本，點一下回到頂部": ("我的书架共 %d 本，点一下回到顶部", "My Shelf: %d volumes. Tap to scroll to top.", "マイ本棚 %d 冊、タップで先頭へ戻る"),

        // MARK: Add Popup Menu
        "購買檢查方式": ("购买检查方式", "Check Method", "確認方法"),
        "加入待買清單": ("加入待买清单", "Add to To-Buy", "購入予定に追加"),
        "加入我的書架": ("加入我的书架", "Add to Bookshelf", "本棚に追加"),
        "關閉新增選單": ("关闭新增菜单", "Close Add Menu", "追加メニューを閉じる"),
        "新增書籍到書架": ("新增书籍到书架", "Add Book to Shelf", "本棚に書籍を追加"),
        "即時掃描": ("实时扫描", "Live Scan", "ライブスキャン"),
        "拍照掃描": ("拍照扫描", "Photo Scan", "写真スキャン"),
        "手動搜尋": ("手动搜索", "Manual Search", "手動検索"),
        "批次掃描": ("批量扫描", "Batch Scan", "連続スキャン"),
        "單獨掃描": ("单独扫描", "Single Scan", "単冊スキャン"),
        "手動添加": ("手动添加", "Manual Entry", "手動登録"),
        "掃描": ("扫描", "Scan", "スキャン"),

        // MARK: Common Actions & BookKind
        "完成": ("完成", "Done", "完了"),
        "取消": ("取消", "Cancel", "キャンセル"),
        "關閉": ("关闭", "Close", "閉じる"),
        "編輯": ("编辑", "Edit", "編集"),
        "刪除": ("删除", "Delete", "削除"),
        "移除": ("移除", "Remove", "削除"),
        "復原": ("撤销", "Undo", "元に戻す"),
        "清除": ("清除", "Clear", "クリア"),
        "還原": ("还原", "Reset", "戻す"),
        "查詢": ("查询", "Lookup", "検索"),
        "檢查": ("检查", "Check", "確認"),
        "加入": ("加入", "Add", "追加"),
        "漫畫": ("漫画", "Manga", "マンガ"),
        "小說": ("小说", "Novel", "小説"),
        "留空": ("留空", "None", "未設定"),
        "類型": ("类型", "Type", "種別"),
        "系列": ("系列", "Series", "シリーズ"),
        "作者": ("作者", "Author", "著者"),
        "出版社": ("出版社", "Publisher", "出版社"),
        "版本": ("版本", "Edition", "仕様・版"),
        "定價": ("定价", "List Price", "定価"),
        "實付價": ("实付价", "Paid Price", "購入額"),
        "出版年份": ("出版年份", "Year", "出版年"),
        "購入通路": ("购入渠道", "Store", "購入先"),
        "購入日期": ("购入日期", "Bought On", "購入日"),
        "自訂標籤": ("自定义标签", "Tags", "タグ"),
        "備註": ("备注", "Notes", "メモ"),
        "內容簡介": ("内容简介", "Synopsis", "あらすじ"),
        "更多操作": ("更多操作", "More Actions", "その他の操作"),

        // MARK: Layered Settings Groups & Subpages (v1.9.0)
        "個人化風格": ("个性化风格", "Personalization", "外観とスタイル"),
        "外觀與色彩搭配": ("外观与色彩搭配", "Theme & Colors", "テーマと配色"),
        "互動與偏好": ("互动与偏好", "Behavior & Controls", "操作と設定"),
        "手勢、掃碼與啟動分頁": ("手势、扫码与启动分页", "Gestures, Scan & Startup", "操作・スキャン・起動タブ"),
        "書庫工具與維護": ("书库工具与维护", "Library Tools & Data", "ツールとデータ管理"),
        "底色氛圍": ("底色氛围", "Surface Mood", "背景の雰囲気"),
        "溫潤書房": ("温润书房", "Warm Study", "書斎ウォーム"),
        "極簡純粹": ("极简纯粹", "Pure Minimal", "ピュア黒／白"),
        "靜謐暮色": ("静谧暮色", "Midnight Slate", "ミッドナイト"),
        "暖炭灰／奶油紙": ("暖炭灰／奶油纸", "Charcoal / Cream", "炭灰／クリーム"),
        "純黑 OLED／純白": ("纯黑 OLED／纯白", "True OLED / White", "純黒OLED／純白"),
        "午夜藍黑／冷霧紙": ("午夜蓝黑／冷雾纸", "Midnight / Mist", "藍黒／ミスト"),

        // MARK: Appearance & 8 Accents
        "外觀模式": ("外观模式", "Appearance", "外観モード"),
        "深色": ("深色", "Dark", "ダーク"),
        "淺色": ("浅色", "Light", "ライト"),
        "自動": ("自动", "Auto", "自動"),
        "經典深暖炭灰": ("经典深暖炭灰", "Warm Charcoal", "ウォームチャコール"),
        "溫潤奶油書房": ("温润奶油书房", "Cream Study", "クリーム書斎"),
        "跟隨 iOS 外觀": ("跟随 iOS 外观", "Match iOS", "システムに合わせる"),
        "強調色主題": ("强调色主题", "Accent Color", "アクセントカラー"),
        "玫瑰粉": ("玫瑰粉", "Rose", "ローズ"),
        "霧紫薰衣草": ("雾紫薰衣草", "Lavender", "ラベンダー"),
        "鼠尾草綠": ("鼠尾草绿", "Sage", "セージ"),
        "暖奶茶金": ("暖奶茶金", "Milk Tea", "ミルクティー"),
        "海霧藍": ("海雾蓝", "Slate Blue", "スレートブルー"),
        "赤陶琥珀": ("赤陶琥珀", "Terracotta", "テラコッタ"),
        "山茶梅紅": ("山茶梅红", "Camellia", "カメリア"),
        "暮影銀灰": ("暮影银灰", "Graphite", "グラファイト"),

        // MARK: Language & Font Settings
        "語言與字體": ("语言与字体", "Language & Font", "言語とフォント"),
        "介面語言": ("界面语言", "App Language", "表示言語"),
        "字體風格（依目前語言獨立記憶）": ("字体风格（按当前语言独立记忆）", "Font Style (Saved per Language)", "フォント（言語ごとに個別記憶）"),
        "字體即時預覽": ("字体实时预览", "Live Font Preview", "フォントプレビュー"),

        // MARK: Sort Orders (v1.9.0)
        "書架排序": ("书架排序", "Sort Order", "並び替え"),
        "預設（系列＋集數）": ("默认（系列＋卷数）", "Default (Series & Vol)", "標準（シリーズ・巻数）"),
        "入書架時間（最新優先）": ("入书架时间（最新优先）", "Recently Added", "追加日（新しい順）"),
        "入書架時間（最早優先）": ("入书架时间（最早优先）", "Oldest Added", "追加日（古い順）"),
        "出版年份（新書優先）": ("出版年份（新书优先）", "Published Year (Newest)", "出版年（新しい順）"),
        "出版年份（舊書優先）": ("出版年份（旧书优先）", "Published Year (Oldest)", "出版年（古い順）"),
        "價格（由高到低）": ("价格（由高到低）", "Price (High to Low)", "価格（高い順）"),
        "價格（由低到高）": ("价格（由低到高）", "Price (Low to High)", "価格（安い順）"),
        "作者名稱": ("作者名称", "Author (A–Z)", "著者名順"),
        "出版社名稱": ("出版社名称", "Publisher (A–Z)", "出版社順"),
        "系列本數（最多優先）": ("系列本数（最多优先）", "Series Size (Most Vols)", "冊数の多いシリーズ順"),

        // MARK: Paid Price, Discounts, Tags & Purchase Records (v1.9.0)
        "實付價 (NT$)": ("实付价 (NT$)", "Paid Price (NT$)", "購入額 (NT$)"),
        "未填則同定價": ("未填则同定价", "Defaults to list price", "未入力は定価扱い"),
        "依定價": ("按定价", "List Price", "定価ベース"),
        "依實付花費": ("按实付花费", "Actual Paid", "実支払ベース"),
        "書庫實際花費": ("书库实际花费", "Total Spent", "実支払総額"),
        "相較定價共省下 %@": ("相较定价共省下 %@", "Saved %@ vs. list price", "定価より %@ お得"),
        "相較定價溢價 %@": ("相较定价溢价 %@", "+%@ over list price", "定価より +%@"),
        "已紀錄實付價 %d 本": ("已记录实付价 %d 本", "Custom paid price on %d vols", "購入額記録済み %d 冊"),
        "快速折扣": ("快速折扣", "Quick Discount", "割引計算"),
        "79 折": ("79 折", "21% Off", "21% OFF"),
        "85 折": ("85 折", "15% Off", "15% OFF"),
        "9 折": ("9 折", "10% Off", "10% OFF"),
        "同定價": ("同定价", "List", "定価"),
        "紀錄購入日期": ("记录购入日期", "Record Purchase Date", "購入日を記録"),
        "輸入自訂標籤後按新增": ("输入自定义标签后按新增", "Add custom tag…", "タグを入力…"),
        "點一下封面可全螢幕高清放大": ("点一下封面可全屏高清放大", "Tap cover for fullscreen zoom", "表紙タップで拡大表示"),
        "雙指縮放・雙擊放大・下滑關閉": ("双指缩放・双击放大・下滑关闭", "Pinch to zoom · Double-tap · Swipe down to close", "ピンチ拡大・ダブルタップ・下スワイプで閉じる"),
        "置頂書籍": ("置顶书籍", "Pin to Top", "ピン留め"),
        "取消置頂": ("取消置顶", "Unpin", "ピン解除"),
        "已置頂《%@》": ("已置顶《%@》", "Pinned \"%@\"", "「%@」をピン留めしました"),
        "已取消置頂《%@》": ("已取消置顶《%@》", "Unpinned \"%@\"", "「%@」のピンを解除しました"),
        "已置頂": ("已置顶", "Pinned", "ピン留め"),

        // MARK: Settings - Interactions / Launch / Cache / Data
        "手勢與互動回饋": ("手势与交互反馈", "Gestures & Feedback", "ジェスチャーとフィードバック"),
        "書架清單左滑快速移除": ("书架列表左滑快速移除", "Swipe Left to Remove", "左スワイプで素早く削除"),
        "僅清單模式生效；左滑到底可直接移除，附 4 秒防誤刪復原提示": ("仅列表模式生效；左滑到底可直接移除，附 4 秒防误删撤销提示", "List view only. Full swipe removes with a 4s undo toast.", "リスト表示のみ有効。左へ大きくスワイプで削除（4秒間取り消し可）"),
        "觸覺震動回饋": ("触觉震动反馈", "Haptic Feedback", "触覚フィードバック"),
        "操作按鈕、翻頁、批量滑選與掃碼成功時給予細微震動": ("操作按钮、翻页、批量滑选与扫码成功时给予细微震动", "Subtle haptics on taps, paging, scrubbing, and scans.", "ボタン操作・ページ送り・連続選択・スキャン時に振動"),
        "掃描條碼提示音": ("扫描条码提示音", "Scanner Beep Sound", "スキャン完了音"),
        "關閉時為書店靜音模式（僅震動不發聲），逛實體書店不怕尷尬": ("关闭时为书店静音模式（仅震动不发声），逛实体书店不怕尴尬", "Turn off for silent bookstore mode (vibrate only).", "オフにすると書店向け静音モード（振動のみ）"),
        "啟動預設分頁": ("启动默认分页", "Default Launch Tab", "起動時のデフォルトタブ"),
        "封面快取與書目補齊": ("封面缓存与书目补齐", "Cover Cache & Metadata", "表紙キャッシュと情報補完"),
        "本機封面 %d 張": ("本地封面 %d 张", "%d Local Covers", "ローカル表紙 %d 枚"),
        "快取與封面合計佔用：%@": ("缓存与封面合计占用：%@", "Total cache & covers: %@", "キャッシュ＆表紙合計：%@"),
        "清除遠端快取": ("清除远程缓存", "Clear Cache", "キャッシュ削除"),
        "已清除遠端圖片快取（保留本機已存封面）。": ("已清除远程图片缓存（保留本地已存封面）。", "Remote image cache cleared (local covers kept).", "リモート画像キャッシュを削除しました（ローカル表紙は保持）。"),
        "若書庫中有缺少封面或內容簡介的書籍，可一鍵重新向台灣書店補齊。": ("若书库中有缺少封面或内容简介的书籍，可一键重新向台湾书店补齐。", "Re-fetch missing covers, synopses, and publication years from Taiwanese bookstores in one tap.", "表紙・あらすじ・出版年が不足している書籍を台湾書店から一括補完します。"),
        "正在補抓書目資料…": ("正在补抓书目资料…", "Enriching metadata…", "書誌情報を補完中…"),
        "一鍵補抓缺失封面與簡介": ("一键补抓缺失封面与简介", "Fetch Missing Covers & Info", "不足している表紙・情報を補完"),
        "書架上所有書籍都已有封面與簡介囉！": ("书架上所有书籍都已有封面与简介啰！", "All books already have covers and metadata!", "すべての本に表紙と情報が揃っています！"),
        "檢查了 %d 本缺漏書籍，成功補齊 %d 本封面或簡介。": ("检查了 %d 本缺漏书籍，成功补齐 %d 本封面或简介。", "Checked %d books and enriched %d.", "%d 冊を確認し、%d 冊の情報を補完しました。"),
        "曬書、備份與版本": ("晒书、备份与版本", "Showcase, Backup & About", "シェア・バックアップ・バージョン"),
        "曬書架分享圖": ("晒书架分享图", "Shelf Showcase Poster", "本棚シェアポスター"),
        "產生高畫質質感書架海報，一鍵存相簿或分享": ("生成高清质感书架海报，一键存相册或分享", "Generate a 3x high-res bookshelf poster to save or share.", "高解像度の本棚ポスターを生成して保存・共有"),
        "完整備份與還原": ("完整备份与还原", "Full Backup & Restore", "バックアップと復元"),
        "匯出書架、待買與封面至檔案／iCloud 雲碟": ("导出书架、待买与封面至文件／iCloud 云盘", "Export shelf, to-buy list, and covers to Files / iCloud.", "本棚・購入予定・表紙をファイル／iCloud へ書き出し"),

        // MARK: Bookshelf Toolbar, Search, Empty, Batch & Context Menu
        "全部書籍": ("全部书籍", "All Books", "すべて表示"),
        "系列分組": ("系列分组", "Group by Series", "シリーズ別"),
        "清單模式": ("列表模式", "List View", "リスト表示"),
        "封面牆模式": ("封面墙模式", "Cover Wall", "表紙ウォール"),
        "批量管理書籍": ("批量管理书籍", "Batch Manage", "一括管理"),
        "封面牆欄數": ("封面墙列数", "Cover Wall Columns", "表紙ウォールの列数"),
        "2 欄（大封面）": ("2 列（大封面）", "2 Columns (Large)", "2 列（大きめ）"),
        "3 欄（標準）": ("3 列（标准）", "3 Columns (Standard)", "3 列（標準）"),
        "4 欄（精簡）": ("4 列（精简）", "4 Columns (Compact)", "4 列（コンパクト）"),
        "書架卡片顯示欄位": ("书架卡片显示字段", "Visible Card Fields", "カード表示項目"),
        "類型標籤（小說／漫畫）": ("类型标签（小说／漫画）", "Type Badge (Manga / Novel)", "種別タグ（マンガ／小説）"),
        "版本文字": ("版本文字", "Edition Text", "仕様テキスト"),
        "特裝／首刷封面角標": ("特装／首刷封面角标", "Special / First-Press Badge", "特装・初回限定バッジ"),
        "定價（NT$）": ("定价（NT$）", "Price (NT$)", "定価（NT$）"),
        "系列折疊": ("系列折叠", "Series Collapse", "シリーズ折りたたみ"),
        "全部展開系列": ("全部展开系列", "Expand All Series", "すべて展開"),
        "全部收合系列": ("全部收起系列", "Collapse All Series", "すべて折りたたむ"),
        "恢復預設顯示": ("恢复默认显示", "Reset to Default", "初期設定に戻す"),
        "書架顯示設定": ("书架显示设置", "Display & Sort", "表示と並び替え"),
        "篩選書籍": ("筛选书籍", "Filter Books", "絞り込み"),
        "關閉搜尋": ("关闭搜索", "Close Search", "検索を閉じる"),
        "搜尋書架": ("搜索书架", "Search Shelf", "本棚を検索"),
        "搜尋書名、系列、作者或 ISBN": ("搜索书名、系列、作者或 ISBN", "Search title, series, author, tag, or ISBN", "タイトル・シリーズ・著者・タグ・ISBN を検索"),
        "清除搜尋": ("清除搜索", "Clear Search", "検索をクリア"),
        "書架還是空的": ("书架還是空的", "Your Bookshelf Is Empty", "本棚はまだ空です"),
        "沒有符合條件的書籍": ("没有符合条件的书籍", "No Matching Books", "条件に一致する本がありません"),
        "清除搜尋與篩選": ("清除搜索与筛选", "Clear Search & Filters", "検索と絞り込みを解除"),
        "%d 本": ("%d 本", "%d vols", "%d 冊"),
        "已選 %d 本": ("已选 %d 本", "%d Selected", "%d 冊選択"),
        "滑動左側可連選": ("滑动左侧可连选", "Drag left edge to select", "左端をなぞって連続選択"),
        "全選": ("全选", "All", "全選択"),
        "取消全選": ("取消全选", "None", "全解除"),
        "整組勾選": ("整组勾选", "Select All", "一括選択"),
        "已選 %d/%d": ("已选 %d/%d", "%d/%d", "%d/%d 選択"),
        "已全選": ("已全选", "Selected", "選択済み"),
        "批量編輯": ("批量编辑", "Batch Edit", "一括編集"),
        "批量刪除": ("批量删除", "Batch Delete", "一括削除"),
        "關閉提示": ("关闭提示", "Dismiss", "閉じる"),
        "複製書名": ("复制书名", "Copy Title", "タイトルをコピー"),
        "已複製書名": ("已复制书名", "Title copied", "タイトルをコピーしました"),
        "複製 ISBN": ("复制 ISBN", "Copy ISBN", "ISBN をコピー"),
        "已複製 ISBN：%@": ("已复制 ISBN：%@", "Copied ISBN: %@", "ISBN をコピーしました：%@"),
        "將第 %d 集加入待買": ("将第 %d 集加入待买", "Add Vol. %d to To-Buy", "第 %d 巻を購入予定に追加"),
        "編輯書籍": ("编辑书籍", "Edit Book", "書籍を編集"),
        "刪除書籍": ("删除书籍", "Delete Book", "書籍を削除"),
        "確定要刪除這本書？": ("确定要删除这本书？", "Delete This Book?", "この本を削除しますか？"),
        "將從書架移除《%@》。": ("将从书架移除《%@》。", "Remove \"%@\" from your bookshelf.", "「%@」を本棚から削除します。"),
        "已移除《%@》": ("已移除《%@》", "Removed \"%@\"", "「%@」を削除しました"),

        // MARK: Batch Edit & Batch Delete & Filter
        "不變更": ("不变更", "Keep", "変更なし"),
        "清除類型": ("清除类型", "Clear", "クリア"),
        "將清除": ("将清除", "Will Clear", "消去"),
        "將修改": ("将修改", "Will Update", "変更"),
        "僅會套用有設定或標記清除的欄位，未變更欄位維持原值。": ("仅会应用有设置或标记清除的字段，未变更字段维持原值。", "Only edited or cleared fields are applied; untouched fields stay unchanged.", "入力または消去を指定した項目のみ更新され、未変更の項目はそのまま維持されます。"),
        "保持原值（例：東立、台灣角川）": ("保持原值（例：东立、台湾角川）", "Keep current (e.g. Kadokawa)", "変更しない（例：東立、台湾角川）"),
        "保持原值（例：塀）": ("保持原值（例：塀）", "Keep current author", "変更しない（例：著者名）"),
        "保持原值（修改後會即時重新分組）": ("保持原值（修改后会实时重新分组）", "Keep current (regroups immediately)", "変更しない（変更後は即座に再分類）"),
        "保持原值（例：首刷限定版）": ("保持原值（例：首刷限定版）", "Keep current (e.g. First-Press)", "変更しない（例：初回限定版）"),
        "保持原值（例：150）": ("保持原值（例：150）", "Keep current (e.g. 150)", "変更しない（例：150）"),
        "定價 (NT$)": ("定价 (NT$)", "List Price (NT$)", "定価 (NT$)"),
        "將清除此欄位": ("将清除此字段", "Field will be cleared", "この項目を消去します"),
        "套用至已選的 %d 本書": ("应用至已选的 %d 本书", "Apply to %d Selected Books", "選択した %d 冊に適用"),
        "批量編輯（已選 %d 本）": ("批量编辑（已选 %d 本）", "Batch Edit (%d)", "一括編集（%d 冊）"),
        "批量刪除確認": ("批量删除确认", "Confirm Batch Delete", "一括削除の確認"),
        "確定要從書架刪除以下 %d 本書？此操作無法復原。": ("确定要从书架删除以下 %d 本书？此操作无法撤销。", "Delete these %d books from your shelf? This cannot be undone.", "以下の %d 冊を本棚から削除しますか？この操作は取り消せません。"),
        "確認刪除（%d 本）": ("确认删除（%d 本）", "Delete (%d)", "削除する（%d 冊）"),
        "篩選（符合 %d 本）": ("筛选（符合 %d 本）", "Filter (%d matches)", "絞り込み（%d 冊）"),
        "清除全部": ("清除全部", "Reset All", "すべて解除"),

        // MARK: Book Detail
        "書籍操作": ("书籍操作", "Book Actions", "書籍メニュー"),
        "上一本": ("上一本", "Previous", "前の本"),
        "下一本": ("下一本", "Next", "次の本"),
        "已經是第一本": ("已经是第一本", "Already at first book", "最初の本です"),
        "已經是最後一本": ("已经是最后一本", "Already at last book", "最後の本です"),
        "來源：%@": ("来源：%@", "Source: %@", "出典：%@"),
        "複製": ("复制", "Copy", "コピー"),
        "已複製": ("已复制", "Copied", "完了"),

        // MARK: Price Summary
        "書庫總定價": ("书库总定价", "Total List Value", "定価総額"),
        "平均每本": ("平均每本", "Avg / Vol", "平均単価"),
        "已計價 %d / %d 本": ("已计价 %d / %d 本", "Priced %d / %d vols", "価格登録済み %d / %d 冊"),
        "各系列小計": ("各系列小计", "By Series", "シリーズ別集計"),
        "%d 系列": ("%d 系列", "%d series", "%d シリーズ"),
        "各出版社小計": ("各出版社小计", "By Publisher", "出版社別集計"),
        "%d 家": ("%d 家", "%d pubs", "%d 社"),
        "定價最高書籍": ("定价最高书籍", "Highest Priced", "高価格ランキング"),
        "無定價清單": ("无定价清单", "Missing Price", "価格未設定"),
        "所有書籍皆已填寫定價": ("所有书籍皆已填写定价", "All books have prices entered", "すべての本に定価が設定されています"),
        "補填定價": ("补填定价", "Set Price", "定価を入力"),
        "收合顯示": ("收起显示", "Show Less", "折りたたむ"),
        "展開全部（共 %d 項）": ("展开全部（共 %d 项）", "Show All (%d)", "すべて表示（全 %d 件）"),

        // MARK: To-Buy
        "我的待買清單": ("我的待买清单", "My To-Buy List", "購入予定リスト"),
        "預估 %@": ("预估 %@", "Est. %@", "合計目安 %@"),
        "待買清單還是空的": ("待买清单还是空的", "To-Buy List Is Empty", "購入予定リストは空です"),
        "點右下角「＋」用批次掃描、單獨掃描或手動加入紀錄想買的書，買到後點左側圓點即可一鍵勾選移入書架": ("点右下角「＋」用批量扫描、单独扫描或手动加入记录想买的书，买到后点左侧圆点即可一键勾选移入书架", "Tap \"+\" to scan or manually add books you plan to buy. Tap the circle once purchased to move them straight to your shelf.", "右下の「＋」からスキャンまたは手動で追加できます。購入後は左の丸をタップするだけで本棚へ移動します。"),
        "移入書架": ("移入书架", "To Shelf", "本棚へ移動"),
        "已買到，移入書架": ("已买到，移入书架", "Purchased — Move to Shelf", "購入済み・本棚へ移動"),
        "確定要移除這本待買書籍？": ("确定要移除这本待买书籍？", "Remove From To-Buy?", "購入予定から削除しますか？"),
        "將從待買清單移除《%@》。": ("将从待买清单移除《%@》。", "Remove \"%@\" from your to-buy list.", "「%@」を購入予定リストから削除します。"),
        "已將《%@》移入書架": ("已将《%@》移入书架", "Moved \"%@\" to shelf", "「%@」を本棚へ移動しました"),
        "購買管道": ("购买渠道", "Where to Buy", "購入先検索"),
        "簡介來源：%@": ("简介来源：%@", "Source: %@", "出典：%@"),
        "載入內容簡介中…": ("载入内容简介中…", "Loading synopsis…", "あらすじを読み込み中…"),
        "台灣書店暫無此書內容簡介": ("台湾书店暂无此书内容简介", "No synopsis available from Taiwanese bookstores.", "台湾書店のあらすじ情報はありません。"),
        "搜尋方式": ("搜索方式", "Search Mode", "検索方法"),
        "搜尋關鍵字：%@": ("搜索关键字：%@", "Query: %@", "検索キーワード：%@"),
        "蝦皮找書": ("虾皮找书", "Search on Shopee TW", "Shopee で検索"),

        // MARK: Purchase Check
        "搜尋": ("搜索", "Search", "検索"),
        "拍照": ("拍照", "Photo", "写真"),
        "輸入書名或 13 碼 ISBN 檢查": ("输入书名或 13 位 ISBN 检查", "Enter title or 13-digit ISBN", "書名または13桁ISBNを入力"),
        "目前無法啟用相機，請改用文字搜尋或拍照掃描": ("目前无法启用相机，请改用文字搜索或拍照扫描", "Camera unavailable. Use text search or photo scan.", "カメラを使用できません。文字検索か写真スキャンをお使いください。"),
        "查詢書庫與台灣書目中…": ("查询书库与台湾书目中…", "Searching library & Taiwan catalogs…", "本棚と台湾書誌を検索中…"),
        "買書前先查一下，不怕重複買": ("买书前先查一下，不怕重复买", "Check Before You Buy", "買う前にチェックして重複防止"),
        "輸入書名或 ISBN 查詢，或點右下角「＋」切換即時掃描、拍照掃描": ("输入书名或 ISBN 查询，或点右下角「＋」切换实时扫描、拍照扫描", "Search by title or ISBN, or tap \"+\" for live barcode & photo scanning.", "書名や ISBN を入力するか、右下の「＋」からスキャン・写真認識できます。"),
        "台灣書目搜尋結果（%d）": ("台湾书目搜索结果（%d）", "Taiwan Catalog Results (%d)", "台湾書誌の検索結果（%d件）"),
        "右滑快速加入待買": ("右滑快速加入待买", "Swipe right to add to To-Buy", "右スワイプで購入予定へ"),
        "已經有了": ("已经有了", "Already Owned", "すでに所持しています"),
        "還沒有這本": ("还没有这本", "Not Owned Yet", "まだ持っていません"),
        "同系列目前無中間缺集": ("同系列目前无中间缺卷", "No missing middle volumes in this series", "このシリーズに抜け巻はありません"),
        "已在待買清單中": ("已在待买清单中", "Already in To-Buy List", "購入予定に追加済み"),
        "加入待買": ("加入待买", "To-Buy", "購入予定へ"),
        "已有": ("已有", "Owned", "所持"),
        "待買中": ("待买中", "To-Buy", "予定"),
        "已加入待買：《%@》": ("已加入待买：《%@》", "Added to To-Buy: \"%@\"", "購入予定に追加：「%@」"),
        "照片中未偵測到有效 ISBN，請重試或輸入書名。": ("照片中未检测到有效 ISBN，请重试或输入書名。", "No valid ISBN detected in photo. Try again or type the title.", "写真から有効な ISBN を検出できませんでした。"),
        "線上查無此 ISBN 書目，書庫中也沒有這本。": ("在线查无此 ISBN 书目，书库中也没有这本。", "ISBN not found online and not in your library.", "この ISBN はオンラインでも本棚でも見つかりませんでした。"),
        "查無相關台灣書目，書庫中亦無相符書籍。": ("查无相关台湾书目，书库中亦无相符书籍。", "No matching books found in Taiwan catalogs or your library.", "該当する台湾書誌・蔵書が見つかりませんでした。"),

        // MARK: BookForm / SingleScan / BatchScan
        "新增書籍": ("新增书籍", "Add Book", "書籍を追加"),
        "編輯待買書籍": ("编辑待买书籍", "Edit To-Buy Book", "購入予定を編集"),
        "儲存變更": ("保存变更", "Save Changes", "変更を保存"),
        "加入書庫": ("加入书库", "Add to Shelf", "本棚に追加"),
        "輸入 13 碼 ISBN": ("输入 13 位 ISBN", "Enter 13-digit ISBN", "13桁のISBNを入力"),
        "書名（不含集數與版本）": ("书名（不含卷数与版本）", "Title (without volume/edition)", "タイトル（巻数・仕様を除く）"),
        "系列名": ("系列名", "Series Name", "シリーズ名"),
        "留空將自動與書名相同": ("留空将自动与书名相同", "Defaults to title if blank", "空欄の場合はタイトルと同じになります"),
        "集數": ("卷数", "Volume", "巻数"),
        "原價": ("原价", "List price", "定価"),
        "更換封面": ("更换封面", "Change Cover", "表紙を変更"),
        "上傳封面": ("上传封面", "Upload Cover", "表紙をアップロード"),
        "移除封面": ("移除封面", "Remove Cover", "表紙を削除"),
        "選填": ("选填", "Optional", "任意"),
        "掃描加入待買": ("扫描加入待买", "Scan to To-Buy", "スキャンして購入予定へ"),
        "掃描 ISBN": ("扫描 ISBN", "Scan ISBN", "ISBN をスキャン"),
        "未授權相機權限": ("未授权相机权限", "Camera Permission Denied", "カメラの権限がありません"),
        "此裝置無法使用相機": ("此设备无法使用相机", "Camera Unavailable", "カメラを利用できません"),
        "可使用下方手動輸入 ISBN 或拍照／相簿辨識條碼": ("可使用下方手动输入 ISBN 或拍照／相册识别条码", "Enter ISBN below or use photo barcode recognition.", "下から手動入力するか、写真スキャンをご利用ください。"),
        "掃不太到嗎？改用拍照掃描": ("扫不太到吗？改用拍照扫描", "Trouble scanning? Try Photo Scan", "読み取りにくい場合は写真スキャンへ"),
        "查詢台灣書目中…": ("查询台湾书目中…", "Looking up Taiwan catalogs…", "台湾書誌を検索中…"),
        "手動輸入 13 碼 ISBN": ("手动输入 13 位 ISBN", "Type 13-digit ISBN", "13桁ISBNを手動入力"),
        "批次掃描加入待買": ("批量扫描加入待买", "Batch Scan to To-Buy", "連続スキャン（購入予定）"),
        "無相機環境：請改用下方手動輸入連續加入": ("无相机环境：请改用下方手动输入连续加入", "No camera available. Enter ISBNs below to queue.", "カメラなし環境：下から ISBN を連続入力できます"),
        "輸入 ISBN 加入批次清單": ("输入 ISBN 加入批量列表", "Enter ISBN to queue", "ISBN を入力してキューに追加"),
        "連續對準條碼即可自動加入待入庫清單": ("连续对准条码即可自动加入待入库列表", "Point at barcodes one by one to build your queue.", "バーコードを連続で映すと自動でリストに追加されます"),
        "加入中…": ("加入中…", "Adding…", "追加中…"),
        "入庫中…": ("入库中…", "Importing…", "登録中…"),
        "全部加入待買（%d 本）": ("全部加入待买（%d 本）", "Add All to To-Buy (%d)", "すべて購入予定に追加（%d 冊）"),
        "全部入庫（%d 本）": ("全部入库（%d 本）", "Import All (%d)", "すべて本棚に登録（%d 冊）"),

        // MARK: Backup & Showcase
        "備份與還原": ("备份与还原", "Backup & Restore", "バックアップと復元"),
        "本機封面": ("本地封面", "Local Covers", "ローカル表紙"),
        "匯出完整備份": ("导出完整备份", "Export Full Backup", "フルバックアップを書き出し"),
        "將書架、待買清單與本機封面打包成單一備份檔，直接存到「檔案」或 iCloud 雲碟。": ("将书架、待买清单与本地封面打包成单一备份文件，直接存到「文件」或 iCloud 云盘。", "Packages your shelf, to-buy list, and local covers into one JSON file for Files or iCloud Drive.", "本棚・購入予定・ローカル表紙を1つのファイルにまとめて保存します。"),
        "正在打包封面與書單…": ("正在打包封面与书单…", "Packaging library & covers…", "表紙とデータを書き出し中…"),
        "一鍵匯出備份檔": ("一键导出备份文件", "Export Backup File", "バックアップを書き出す"),
        "從備份檔還原": ("从备份文件还原", "Restore From Backup", "バックアップから復元"),
        "先預覽備份檔內容，再自由選擇「合併匯入」或「完整覆蓋還原」。": ("先预览备份文件内容，再自由选择「合并导入」或「完整覆盖还原」。", "Preview backup contents first, then choose Merge or Full Replace.", "内容をプレビューしてから「結合」または「完全上書き」を選べます。"),
        "選擇備份檔（.json）": ("选择备份文件（.json）", "Choose Backup File (.json)", "バックアップファイルを選択 (.json)"),
        "合併匯入（推薦）": ("合并导入（推荐）", "Merge (Recommended)", "結合インポート（推奨）"),
        "完整覆蓋": ("完整覆盖", "Replace All", "完全上書き"),
        "完整覆蓋還原": ("完整覆盖还原", "Replace Library", "完全に上書き復元"),
        "確定要完整覆蓋現有書庫？": ("确定要完整覆盖现有书库？", "Replace Entire Library?", "現在の蔵書をすべて上書きしますか？"),
        "此操作會清除目前書架與待買清單，並完全替換為備份檔內的資料。": ("此操作会清除当前书架与待买清单，并完全替换为备份文件内的数据。", "This clears your current shelf and to-buy list and replaces them with the backup.", "現在の本棚と購入予定を削除し、バックアップ内容で置き換えます。"),
        "全部書架": ("全部书架", "All Books", "すべて"),
        "僅漫畫": ("仅漫画", "Manga Only", "マンガのみ"),
        "僅小說": ("仅小说", "Novels Only", "小説のみ"),
        "深暖炭黑": ("深暖炭黑", "Warm Dark", "ウォームダーク"),
        "玫瑰暮光": ("玫瑰暮光", "Rose Twilight", "ローズトワイライト"),
        "奶白書房": ("奶白书房", "Cream Studio", "クリーム書斎"),
        "分享圖標題": ("分享图标题", "Poster Title", "ポスタータイトル"),
        "我的百合書架": ("我的百合书架", "My Yuri Bookshelf", "マイ百合本棚"),
        "展示範圍（%d 本）": ("展示范围（%d 本）", "Scope (%d vols)", "表示範囲（%d 冊）"),
        "海報配色風格": ("海报配色风格", "Poster Theme", "ポスター配色"),
        "每列封面數": ("每列封面数", "Covers per Row", "1行あたりの冊数"),
        "%d 欄": ("%d 列", "%d cols", "%d 列"),
        "顯示書名與集數": ("显示书名与卷数", "Show Titles & Volumes", "タイトルと巻数を表示"),
        "顯示特裝／首刷角標": ("显示特装／首刷角标", "Show Special Edition Badges", "特装・限定バッジを表示"),
        "顯示總本數與系列統計": ("显示总本数与系列统计", "Show Total & Series Stats", "冊数とシリーズ数を表示"),
        "儲存到相簿": ("保存到相册", "Save to Photos", "写真に保存"),
        "分享圖片": ("分享图片", "Share Image", "画像を共有"),
        "%d 套系列": ("%d 套系列", "%d series", "%d シリーズ"),
        "尚有 %d 本未填出版年份": ("尚有 %d 本未填出版年份", "%d books missing publication year", "出版年未登録が %d 冊あります"),
        "一鍵補齊年份": ("一键补齐年份", "Auto-Fill Years", "出版年を一括補完"),
        "正在補齊…": ("正在补齐…", "Fetching…", "取得中…"),
        "%@ 年": ("%@ 年", "%@", "%@年"),
        "未填年份": ("未填年份", "No Year", "年未登録"),
        "App 內建離線字體": ("App 内置离线字体", "Bundled Offline Fonts", "アプリ内蔵オフラインフォント"),
        "若書庫中有缺少封面、內容簡介或出版年份的書籍，可一鍵向台灣書店自動補齊。": ("若书库中有缺少封面、内容简介或出版年份的书籍，可一键向台湾书店自动补齐。", "Auto-fetch missing covers, synopses, and publication years from bookstores.", "表紙・あらすじ・出版年が未登録の書籍を自動で一括補完します。"),
        "一鍵補齊缺失封面、簡介與出版年份": ("一键补齐缺失封面、简介与出版年份", "Auto-Fill Missing Metadata", "不足データを一括補完"),
        "已補齊 %d 本書目資料": ("已补齐 %d 本书目资料", "Updated %d books", "%d 冊の書誌データを補完しました"),
        "全部書籍均已具備出版年份": ("全部书籍均已具备出版年份", "All books already have publication years", "すべての書籍に出版年が登録済みです"),
        "展開導覽列": ("展开导航栏", "Expand Navigation Bar", "ナビゲーションを展開"),
        "滑動時收合底部導覽列": ("滑动时收合底部导航栏", "Auto-Collapse Bottom Dock on Scroll", "スクロール時に下部バーを折りたたむ"),
        "上下滑動書架時，底部膠囊自動向右縮成圓球，點一下即可展開": ("上下滑动书架时，底部胶囊自动向右缩成圆球，点一下即可展开", "Shrinks the bottom capsule dock into a right-side orb while scrolling; tap to expand.", "上下スクロール時に下部カプセルを右側の丸ボタンに縮小し、タップで再展開します。"),
    ]
}

public func L(_ key: String) -> String {
    YuriL10n.string(key, language: YuriTheme.activeLanguage)
}

public func Lf(_ key: String, _ args: CVarArg...) -> String {
    let template = YuriL10n.string(key, language: YuriTheme.activeLanguage)
    return String(format: template, locale: YuriTheme.activeLanguage.locale, arguments: args)
}

public extension BookKind {
    var localizedDisplayName: String {
        switch self {
        case .manga: return L("漫畫")
        case .novel: return L("小說")
        case .unknown: return ""
        }
    }
}

public extension LibrarySortOrder {
    var localizedLabel: String {
        L(defaultLabel)
    }
}

/// 統一套用深淺外觀、強調色、語系與自訂字體設計的根視圖修飾器。
struct YuriAppearanceModifier: ViewModifier {
    @ObservedObject var env: AppEnvironment

    func body(content: Content) -> some View {
        let token = "\(env.appearanceMode.rawValue)|\(env.surfaceMood.rawValue)|\(env.accentTheme.rawValue)|\(env.appLanguage.rawValue)|\(env.activeFont.rawValue)|\(env.fontRevision)"
        content
            .preferredColorScheme(env.appearanceMode.colorScheme)
            .tint(YuriTheme.accent)
            .environment(\.locale, env.appLanguage.locale)
            .environment(\.yuriAppearanceToken, token)
            .fontDesign(env.activeFont.swiftUIDesign)
            .environment(\.font, env.activeFont.environmentDefaultFont)
    }
}

extension View {
    func yuriAppearance(_ env: AppEnvironment) -> some View {
        modifier(YuriAppearanceModifier(env: env))
    }
}
