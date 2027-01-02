// 角色：分類明細的「整理員」。給它快照、手機記帳、月份、分類名，挑出這個月這一類的每一筆，
// 新的排前面；還沒被電腦配對的手機記帳另外放一組（算進頁首金額）。只有純資料，不讀不寫任何檔案。
import Foundation

/// 支出頁點了哪一列
struct CategorySelection: Identifiable, Hashable {
    /// "yyyy-MM"
    let month: String
    /// 已經過 Formats.category 的分類名
    let category: String
    var id: String { month + "|" + category }
}

/// 電腦端帳本的一筆
struct CategoryDetailRow: Identifiable {
    let id: String
    /// "yyyy-MM-dd"
    let date: String
    let time: String?
    let title: String
    /// 副標的帳戶名；標題已經是帳戶名時是 nil
    let account: String?
    let place: String?
    /// 支出為正、退款為負
    let amount: Double
    let isFixed: Bool
    /// 帳單名稱原文；沒有就不可命名
    let titleRaw: String?
    let canName: Bool
    let isNamed: Bool
}

struct CategoryDetail {
    /// 日期新到舊
    let rows: [CategoryDetailRow]
    /// 快照的分類金額；快照沒有這一類是 nil
    let categoryAmount: Double?
    /// 手機上同月、同分類、還沒配對的記帳，新的在前
    let phone: [Entry]
    /// 這個月有沒有任何逐筆明細（電腦端只給最近三個月）
    let monthHasItems: Bool

    /// 會等到對帳的只有大於 0 的筆；退款與金額待補的筆電腦端不收，算進去提示永遠不會消失
    var awaitingCount: Int {
        return phone.filter { (e: Entry) -> Bool in e.amount > 0 }.count
    }

    /// 頁首金額：快照的分類金額加上手機記帳（金額待補不算，退款照扣），跟支出頁那一列同一個數字
    var totalAmount: Double? {
        let counted: [Entry] = phone.filter { (e: Entry) -> Bool in !e.isAmountMissing }
        if categoryAmount == nil && counted.isEmpty { return nil }
        return counted.reduce(categoryAmount ?? 0) { (sum: Double, e: Entry) -> Double in sum + e.amount }
    }

    var itemsTotal: Double {
        return rows.reduce(0) { (sum: Double, row: CategoryDetailRow) -> Double in sum + row.amount }
    }

    var hasAny: Bool { return !rows.isEmpty || !phone.isEmpty }

    /// 明細加起來跟分類金額對不上：只提示缺明細，畫面不並列兩個合計
    var isPartial: Bool {
        guard let amount = categoryAmount else { return false }
        return abs(itemsTotal - amount) >= 1
    }

    /// 支出頁列上的筆數說明；畫面用「・」串起來，放不下只在分隔處換行
    var countParts: [String] {
        if rows.isEmpty { return ["手機記帳 \(phone.count) 筆"] }
        if awaitingCount == 0 { return ["\(rows.count) 筆"] }
        return ["已對帳 \(rows.count) 筆", "待對帳 \(awaitingCount) 筆"]
    }

    static func make(snapshot: Snapshot, entries: [Entry], month: String, category: String, names: [String: MerchantName]) -> CategoryDetail {
        let name: String = Formats.category(category)
        var amount: Double? = nil
        var rows: [CategoryDetailRow] = []
        var monthHasItems: Bool = false
        if let block = snapshot.months.first(where: { (m: Snapshot.MonthBlock) -> Bool in m.month == month }) {
            for item in block.categories where Formats.category(item.name) == name {
                amount = (amount ?? 0) + item.amount
            }
            for day in block.daily {
                if !day.items.isEmpty { monthHasItems = true }
                for (index, item) in day.items.enumerated() where Formats.category(item.category ?? "") == name {
                    var account: String? = nil
                    if let raw = item.account, !raw.isEmpty { account = raw }
                    let shop: MerchantTitle = MerchantNames.resolve(item, names: names)
                    var title: String = shop.title
                    // 電腦端沒有店名時標題是分類名，整頁都同一個字，改用帳戶名（自己命名的照顯示）
                    if !shop.isNamed && (title.isEmpty || Formats.category(title) == name) {
                        title = account ?? "—"
                        account = nil
                    }
                    rows.append(CategoryDetailRow(id: day.date + "-" + String(index), date: day.date, time: DayDetail.clock(item.time), title: title, account: account, place: item.place, amount: item.amount, isFixed: item.isFixed, titleRaw: shop.raw, canName: shop.canName, isNamed: shop.isNamed))
                }
            }
        }
        // 同一天有時間的晚的在上；沒時間的照快照原順序
        let ordered: [CategoryDetailRow] = rows.enumerated().sorted { (a: (offset: Int, element: CategoryDetailRow), b: (offset: Int, element: CategoryDetailRow)) -> Bool in
            if a.element.date != b.element.date { return a.element.date > b.element.date }
            let x: String = a.element.time ?? ""
            let y: String = b.element.time ?? ""
            if x != y { return x > y }
            return a.offset < b.offset
        }.map { (pair: (offset: Int, element: CategoryDetailRow)) -> CategoryDetailRow in pair.element }

        let mine: [Entry] = entries.filter { (e: Entry) -> Bool in
            !month.isEmpty && e.date.hasPrefix(month) && Formats.category(e.category) == name && !snapshot.isMatched(e)
        }
        let phone: [Entry] = mine.sorted { (a: Entry, b: Entry) -> Bool in
            if a.date != b.date { return a.date > b.date }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.id > b.id
        }
        return CategoryDetail(rows: ordered, categoryAmount: amount, phone: phone, monthHasItems: monthHasItems)
    }
}
