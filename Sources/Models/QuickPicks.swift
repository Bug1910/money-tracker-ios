// 角色：記帳畫面的「快捷挑選員」。從這支手機記過的帳，挑出常用分類與常用金額，並決定分類用哪個小圖示。
// 只有純函式，不讀不寫任何檔案；沒有紀錄就回空的，畫面整排不顯示（不放任何預設假金額）。
import Foundation

enum QuickPicks {
    /// 自助餐、現金店是最常見的記帳時機，所以打開就是這一類
    static let defaultCategory: String = "餐飲"

    /// 同一分類最常出現的金額（最多 4 個，次數相同取較近期的），回傳由小到大；不足 2 個回空陣列
    static func amounts(_ entries: [Entry], category: String) -> [Int] {
        var count: [Int: Int] = [:]
        var latest: [Int: String] = [:]
        for entry in entries where entry.category == category {
            // 退款、金額待補、超出數字鍵 8 位上限的不算
            guard entry.amount > 0, entry.amount < 100_000_000, entry.amount == entry.amount.rounded() else { continue }
            let value: Int = Int(entry.amount)
            count[value, default: 0] += 1
            latest[value] = max(latest[value] ?? "", entry.createdAt)
        }
        let ranked: [Int] = count.keys.sorted { (a: Int, b: Int) -> Bool in
            if count[a] != count[b] { return (count[a] ?? 0) > (count[b] ?? 0) }
            if latest[a] != latest[b] { return (latest[a] ?? "") > (latest[b] ?? "") }
            return a < b
        }
        if ranked.count < 2 { return [] }
        return ranked.prefix(4).sorted()
    }

    /// 「餐飲」以外最常用的分類：先看手機記帳次數，再看快照裡生活花費的筆數，最後照快照分類順序
    static func categories(_ entries: [Entry], snapshot: Snapshot?, limit: Int) -> [String] {
        func usable(_ name: String) -> Bool {
            return !name.isEmpty && name != "未分類" && name != "(未分類)" && name != defaultCategory
        }
        var phone: [String: Int] = [:]
        for entry in entries where usable(entry.category) {
            phone[entry.category, default: 0] += 1
        }
        var living: [String: Int] = [:]
        var order: [String] = []
        if let snap = snapshot {
            for month in snap.months.sorted(by: { (a: Snapshot.MonthBlock, b: Snapshot.MonthBlock) -> Bool in a.month > b.month }) {
                for item in month.categories where usable(item.name) && !order.contains(item.name) {
                    order.append(item.name)
                }
                for day in month.daily {
                    for item in day.items where item.kind == "living" {
                        if let name = item.category, usable(name) { living[name, default: 0] += 1 }
                    }
                }
            }
        }
        for name in phone.keys.sorted() where !order.contains(name) {
            order.append(name)
        }
        let ranked = order.enumerated().sorted { (a, b) -> Bool in
            let phoneA: Int = phone[a.element] ?? 0
            let phoneB: Int = phone[b.element] ?? 0
            if phoneA != phoneB { return phoneA > phoneB }
            let livingA: Int = living[a.element] ?? 0
            let livingB: Int = living[b.element] ?? 0
            if livingA != livingB { return livingA > livingB }
            return a.offset < b.offset
        }
        return ranked.prefix(limit).map { $0.element }
    }

    /// 分類名稱 → SF Symbol。分類名是電腦端自訂的，只能看關鍵字；順序有意義（「加油」要比「交通」先比到）
    static func icon(_ category: String) -> String {
        let table: [(keys: [String], symbol: String)] = [
            (["餐", "食", "飲"], "fork.knife"),
            (["油"], "fuelpump.fill"),
            (["交通", "車"], "car.fill"),
            (["日用", "超商", "超市", "採買"], "basket.fill"),
            (["購物", "網購"], "bag.fill"),
            (["訂閱"], "repeat"),
            (["電話", "網路"], "phone.fill"),
            (["房", "租"], "house.fill"),
            (["水電", "瓦斯"], "bolt.fill"),
            (["娛樂", "遊"], "gamecontroller.fill"),
            (["醫", "藥"], "cross.case.fill"),
            (["學", "教育", "書"], "book.fill"),
            (["保險"], "shield.fill"),
            (["旅"], "airplane"),
            (["衣", "服飾"], "tshirt.fill"),
            (["投資"], "chart.line.uptrend.xyaxis")
        ]
        for row in table where row.keys.contains(where: { (key: String) -> Bool in category.contains(key) }) {
            return row.symbol
        }
        return "tag.fill"
    }
}
