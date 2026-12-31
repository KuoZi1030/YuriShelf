import Foundation

/// 過濾書店分類頁／搜尋頁混入的非書籍周邊商品（拼圖、壓克力立牌、鑰匙圈、掛軸、徽章、資料夾等）。
public enum NonBookFilter {
    private static let merchandiseKeywords: [String] = [
        "拼圖", "壓克力", "立牌", "鑰匙圈", "吊飾", "掛軸", "掛畫", "掛物",
        "海報", "徽章", "胸章", "別針", "資料夾", "l夾", "滑鼠墊", "桌墊",
        "電競墊", "抱枕", "枕套", "毛毯", "法蘭絨毯", "毛巾", "浴巾", "手帕",
        "馬克杯", "保溫杯", "水壺", "杯墊", "帆布袋", "提袋", "購物袋", "托特包",
        "收納包", "收納盒", "卡套", "票卡夾", "證件套", "明信片組", "透卡",
        "色紙", "貼紙組", "公仔", "模型", "景品", "黏土人", "手辦", "玩偶",
        "娃娃", "布偶", "t恤", "痛t", "痛包", "短t", "長t", "帽t", "連帽", "外套", "帽子",
        "折疊傘", "雨傘", "週邊", "周邊", "精品", "角川精品", "御守", "後背包", "束口",
        "手機殼", "行動電源", "流沙磚", "拍立得", "金屬書籤", "無框畫", "布掛畫",
        "雙面壓克力", "壓克力磚", "造型悠遊卡", "一卡通", "悠遊卡", "眼鏡布", "應援扇",
        "零錢包", "飄帶", "手環", "頸繩", "掛繩", "證件帶", "(原作)", "（原作）",
        "孔內紙", "活頁紙", "筆記本", "便利貼", "原子筆", "自動鉛筆", "中性筆",
        "螢光筆", "鋼筆", "墨水", "橡皮擦", "修正帶", "立可帶", "膠帶", "剪刀",
        "美工刀", "計算機", "筆袋", "鉛筆盒", "訂書機", "長尾夾", "迴紋針",
        "信封", "信紙", "膠水", "口紅膠", "文件夾", "檔案夾", "孔夾"
    ]

    private static let variantMarkerPattern = #"(?:[A-Za-z]\s*款|\(綜\)|（綜）|[(（]\s*(?:XS|S|M|L|XL|XXL|2XL|F)\s*[)）])"#

    /// 判斷商品標題或出版社／作者標記是否為非書籍周邊商品。
    public static func isNonBook(title: String, publisher: String = "", author: String = "") -> Bool {
        let lower = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerPub = publisher.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let lowerAuthor = author.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if lowerPub.contains("精品") || lowerAuthor.contains("精品") {
            return true
        }
        guard !lower.isEmpty else { return false }

        if merchandiseKeywords.contains(where: { lower.contains($0) }) {
            return true
        }

        if let regex = try? NSRegularExpression(pattern: variantMarkerPattern, options: []),
           regex.firstMatch(in: title, options: [], range: NSRange(title.startIndex..<title.endIndex, in: title)) != nil {
            return true
        }

        return false
    }
}
