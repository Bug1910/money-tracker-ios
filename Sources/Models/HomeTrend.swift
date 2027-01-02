// 角色：算首頁大字下面那條「近 30 日」細線要畫哪些點。
// 點一律用電腦端快照的每日資產；只有最後一點扣掉手機尚未對帳的記帳（跟大字同一個扣法）。
// 最後一點跟大字不是同一個口徑時整條不畫：線的尾端和上面的數字對不起來比沒有線更糟。
import Foundation

/// 走勢線的縱軸範圍，首頁兩條線共用：跨度至少是目前值的 10%（以資料中點為中心），
/// 小幅變動才不會撐滿整個高度、看起來像大跌；實際跨度更大時照實際
enum HomeAxis {
    /// padding：實際跨度上下各多留的比例
    static func range(values: [Double], current: Double, padding: Double) -> (bottom: Double, span: Double) {
        let low: Double = values.min() ?? 0
        let high: Double = values.max() ?? 0
        let actual: Double = (high - low) * (1 + padding * 2)
        let minimum: Double = abs(current) * 0.1
        let span: Double = max(max(actual, minimum), 1)
        let middle: Double = (low + high) / 2
        return (bottom: middle - span / 2, span: span)
    }
}

struct HomeSpark {
    /// 舊到新，至少兩點
    let values: [Double]
    /// 這條線代表的金額名稱（朗讀用）
    let name: String

    static func make(snapshot: Snapshot, entries: [Entry], showsDeposit: Bool, now: Date = Date()) -> HomeSpark? {
        if snapshot.reconcileFailed { return nil }
        let pair: HomeBalancePair? = HomeCalc.balancePair(snapshot: snapshot, entries: entries)
        // 沒有分段切換（舊快照）時大字固定是扣卡後那個數，上次記住的「存款合計」不算數
        let deposit: Bool = pair != nil && showsDeposit
        let shownBase: Double? = deposit
            ? snapshot.holdings?.depositTotal
            : (snapshot.holdings?.afterCards ?? snapshot.assets?.total)
        guard let base = shownBase else { return nil }

        let todayKey: String = Formats.dayString(now)
        let dated: [Snapshot.AssetDay] = (snapshot.trend?.assets?.days ?? [])
            .filter { (d: Snapshot.AssetDay) -> Bool in d.date.count == 10 && d.date <= todayKey }
            .sorted { (a: Snapshot.AssetDay, b: Snapshot.AssetDay) -> Bool in a.date < b.date }
        let window: [Snapshot.AssetDay] = Array(dated.suffix(30))
        let read: (Snapshot.AssetDay) -> Double? = { (d: Snapshot.AssetDay) -> Double? in deposit ? d.savings : d.total }
        guard let last = window.last, let lastValue = read(last), abs(lastValue - base) < 0.5 else { return nil }

        var values: [Double] = window.compactMap(read)
        guard values.count >= 2 else { return nil }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries, now: now)
        values[values.count - 1] = lastValue - (deposit ? unsynced.cash : unsynced.all)

        var name: String = "目前餘額"
        if pair != nil { name = deposit ? "存款合計" : "扣卡後餘額" }
        return HomeSpark(values: values, name: name)
    }
}
