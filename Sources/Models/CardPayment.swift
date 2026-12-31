// 角色：刷卡紀錄的「翻譯員」。捷徑丟進來的金額與文字什麼寫法都有，這裡整理成記帳用的樣子。
// 只有純函式，不讀不寫任何檔案。
import Foundation

enum CardPayment {
    struct Amount: Equatable {
        /// 一律是絕對值
        let value: Int
        let isRefund: Bool
        /// true＝不是台幣，value 不可當台幣用
        let isForeign: Bool
    }

    /// 外幣紀錄的備註開頭
    static let foreignPrefix: String = "外幣 "

    /// "NT$1,234.00"、"１，２３４元"、"-120" → 整數元；nil、空字串、沒有數字 → nil
    static func parseAmount(_ raw: String?) -> Amount? {
        guard let raw = raw else { return nil }
        // 全形數字與符號轉半形；U+2212 是另一種減號
        let half: String = (raw.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? raw)
            .replacingOccurrences(of: "\u{2212}", with: "-")
            .replacingOccurrences(of: ",", with: "")
        guard let range = half.range(of: "[0-9]+(\\.[0-9]+)?", options: .regularExpression),
              let number = Double(String(half[range])) else { return nil }
        let rounded: Double = number.rounded()
        // 超過十億視為抓到卡號或單號之類的東西，不當金額
        if rounded >= 1_000_000_000 { return nil }
        let head: Substring = half[half.startIndex..<range.lowerBound]
        let isRefund: Bool = head.contains("-") || head.contains("(")
            || half.contains("退款") || half.lowercased().contains("refund")
        return Amount(value: Int(rounded), isRefund: isRefund, isForeign: isForeign(half))
    }

    /// 拿掉台幣寫法後，還剩英文字母、幣別符號或外幣名稱就是外幣（US$、HK$、¥、€、JPY…）
    private static func isForeign(_ half: String) -> Bool {
        var rest: String = half.lowercased()
        // 「元」單獨放行，但「美元」「港元」等要先抓出來
        for word in ["美元", "美金", "港元", "港幣", "日元", "日圓", "円", "歐元", "人民幣", "韓元", "원"] {
            if rest.contains(word) { return true }
        }
        for token in ["refund", "nt$", "ntd", "twd", "$"] {
            rest = rest.replacingOccurrences(of: token, with: "")
        }
        return rest.unicodeScalars.contains { (s: Unicode.Scalar) -> Bool in
            (s >= "a" && s <= "z") || s.properties.generalCategory == .currencySymbol
        }
    }

    /// 去頭尾空白、多行併成一行、限長度；nil → 空字串
    static func clean(_ raw: String?) -> String {
        let pieces: [String] = (raw ?? "")
            .components(separatedBy: .newlines)
            .map { (line: String) -> String in line.trimmingCharacters(in: .whitespaces) }
            .filter { (line: String) -> Bool in !line.isEmpty }
        return String(pieces.joined(separator: " ").prefix(200))
    }
}
