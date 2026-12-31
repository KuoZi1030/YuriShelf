import Foundation

/// ISBN-13 正規化、校驗與日版價格條碼排除工具。
public enum ISBNUtility {
    /// 只保留數字字元。
    public static func digitsOnly(_ input: String) -> String {
        String(input.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) })
    }

    /// 判斷是否為日版書籍背面的價格／C-Code 條碼（192 開頭的 13 碼 EAN，不可當作 ISBN）。
    public static func isJapanesePriceBarcode(_ code: String) -> Bool {
        let digits = digitsOnly(code)
        return digits.count == 13 && digits.hasPrefix("192")
    }

    /// 驗證是否為合法的 ISBN-13（978 或 979 開頭且通過 EAN-13 校驗碼）。
    public static func isValidISBN13(_ code: String) -> Bool {
        let digits = digitsOnly(code)
        guard digits.count == 13,
              digits.hasPrefix("978") || digits.hasPrefix("979") else {
            return false
        }
        let values = digits.compactMap { Int(String($0)) }
        guard values.count == 13 else { return false }
        var sum = 0
        for index in 0..<12 {
            sum += values[index] * (index.isMultiple(of: 2) ? 1 : 3)
        }
        let check = (10 - (sum % 10)) % 10
        return check == values[12]
    }

    /// 從多個掃描候選碼（如拍照掃描同時偵測到 ISBN 與日版價格條碼）中挑選唯一合法 ISBN-13。
    public static func pickValidISBN13(from candidates: [String]) -> String? {
        for raw in candidates {
            let digits = digitsOnly(raw)
            if isJapanesePriceBarcode(digits) { continue }
            if isValidISBN13(digits) { return digits }
        }
        return nil
    }

    /// 將 ISBN-10 轉為 ISBN-13（若輸入有效）。
    public static func isbn10To13(_ isbn10: String) -> String? {
        let cleaned = isbn10.uppercased().filter { $0.isNumber || $0 == "X" }
        guard cleaned.count == 10 else { return nil }
        let core = "978" + cleaned.prefix(9)
        let values = core.compactMap { Int(String($0)) }
        guard values.count == 12 else { return nil }
        var sum = 0
        for index in 0..<12 {
            sum += values[index] * (index.isMultiple(of: 2) ? 1 : 3)
        }
        let check = (10 - (sum % 10)) % 10
        return core + String(check)
    }

    /// 判斷是否為台灣常見 ISBN 前綴（978-957 / 978-986 / 978-626）。
    public static func isTaiwanISBN(_ isbn: String) -> Bool {
        let digits = digitsOnly(isbn)
        return digits.hasPrefix("978957")
            || digits.hasPrefix("978986")
            || digits.hasPrefix("978626")
    }
}
