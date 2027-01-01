// 角色：一筆「手動記帳」的資料長相，加上各畫面共用的金額／日期格式化小工具。
// App 只寫 entries.json（電腦端會讀它、配對進帳本）；snapshot.json 是電腦寫的，App 絕不碰。
// 欄位沿用階段 1 的測試紀錄（id／amount／necessary／date／created_at／matched），多加 category 與 note。
import Foundation

struct Entry: Identifiable {
    let id: String
    let amount: Double
    let necessary: Bool
    let date: String
    let createdAt: String
    let matched: Bool
    let category: String
    let note: String
    /// 以下四欄只有感應付款（捷徑動作）會填；空字串＝沒有，不寫進檔案
    var merchant: String = ""
    var place: String = ""
    var card: String = ""
    /// "applepay"＝捷徑動作記的；手動記帳是空字串
    var source: String = ""
    /// "cash"／"card"；空字串＝舊資料沒有這欄，一律當現金
    var method: String = ""

    static let methodCash: String = "cash"
    static let methodCard: String = "card"
    static let applePaySource: String = "applepay"
    var isApplePay: Bool { return source == Entry.applePaySource }
    /// 刷卡的錢還沒離開存款，要算進信用卡應繳。早期的感應付款沒有 method，靠 source 認
    var isCardPayment: Bool { return isApplePay || method == Entry.methodCard }

    /// 清單上的付款小標；舊資料沒有付款方式是 nil
    var methodLabel: String? {
        if isApplePay { return "感應付款" }
        if method == Entry.methodCard { return "刷卡" }
        if method == Entry.methodCash { return "現金" }
        return nil
    }

    /// 清單副標："地點・卡片"，金額 0 或負數另外註明；都沒有是 nil
    var detailLine: String? {
        var parts: [String] = [place, card].filter { (text: String) -> Bool in !text.isEmpty }
        // 外幣的備註帶著原始金額，直接顯示
        if amount == 0 { parts.append(note.hasPrefix(CardPayment.foreignPrefix) ? note : "金額待補") }
        if amount < 0 { parts.append("退款") }
        return parts.isEmpty ? nil : parts.joined(separator: "・")
    }

    /// 清單標題：店家，沒有才用分類，再沒有是「手機記帳」
    var title: String {
        if !merchant.isEmpty { return merchant }
        let name: String = Formats.category(category)
        return name == "未分類" ? "手機記帳" : name
    }

    /// 轉成寫進 entries.json 的字典
    func toJSON() -> [String: Any] {
        // 金額整數元就寫成整數（電腦端讀 entries.json 的格式不變）
        let amountValue: Any = (amount == amount.rounded() && abs(amount) < 1e12) ? (Int(amount) as Any) : (amount as Any)
        var dict: [String: Any] = [
            "id": id,
            "amount": amountValue,
            "necessary": necessary,
            "date": date,
            "created_at": createdAt,
            "matched": matched
        ]
        if !category.isEmpty { dict["category"] = category }
        if !note.isEmpty { dict["note"] = note }
        if !merchant.isEmpty { dict["merchant"] = merchant }
        if !place.isEmpty { dict["place"] = place }
        if !card.isEmpty { dict["card"] = card }
        if !source.isEmpty { dict["source"] = source }
        if !method.isEmpty { dict["method"] = method }
        return dict
    }

    /// 從 entries.json 的一筆字典讀回來；缺欄位用預設值
    static func fromJSON(_ obj: Any) -> Entry? {
        guard let dict = obj as? [String: Any] else { return nil }
        let amountNumber: NSNumber? = dict["amount"] as? NSNumber
        return Entry(
            id: (dict["id"] as? String) ?? UUID().uuidString,
            amount: amountNumber?.doubleValue ?? 0,
            necessary: (dict["necessary"] as? Bool) ?? false,
            date: (dict["date"] as? String) ?? "",
            createdAt: (dict["created_at"] as? String) ?? "",
            matched: (dict["matched"] as? Bool) ?? false,
            category: (dict["category"] as? String) ?? "",
            note: (dict["note"] as? String) ?? "",
            merchant: (dict["merchant"] as? String) ?? "",
            place: (dict["place"] as? String) ?? "",
            card: (dict["card"] as? String) ?? "",
            source: (dict["source"] as? String) ?? "",
            method: (dict["method"] as? String) ?? ""
        )
    }
}

enum Formats {
    /// 分類的顯示名稱：電腦端的「(未分類)」與空白一律顯示「未分類」
    static func category(_ raw: String) -> String {
        return (raw.isEmpty || raw == "(未分類)") ? "未分類" : raw
    }

    /// 占比取整數；有金額卻會印成 0% 的顯示「<1%」（%.0f 會把 0.5 印成 0）
    static func percent(_ pct: Double, amount: Double) -> String {
        if amount > 0 && pct <= 0.5 { return "<1%" }
        return String(format: "%.0f%%", pct)
    }

    static func money(_ value: Double?) -> String {
        guard let value = value else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? "—"
    }

    static func dayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func stampString(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.timeZone = TimeZone.current
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }

    /// "2026-11-04" 變 "11/04"
    static func shortDate(_ iso: String) -> String {
        guard iso.count >= 10 else { return iso }
        let start: String.Index = iso.index(iso.startIndex, offsetBy: 5)
        let end: String.Index = iso.index(iso.startIndex, offsetBy: 10)
        let piece: String = String(iso[start..<end])
        return piece.replacingOccurrences(of: "-", with: "/")
    }

    /// "2026-11-04" 變「3 天後」「今日」「逾期 2 天」；格式不對就原樣回傳
    static func relativeDays(_ iso: String) -> String {
        guard let days = daysFromToday(iso) else { return iso }
        if days < 0 { return "逾期 \(-days) 天" }
        if days == 0 { return "今日" }
        return "\(days) 天後"
    }

    /// 距離今天幾天（過期為負數）；格式不對回 nil
    static func daysFromToday(_ iso: String) -> Int? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        guard let target = f.date(from: iso) else { return nil }
        let cal = Calendar.current
        let a: Date = cal.startOfDay(for: Date())
        let b: Date = cal.startOfDay(for: target)
        return cal.dateComponents([.day], from: a, to: b).day
    }
}
