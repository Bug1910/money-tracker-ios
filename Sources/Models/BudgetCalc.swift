// 角色：算「本月剩餘」與「可動用」的小會計。
// 電腦端快照不知道手機上剛記的手動記帳（還沒被電腦配對進帳本），所以這裡先把它們扣掉，
// 讓首頁數字即時反映剛花的錢。公式本身由電腦端算好，這裡只做加減。
// - 本月剩餘（BudgetFigures）：只扣「本月、未配對、非必要」（必要的已在預算裡）
// - 可動用（LiquidFigures）：扣「本月、未配對」全部（現金已經出去了，不分必要／非必要）
// - v8 首頁（HomeFigures）：目前餘額、儲蓄目標、今日已花
// - 單月支出（MonthSpend）：支出頁的合計、分類、累計走勢，手機未配對記帳一併算進去
import Foundation

enum BudgetStatus {
    case ok
    case warn
    case over
}

/// 手機上記了、電腦還沒配對的本月記帳合計
struct UnsyncedEntries {
    let necessary: Double
    let other: Double
    /// 「今天」記的合計，給今日花費用：含退款（負數），跟支出頁同一套；其他欄位不含退款
    let today: Double
    /// 其中刷卡的合計（同樣已含在 necessary／other 裡）
    let card: Double
    var all: Double { necessary + other }
    /// 現金付掉、已經不在存款裡的部分
    var cash: Double { all - card }

    static func make(snapshot: Snapshot, entries: [Entry], now: Date = Date()) -> UnsyncedEntries {
        let monthKey: String = snapshot.currentMonth ?? ""
        var other: Double = 0
        var necessary: Double = 0
        var today: Double = 0
        var card: Double = 0
        let todayKey: String = Formats.dayString(now)
        for entry in entries {
            if snapshot.isMatched(entry) || entry.amount == 0 { continue }
            let isToday: Bool = entry.date == todayKey
            // 今天記的一律算（現金今天就出去了），其他日期只算快照當月
            if !monthKey.isEmpty && !entry.date.hasPrefix(monthKey) && !isToday { continue }
            if isToday { today += entry.amount }
            // 退款不動餘額與可動用：電腦端不收，銀行退款入帳時才反映
            if entry.amount < 0 { continue }
            if entry.isCardPayment { card += entry.amount }
            if entry.necessary {
                necessary += entry.amount
            } else {
                other += entry.amount
            }
        }
        return UnsyncedEntries(necessary: necessary, other: other, today: today, card: card)
    }
}

struct BudgetFigures {
    /// 快照原本的「還能自由花」
    let baseLeft: Double
    /// 本月手機上記了、電腦還沒配對的非必要花費
    let unsyncedOther: Double
    /// 本月手機上記了、電腦還沒配對的必要花費
    let unsyncedNecessary: Double
    let budget: Double
    let status: BudgetStatus

    var left: Double { baseLeft - unsyncedOther }

    static func make(snapshot: Snapshot, entries: [Entry]) -> BudgetFigures? {
        guard let free = snapshot.freeMoney, let baseLeft = free.freeLeft else { return nil }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries)
        let budget: Double = free.freeBudget ?? 0
        let left: Double = baseLeft - unsynced.other
        var status: BudgetStatus = .ok
        if free.status == "warn" { status = .warn }
        if free.status == "over" { status = .over }
        if left < 0 { status = .over }
        return BudgetFigures(baseLeft: baseLeft, unsyncedOther: unsynced.other, unsyncedNecessary: unsynced.necessary, budget: budget, status: status)
    }
}

/// 可動用：快照 liquid.available 再扣未配對手動記帳；沒有 liquid.available 就是 nil（首頁退回舊版）
struct LiquidFigures {
    let liquid: Snapshot.Liquid
    /// 快照算出的可動用
    let baseAvailable: Double
    /// 本月手機上記了、電腦還沒配對的全部記帳
    let unsyncedAll: Double

    var available: Double { baseAvailable - unsyncedAll }

    static func make(snapshot: Snapshot, entries: [Entry]) -> LiquidFigures? {
        guard let liquid = snapshot.liquid, let base = liquid.available else { return nil }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries)
        return LiquidFigures(liquid: liquid, baseAvailable: base, unsyncedAll: unsynced.all)
    }
}

/// v8 首頁「儲蓄目標」區塊的三種狀態
enum HomeGoalState {
    /// 快照沒有 next_goal 欄位（舊快照）、內容格式不對，或對帳未通過：整塊不顯示
    case hidden
    /// next_goal 是 null：顯示「目標已全數達成」
    case allReached
    /// 下一個目標，欄位原樣顯示
    case next(Snapshot.NextGoal)
}

/// v8 首頁數字。電腦端算好的快照，App 只做加減。
/// 對帳未通過時一律不給數字：balance、spentToday 是 nil，goal 是 .hidden，畫面看 isReconcileFailed 顯示原因。
/// 可動用金額與距發薪日不在這裡，沿用 LiquidFigures。
struct HomeFigures {
    let isReconcileFailed: Bool
    /// 快照的 generated_at 是不是今天
    let isSnapshotToday: Bool
    /// 目前餘額＝(holdings.after_cards，沒有就 assets.total) − 尚未配對記帳合計；兩個來源都沒有就是 nil。可能是負數
    let balance: Double?
    let goal: HomeGoalState
    /// 今日已花；快照不是今天時只有手機記帳。nil ＝ 快照是今天但沒有本週資料（舊快照），或對帳未通過
    let spentToday: Double?

    static func make(snapshot: Snapshot, entries: [Entry], today: Date = Date()) -> HomeFigures {
        let todayKey: String = Formats.dayString(today)
        let isSnapshotToday: Bool = snapshot.generatedAt == todayKey
        if snapshot.reconcileFailed {
            return HomeFigures(isReconcileFailed: true, isSnapshotToday: isSnapshotToday, balance: nil, goal: .hidden, spentToday: nil)
        }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries, now: today)

        let baseBalance: Double? = snapshot.holdings?.afterCards ?? snapshot.assets?.total
        var balance: Double? = nil
        if let base = baseBalance {
            balance = base - unsynced.all
        }

        var goal: HomeGoalState = .hidden
        if let next = snapshot.nextGoal {
            goal = .next(next)
        } else if snapshot.nextGoalAllReached {
            goal = .allReached
        }

        var spentToday: Double? = nil
        if !isSnapshotToday || snapshot.week != nil {
            spentToday = HomeCalc.spentToday(week: snapshot.week, isSnapshotToday: isSnapshotToday, unsyncedToday: unsynced.today)
        }

        return HomeFigures(
            isReconcileFailed: false,
            isSnapshotToday: isSnapshotToday,
            balance: balance,
            goal: goal,
            spentToday: spentToday
        )
    }
}

/// v14 首頁大字可切換的兩個金額（手機未配對記帳已扣）
struct HomeBalancePair {
    let deposit: Double
    let cardDue: Double
    let afterCards: Double
}

/// v14 儲蓄里程碑「再存 need，達成 goal」
struct HomeMilestone {
    let goal: Double
    let need: Double
}

/// v14 支出分布的一塊
struct HomeSpendBucket: Identifiable {
    /// 金額大到小的序號，第四名以後併成的那一塊固定排最後
    let id: Int
    let name: String
    let amount: Double
}

/// v14 首頁用的純函式
enum HomeCalc {
    /// 今日已花＝快照的今日生活支出（快照是今天才算）＋手機今天記、尚未配對的合計。
    /// 首頁「今日已花」與支出分析的「單日」「單週」共用，數字才會一致
    static func spentToday(week: Snapshot.Week?, isSnapshotToday: Bool, unsyncedToday: Double) -> Double {
        let snapshotSpent: Double = isSnapshotToday ? (week?.todaySpent ?? 0) : 0
        return snapshotSpent + unsyncedToday
    }

    /// 當月月初至今的資產走勢；快照沒有 trend.assets 就是 nil。
    /// 最後一點扣掉手機尚未配對的記帳，才會跟首頁大字一致
    static func assetTrend(snapshot: Snapshot, entries: [Entry], now: Date = Date()) -> AssetTrend? {
        let todayKey: String = Formats.dayString(now)
        var all: [AssetPoint] = []
        for day in snapshot.trend?.assets?.days ?? [] {
            guard let total = day.total, day.date.count == 10, day.date <= todayKey else { continue }
            all.append(AssetPoint(key: day.date, value: total))
        }
        all.sort { $0.key < $1.key }
        guard let last = all.last else { return nil }
        let month: String = String(last.key.prefix(7))
        var points: [AssetPoint] = all.filter { $0.key.hasPrefix(month) }
        // 走勢的欄位是總資產；跟扣卡後餘額同一個數字時才沿用大字的名稱
        let name: String = snapshot.holdings?.afterCards == last.value ? "扣卡後餘額" : "總資產"
        let unsynced: Double = UnsyncedEntries.make(snapshot: snapshot, entries: entries, now: now).all
        // 月初值要在扣手機記帳之前取：當月只有一天資料時，首尾是同一點
        let opening: Double = points.first?.value ?? last.value
        points[points.count - 1] = AssetPoint(key: last.key, value: last.value - unsynced)
        var changeLabel: String = "本月變化"
        if !todayKey.hasPrefix(month), let number = Int(String(month.suffix(2))) {
            changeLabel = "\(number) 月變化"
        }
        let lastLabel: String = last.key == todayKey ? "今日" : SpendDates.short(last.key)
        return AssetTrend(points: points, first: opening, name: name, changeLabel: changeLabel, lastLabel: lastLabel)
    }

    /// 三個欄位缺任何一個（舊快照）或對帳未通過就是 nil，畫面退回單一的目前餘額
    static func balancePair(snapshot: Snapshot, entries: [Entry]) -> HomeBalancePair? {
        if snapshot.reconcileFailed { return nil }
        guard let holdings = snapshot.holdings,
              let deposit = holdings.depositTotal,
              let cardDue = holdings.cardDue,
              let afterCards = holdings.afterCards else { return nil }
        // 現金扣存款、刷卡加在應繳；兩種都讓扣卡後餘額變少，「存款合計 − 信用卡應繳」仍等於扣卡後餘額
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries)
        return HomeBalancePair(deposit: deposit - unsynced.cash, cardDue: cardDue + unsynced.card, afterCards: afterCards - unsynced.all)
    }

    /// 下一個里程碑＝比已存金額大的下一個 5,000 倍數，最多到目標金額；已達目標是 nil
    static func milestone(saved: Double, target: Double?) -> HomeMilestone? {
        if let target = target, saved >= target { return nil }
        let step: Double = 5000
        // 已存是負數時仍從第一階起算，才不會出現「達成 0」
        var goal: Double = ((max(saved, 0) / step).rounded(.down) + 1) * step
        if let target = target, goal > target { goal = target }
        return HomeMilestone(goal: goal, need: goal - saved)
    }

    /// 前三大類別＋第四名以後併成一塊。併成的那塊不叫「其他」，才不會跟本來就叫「其他」的類別混在一起。
    /// rest／restCount 是電腦端已經合併掉的金額與類別數
    static func spendBuckets(items: [(name: String, amount: Double)], rest: Double, restCount: Int?) -> [HomeSpendBucket] {
        let named: [(name: String, amount: Double)] = items
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
        var list: [HomeSpendBucket] = []
        for (index, item) in named.prefix(3).enumerated() {
            list.append(HomeSpendBucket(id: index, name: item.name, amount: item.amount))
        }
        let tail: [(name: String, amount: Double)] = Array(named.dropFirst(3))
        var merged: Double = max(rest, 0)
        for item in tail { merged += item.amount }
        if merged <= 0 { return list }

        let name: String
        if rest > 0 {
            // 電腦端併掉的類別沒有名稱，只能講類別數
            if let hidden = restCount, hidden > 0 {
                name = "其餘 \(tail.count + hidden) 類"
            } else {
                name = "其餘類別"
            }
        } else if tail.count == 1 {
            name = tail[0].name
        } else if tail.count == 2 {
            name = tail[0].name + "與" + tail[1].name
        } else {
            name = "其餘 \(tail.count) 類"
        }
        list.append(HomeSpendBucket(id: 3, name: name, amount: merged))
        return list
    }
}

// MARK: - 單月支出（帳本＋手機未配對記帳）

/// 某月的一個分類，已經疊上手機記帳
struct MonthCategorySpend: Identifiable {
    /// 已經過 Formats.category
    let name: String
    let amount: Double
    /// 其中手機記帳的部分（退款是負的）；0 ＝ 全部來自帳本
    let phoneAmount: Double
    /// 0～100；合計不是正數就沒有占比
    let pct: Double?
    let necessary: Bool
    var id: String { name }
}

/// 累計走勢的一點
struct SpendCumulativePoint: Identifiable {
    /// 幾號
    let day: Int
    let total: Double
    var id: Int { day }
}

/// 「某個月花了多少」的唯一算法：快照給的數字，加上電腦還沒配對的手機記帳（金額待補不算，退款照扣）。
/// 用法：MonthSpend.make(snapshot:entries:month:)，month 是 "yyyy-MM"；合計看 total、分類看 categories
struct MonthSpend {
    let month: String
    let total: Double
    /// 金額大到小；含金額為 0 或負的分類，畫面自己決定列不列
    let categories: [MonthCategorySpend]
    let phoneCount: Int
    let phoneTotal: Double
    /// 金額待補、沒算進合計的筆數
    let missingCount: Int
    /// 幾號 → 當天支出
    let daily: [Int: Double]
    /// 資料到幾號（過完的月份是月底）；什麼資料都沒有是 nil
    let cutoffDay: Int?
    let daysInMonth: Int
    /// 有沒有逐日資料可以畫走勢。舊快照的月份只有合計，只拿手機記帳畫會讓人誤會
    let hasDailyData: Bool
    /// 有沒有銀行的逐日資料。跨月後只有手機記帳時是 false，不能拿去跟完整的月份比
    let hasBankDaily: Bool

    /// 累計走勢的點（1 號到資料截止日）
    var points: [SpendCumulativePoint] {
        guard hasDailyData, let cut = cutoffDay, cut >= 1 else { return [] }
        var list: [SpendCumulativePoint] = []
        var running: Double = 0
        for day in 1...cut {
            running += daily[day] ?? 0
            list.append(SpendCumulativePoint(day: day, total: running))
        }
        return list
    }

    /// 1 號到某一天（含）的合計
    func sum(through day: Int) -> Double {
        var result: Double = 0
        for (key, value) in daily where key <= day {
            result += value
        }
        return result
    }

    /// 與前一個月同一天為止相比，正數是比較多；任一邊沒有銀行逐日資料是 nil
    func delta(from previous: MonthSpend) -> Double? {
        guard hasBankDaily, previous.hasBankDaily, let cut = cutoffDay else { return nil }
        // 整個月都過完就比整個月，否則二月只會比到一月的 28 號
        let until: Int = cut >= daysInMonth ? previous.daysInMonth : min(cut, previous.daysInMonth)
        return sum(through: cut) - previous.sum(through: until)
    }

    func amount(of name: String) -> Double {
        return categories.first(where: { (c: MonthCategorySpend) -> Bool in c.name == name })?.amount ?? 0
    }

    func phoneAmount(of name: String) -> Double {
        return categories.first(where: { (c: MonthCategorySpend) -> Bool in c.name == name })?.phoneAmount ?? 0
    }

    /// 快照的月份，加上比快照新、只有手機記帳的月份（舊到新）。跨月後快照還沒更新時，新記的帳才看得到
    static func monthKeys(snapshot: Snapshot, entries: [Entry]) -> [String] {
        let base: [String] = snapshot.months.map { (m: Snapshot.MonthBlock) -> String in m.month }
        guard let latest = base.max() else { return base }
        var extra: Set<String> = []
        for entry in entries where !snapshot.isMatched(entry) && entry.amount != 0 && entry.date.count == 10 {
            let key: String = String(entry.date.prefix(7))
            if key > latest { extra.insert(key) }
        }
        return base + extra.sorted()
    }

    /// "2027-01" 的前一個月是 "2026-12"；格式不對是空字串
    static func previousKey(_ key: String) -> String {
        let parts: [Substring] = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let number = Int(parts[1]) else { return "" }
        if number <= 1 { return String(format: "%04d-12", year - 1) }
        return String(format: "%04d-%02d", year, number - 1)
    }

    static func make(snapshot: Snapshot, entries: [Entry], month: String, now: Date = Date()) -> MonthSpend {
        let block: Snapshot.MonthBlock? = snapshot.months.first(where: { (m: Snapshot.MonthBlock) -> Bool in m.month == month })
        let mine: [Entry] = entries.filter { (e: Entry) -> Bool in
            !month.isEmpty && e.date.hasPrefix(month) && !snapshot.isMatched(e)
        }
        let counted: [Entry] = mine.filter { (e: Entry) -> Bool in !e.isAmountMissing }
        var phoneTotal: Double = 0
        for entry in counted { phoneTotal += entry.amount }
        let total: Double = (block?.spending ?? 0) + phoneTotal

        var amounts: [String: Double] = [:]
        var phoneAmounts: [String: Double] = [:]
        var snapshotPct: [String: Double] = [:]
        var necessary: [String: Bool] = [:]
        var fromSnapshot: Set<String> = []
        for item in block?.categories ?? [] {
            let name: String = Formats.category(item.name)
            fromSnapshot.insert(name)
            amounts[name, default: 0] += item.amount
            if let pct = item.pct { snapshotPct[name, default: 0] += pct }
            necessary[name] = (necessary[name] ?? false) || item.necessary
        }
        for entry in counted {
            let name: String = Formats.category(entry.category)
            amounts[name, default: 0] += entry.amount
            phoneAmounts[name, default: 0] += entry.amount
            // 快照沒有這一類時，整類都是必要支出才標「必要」
            if !fromSnapshot.contains(name) { necessary[name] = (necessary[name] ?? true) && entry.necessary }
        }
        var categories: [MonthCategorySpend] = []
        for (name, amount) in amounts {
            var pct: Double? = total > 0 ? amount / total * 100 : nil
            // 沒有手機記帳的月份沿用電腦端算的占比
            if counted.isEmpty, let given = snapshotPct[name] { pct = given }
            categories.append(MonthCategorySpend(name: name, amount: amount, phoneAmount: phoneAmounts[name] ?? 0, pct: pct, necessary: necessary[name] ?? false))
        }
        categories.sort { (a: MonthCategorySpend, b: MonthCategorySpend) -> Bool in
            if a.amount != b.amount { return a.amount > b.amount }
            return a.name < b.name
        }

        var daily: [Int: Double] = [:]
        var hasBankDaily: Bool = false
        for day in block?.daily ?? [] {
            guard let value = day.spending, day.date.hasPrefix(month), let number = Int(String(day.date.suffix(2))) else { continue }
            daily[number, default: 0] += value
            hasBankDaily = true
        }
        for entry in counted {
            guard let number = Int(String(entry.date.suffix(2))) else { continue }
            daily[number, default: 0] += entry.amount
        }

        var length: Int = 31
        if let first = SpendDates.date(month + "-01"),
           let range = Calendar(identifier: .gregorian).range(of: .day, in: .month, for: first) {
            length = range.count
        }
        let generated: String = snapshot.generatedAt ?? ""
        var cutoff: Int? = nil
        if generated.count == 10 && String(generated.prefix(7)) > month {
            cutoff = length
        } else {
            var last: Int = daily.keys.max() ?? 0
            if generated.count == 10 && generated.hasPrefix(month) { last = max(last, Int(String(generated.suffix(2))) ?? 0) }
            let todayKey: String = Formats.dayString(now)
            if todayKey.hasPrefix(month) { last = min(last, Int(String(todayKey.suffix(2))) ?? last) }
            if last > 0 { cutoff = min(last, length) }
        }

        let hasDaily: Bool = block == nil ? !counted.isEmpty : hasBankDaily
        return MonthSpend(month: month, total: total, categories: categories, phoneCount: counted.count, phoneTotal: phoneTotal, missingCount: mine.count - counted.count, daily: daily, cutoffDay: cutoff, daysInMonth: length, hasDailyData: hasDaily, hasBankDaily: hasBankDaily)
    }
}

// MARK: - 支出分析與資產走勢

struct AssetPoint {
    /// "yyyy-MM-dd"
    let key: String
    let value: Double
}

/// 當月月初至今；points 至少一筆
struct AssetTrend {
    let points: [AssetPoint]
    /// 月初值（不扣手機未配對記帳）
    let first: Double
    /// "扣卡後餘額" 或 "總資產"
    let name: String
    let changeLabel: String
    /// 橫軸右端的字
    let lastLabel: String

    var current: Double { points.last?.value ?? 0 }
    var change: Double { current - first }
}

/// "yyyy-MM-dd" 與日曆之間的小工具
enum SpendDates {
    private static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone.current
        return cal
    }

    static func date(_ key: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: key)
    }

    static func add(_ days: Int, to date: Date) -> Date {
        return calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func days(from: Date, to: Date) -> Int {
        let cal = calendar
        return cal.dateComponents([.day], from: cal.startOfDay(for: from), to: cal.startOfDay(for: to)).day ?? 0
    }

    /// 該週的週一
    static func monday(of date: Date) -> Date {
        // weekday：1＝週日
        let weekday: Int = calendar.component(.weekday, from: date)
        return add(-((weekday + 5) % 7), to: date)
    }

    /// "M/D"
    static func short(_ key: String) -> String {
        guard let value = date(key) else { return key }
        let parts = calendar.dateComponents([.month, .day], from: value)
        return "\(parts.month ?? 0)/\(parts.day ?? 0)"
    }

    /// "M 月 D 日 週X"
    static func long(_ date: Date) -> String {
        let names: [String] = ["日", "一", "二", "三", "四", "五", "六"]
        let parts = calendar.dateComponents([.month, .day, .weekday], from: date)
        let index: Int = min(max((parts.weekday ?? 1) - 1, 0), 6)
        // 不斷行空格與連字符：放不下時只在「日」與「週」之間換行
        return "\(parts.month ?? 0)\u{00A0}月\u{00A0}\(parts.day ?? 0)\u{00A0}日 週\u{2060}" + names[index]
    }
}

/// 單週長條的一天
struct SpendWeekDay: Identifiable {
    /// 0＝週一
    let id: Int
    let key: String
    /// nil ＝ 未來日，或沒有這天的資料（不可當 0）
    let amount: Double?
    let isToday: Bool
}

/// 本週實際扣過的固定扣款一列
struct SpendFixedItem: Identifiable {
    let id: String
    let title: String
    let amount: Double
}

struct SpendWeek {
    let days: [SpendWeekDay]
    /// 本週生活支出（舊快照的日子沒拆分，會含固定支出，看 hasMixedDays）
    let total: Double?
    /// "M/D – M/D"
    let rangeLabel: String
    /// 資料不完整的說明
    let note: String?
    /// 有日子只能用含固定支出的合計
    let hasMixedDays: Bool
    /// 本週固定扣款與分期合計；快照沒有拆分資料是 nil
    let fixedTotal: Double?
    /// 固定扣款清單裡最近扣款日落在本週的項目
    let fixedItems: [SpendFixedItem]
    /// 快照有固定扣款清單（支出頁那邊有東西可看）
    let hasChargeList: Bool
}

/// 單日畫面的內容
struct SpendDayFigures {
    let date: Date
    let amount: Double?
    /// 這天另有、不算在 amount 裡的固定支出
    let fixedExtra: Double?
    /// 這天沒有銀行資料，amount 只有手機記帳
    let phoneOnly: Bool
}

/// 當日明細的一列
struct DayDetailRow: Identifiable {
    let id: String
    /// "HH:mm"；沒有時間是 nil
    let time: String?
    let title: String
    /// 支出為正、退款為負
    let amount: Double
    let category: String?
    let account: String?
    /// 電腦端明細的地點；手機記帳的地點已經在 account 那段文字裡
    var place: String? = nil
    /// 帳單名稱原文；手機記帳沒有
    var titleRaw: String? = nil
    var canName: Bool = false
    var isNamed: Bool = false
    /// 手機記帳的原始那一筆；帳本明細是 nil。有值的列用手機記帳的排法
    var phone: Entry? = nil

    /// 分類、帳戶、地點（有值的才放）
    var subtitleParts: [String] {
        return [category, account, place].compactMap { (text: String?) -> String? in text }
    }

    /// "分類・帳戶・地點"；都沒有是 nil
    var subtitle: String? {
        let parts: [String] = subtitleParts
        return parts.isEmpty ? nil : parts.joined(separator: "・")
    }
}

/// 一天的明細：生活支出在前、固定支出在後，各自排好序
struct DayDetail {
    let living: [DayDetailRow]
    let fixed: [DayDetailRow]

    var count: Int { living.count + fixed.count }

    /// 金額待補的手機記帳筆數（沒算進當日支出，畫面要交代）
    var missingCount: Int {
        return (living + fixed).filter { (row: DayDetailRow) -> Bool in row.phone?.isAmountMissing == true }.count
    }

    /// 整天都沒有時間時，畫面不留時間欄
    var hasTime: Bool {
        return (living + fixed).contains { (row: DayDetailRow) -> Bool in row.time != nil }
    }

    /// 只取前 limit 筆（先生活支出、再固定支出）
    func prefix(_ limit: Int) -> DayDetail {
        let first: [DayDetailRow] = Array(living.prefix(max(0, limit)))
        let second: [DayDetailRow] = Array(fixed.prefix(max(0, limit - first.count)))
        return DayDetail(living: first, fixed: second)
    }

    /// items＝快照那天的明細；phone＝同一天的手機未配對記帳；names＝使用者命名的店名
    static func make(items: [Snapshot.DayItem], phone: [Entry], names: [String: MerchantName]) -> DayDetail {
        var living: [DayDetailRow] = []
        var fixed: [DayDetailRow] = []
        for (index, item) in items.enumerated() {
            var category: String? = nil
            if let raw = item.category, !raw.isEmpty { category = Formats.category(raw) }
            let shop: MerchantTitle = MerchantNames.resolve(item, names: names)
            // 電腦端沒有店名時會把標題填成分類名，副標就不再重複寫一次
            if !shop.isNamed && (category == shop.title || category == Formats.category(shop.title)) { category = nil }
            var account: String? = nil
            if let raw = item.account, !raw.isEmpty { account = raw }
            let row = DayDetailRow(id: "bank-\(index)", time: clock(item.time), title: shop.title.isEmpty ? "—" : shop.title, amount: item.amount, category: category, account: account, place: item.place, titleRaw: shop.raw, canName: shop.canName, isNamed: shop.isNamed)
            if item.isFixed {
                fixed.append(row)
            } else {
                living.append(row)
            }
        }
        for entry in phone {
            // 副標由畫面用跟分類明細、記帳紀錄同一套排法組出來
            living.append(DayDetailRow(id: "phone-" + entry.id, time: RecentEntries.clock(entry.createdAt), title: entry.title, amount: entry.amount, category: nil, account: nil, phone: entry))
        }
        return DayDetail(living: sorted(living), fixed: sorted(fixed))
    }

    /// 有時間的依時間先後排在前面；沒時間的排後面、金額大到小。同值用 id 定序，重讀後順序不跳動
    private static func sorted(_ rows: [DayDetailRow]) -> [DayDetailRow] {
        return rows.sorted { (a: DayDetailRow, b: DayDetailRow) -> Bool in
            switch (a.time, b.time) {
            case let (x?, y?):
                if x != y { return x < y }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            if a.amount != b.amount { return a.amount > b.amount }
            return a.id.localizedStandardCompare(b.id) == .orderedAscending
        }
    }

    /// 補成兩位數的 "HH:mm"，字串排序才會等於時間順序；格式不對是 nil
    static func clock(_ raw: String?) -> String? {
        let parts: [Substring] = (raw ?? "").split(separator: ":")
        guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return String(format: "%02d:%02d", hour, minute)
    }
}

/// 每日支出序列：電腦端帳本的每日合計＋手機尚未配對的記帳
struct SpendSeries {
    private let bank: [String: Double]
    /// 電腦端拆好的生活花費與固定支出；舊快照是空的
    private let bankLiving: [String: Double]
    private let bankFixed: [String: Double]
    private let charges: [Snapshot.FixedCharge]
    private let phone: [String: Double]
    /// 電腦端的每日明細
    private let items: [String: [Snapshot.DayItem]]
    /// 手機未配對記帳，依日期分組（明細清單用；含退款與金額待補）
    private let phoneEntries: [String: [Entry]]
    private let today: Date
    private let todayKey: String
    /// 快照是今天時的今日生活支出
    private let livingToday: Double?
    private let week: Snapshot.Week?

    static func make(snapshot: Snapshot, entries: [Entry], now: Date = Date()) -> SpendSeries {
        var bank: [String: Double] = [:]
        var bankLiving: [String: Double] = [:]
        var bankFixed: [String: Double] = [:]
        var items: [String: [Snapshot.DayItem]] = [:]
        for month in snapshot.months {
            for day in month.daily {
                if let spending = day.spending { bank[day.date] = spending }
                if let value = day.living { bankLiving[day.date] = value }
                if let value = day.fixed { bankFixed[day.date] = value }
                if !day.items.isEmpty { items[day.date] = day.items }
            }
        }
        var phone: [String: Double] = [:]
        for entry in entries where !snapshot.isMatched(entry) && entry.amount != 0 {
            phone[entry.date, default: 0] += entry.amount
        }
        let todayKey: String = Formats.dayString(now)
        let unmatched: [Entry] = entries.filter { (e: Entry) -> Bool in !snapshot.isMatched(e) }
        let phoneEntries: [String: [Entry]] = Dictionary(grouping: unmatched, by: { (e: Entry) -> String in e.date })
        // 快照是今天且有本週資料時，缺 today_spent 就當 0
        var living: Double? = nil
        if snapshot.generatedAt == todayKey, let week = snapshot.week {
            living = week.todaySpent ?? 0
        }
        return SpendSeries(bank: bank, bankLiving: bankLiving, bankFixed: bankFixed, charges: snapshot.fixedCharges, phone: phone, items: items, phoneEntries: phoneEntries, today: now, todayKey: todayKey, livingToday: living, week: snapshot.week)
    }

    /// 某天的全部支出；沒有任何資料是 nil
    private func total(_ key: String) -> Double? {
        if let value = bank[key] { return value + (phone[key] ?? 0) }
        return phone[key]
    }

    /// 某天的生活花費；電腦端沒拆分的日子退回全部支出
    private func living(_ key: String) -> Double? {
        if let value = bankLiving[key] { return value + (phone[key] ?? 0) }
        return total(key)
    }

    /// 今天的生活支出（跟首頁「今日已花」同一個算法）；快照不是今天是 nil
    private var spentToday: Double? {
        if livingToday == nil { return nil }
        return HomeCalc.spentToday(week: week, isSnapshotToday: true, unsyncedToday: phone[todayKey] ?? 0)
    }

    /// 某天另外的固定支出；不足 1 元不提。今天沒有拆分欄位時，用帳本合計減今日生活支出
    private func fixedExtra(_ key: String) -> Double? {
        var extra: Double = 0
        if let value = bankFixed[key] {
            extra = value
        } else if key == todayKey, let living = livingToday, let value = bank[key] {
            extra = value - living
        }
        return extra >= 1 ? extra : nil
    }

    /// 快照有沒有帳本的每日支出（舊格式沒有）
    var hasDailyData: Bool {
        return !bank.isEmpty
    }

    /// 可以往回看幾天（到最早一天有銀行資料為止）
    var maxDaysBack: Int {
        // 本週只有手機記帳的日子也要到得了，單週長條點下去才不會停在別天
        let monday: String = Formats.dayString(SpendDates.monday(of: today))
        var keys: [String] = phoneEntries.keys.filter { (key: String) -> Bool in key >= monday && key <= todayKey }
        if let first = bank.keys.min() { keys.append(first) }
        guard let first = keys.min(), let date = SpendDates.date(first) else { return 0 }
        return max(0, SpendDates.days(from: date, to: today))
    }

    /// 某個日期是往回第幾天
    func daysBack(to key: String) -> Int? {
        guard let date = SpendDates.date(key) else { return nil }
        let back: Int = SpendDates.days(from: date, to: today)
        return back >= 0 ? back : nil
    }

    /// 某天的明細，併入當天的手機未配對記帳
    func detail(on date: Date, names: [String: MerchantName]) -> DayDetail {
        let key: String = Formats.dayString(date)
        return DayDetail.make(items: items[key] ?? [], phone: phoneEntries[key] ?? [], names: names)
    }

    /// back＝往回幾天，0 是今天
    func day(back: Int) -> SpendDayFigures {
        let date: Date = SpendDates.add(-back, to: today)
        let key: String = Formats.dayString(date)
        if key == todayKey, let spent = spentToday {
            return SpendDayFigures(date: date, amount: spent, fixedExtra: fixedExtra(key), phoneOnly: false)
        }
        return SpendDayFigures(date: date, amount: living(key), fixedExtra: fixedExtra(key), phoneOnly: bank[key] == nil && phone[key] != nil)
    }

    /// 本週（週一～週日），每天只算生活花費
    func currentWeek() -> SpendWeek {
        let monday: Date = SpendDates.monday(of: today)
        var days: [SpendWeekDay] = []
        var sum: Double? = nil
        var missing: [String] = []
        var hasMixedDays: Bool = false
        var fixedTotal: Double? = nil
        for offset in 0..<7 {
            let key: String = Formats.dayString(SpendDates.add(offset, to: monday))
            var amount: Double? = nil
            if key <= todayKey {
                // 今天那根跟「單日」、首頁「今日已花」同一個數字
                if key == todayKey, let spent = spentToday {
                    amount = spent
                } else {
                    amount = living(key)
                    if bankLiving[key] == nil && bank[key] != nil { hasMixedDays = true }
                }
                if let value = bankFixed[key] { fixedTotal = (fixedTotal ?? 0) + value }
                if bank[key] == nil && !(key == todayKey && livingToday != nil) { missing.append(key) }
            }
            if let value = amount { sum = (sum ?? 0) + value }
            days.append(SpendWeekDay(id: offset, key: key, amount: amount, isToday: key == todayKey))
        }

        var note: String? = nil
        if !missing.isEmpty {
            if let first = bank.keys.min(), let last = bank.keys.max() {
                note = missing.contains(where: { $0 < first }) ? "僅含本月資料" : "資料截至 " + SpendDates.short(last)
            } else {
                note = "尚無銀行資料"
            }
        }

        let mondayKey: String = days.first?.key ?? ""
        var fixedItems: [SpendFixedItem] = []
        for charge in charges {
            // 估計型沒有實扣金額，不列
            guard let date = charge.lastDate, let amount = charge.lastAmount,
                  date >= mondayKey, date <= todayKey else { continue }
            fixedItems.append(SpendFixedItem(id: charge.id, title: charge.title, amount: amount))
        }

        let range: String = SpendDates.short(mondayKey) + " – " + SpendDates.short(days.last?.key ?? "")
        return SpendWeek(days: days, total: sum, rangeLabel: range, note: note, hasMixedDays: hasMixedDays, fixedTotal: fixedTotal, fixedItems: fixedItems, hasChargeList: !charges.isEmpty)
    }
}
