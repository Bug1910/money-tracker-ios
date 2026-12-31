// 角色：算「本月剩餘」與「可動用」的小會計。
// 電腦端快照不知道手機上剛記的手動記帳（還沒被電腦配對進帳本），所以這裡先把它們扣掉，
// 讓首頁數字即時反映剛花的錢。公式本身由電腦端算好，這裡只做加減。
// - 本月剩餘（BudgetFigures）：只扣「本月、未配對、非必要」（必要的已在預算裡）
// - 可動用（LiquidFigures）：扣「本月、未配對」全部（現金已經出去了，不分必要／非必要）
// - v8 首頁（HomeFigures）：目前餘額、儲蓄目標、今日預算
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
    /// 其中「今天」記的合計（已含在 necessary／other 裡，不重複加）
    let today: Double
    var all: Double { necessary + other }

    static func make(snapshot: Snapshot, entries: [Entry], now: Date = Date()) -> UnsyncedEntries {
        let monthKey: String = snapshot.currentMonth ?? ""
        var other: Double = 0
        var necessary: Double = 0
        var today: Double = 0
        let todayKey: String = Formats.dayString(now)
        for entry in entries {
            if snapshot.isMatched(entry) { continue }
            let isToday: Bool = entry.date == todayKey
            // 今天記的一律算（現金今天就出去了），其他日期只算快照當月
            if !monthKey.isEmpty && !entry.date.hasPrefix(monthKey) && !isToday { continue }
            if isToday { today += entry.amount }
            if entry.necessary {
                necessary += entry.amount
            } else {
                other += entry.amount
            }
        }
        return UnsyncedEntries(necessary: necessary, other: other, today: today)
    }

    /// 支出合計與支出分布只有電腦端帳本的數字；回傳「未含手機記帳 N 筆　金額」，該月（"yyyy-MM"）沒有未配對記帳就是 nil
    static func excludedNote(snapshot: Snapshot, entries: [Entry], month: String) -> String? {
        if month.isEmpty { return nil }
        var count: Int = 0
        var sum: Double = 0
        for entry in entries where !snapshot.isMatched(entry) && entry.date.hasPrefix(month) {
            count += 1
            sum += entry.amount
        }
        if count == 0 { return nil }
        return "未含手機記帳 \(count) 筆　" + Formats.money(sum)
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

    /// 每日額度：可動用 ÷ 距發薪天數，無條件捨去；可動用 ≤ 0 或沒有天數就 nil
    var dailyAllowance: Double? {
        guard let days = liquid.daysToPayday, days > 0, available > 0 else { return nil }
        return (available / Double(days)).rounded(.down)
    }

    static func make(snapshot: Snapshot, entries: [Entry]) -> LiquidFigures? {
        guard let liquid = snapshot.liquid, let base = liquid.available else { return nil }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries)
        return LiquidFigures(liquid: liquid, baseAvailable: base, unsyncedAll: unsynced.all)
    }
}

/// v6 首頁「今天還能花」：快照今日額度 − 今天手機上記的、電腦還沒配對的合計（App 端只做加減）。
/// - 今天以前記的未配對花費，先從可動用扣掉再重算額度（可動用 ÷ 距發薪天數，無條件捨去），今天記的則直接從額度扣
/// - 今天已花＝快照今日已花（日期是今天才算）＋今天手記
/// - 圓環＝快照 today_spent_pct（沒有就沒有環）再加上手記占額度的百分比，夾在 0～100
struct TodayFigures {
    let allowance: Double
    let spentToday: Double
    let left: Double
    let ringPct: Double?

    var isOver: Bool { left < 0 }

    static func make(snapshot: Snapshot, entries: [Entry]) -> TodayFigures? {
        guard let liquid = snapshot.liquid, let base = liquid.available else { return nil }
        let unsynced: UnsyncedEntries = UnsyncedEntries.make(snapshot: snapshot, entries: entries)
        let earlier: Double = unsynced.all - unsynced.today
        var allowance: Double
        if base - earlier <= 0 {
            allowance = 0
        } else if earlier == 0, let given = liquid.dailyAllowance {
            allowance = given
        } else if let days = liquid.daysToPayday, days > 0 {
            allowance = ((base - earlier) / Double(days)).rounded(.down)
        } else if let given = liquid.dailyAllowance {
            allowance = given
        } else {
            return nil
        }
        if allowance < 0 { allowance = 0 }
        let todayKey: String = Formats.dayString(Date())
        let snapIsToday: Bool = liquid.todayDate == todayKey
        let snapSpent: Double = snapIsToday ? (liquid.todaySpent ?? 0) : 0
        let spent: Double = snapSpent + unsynced.today
        var ring: Double? = nil
        if let pct = liquid.todaySpentPct {
            let basePct: Double = snapIsToday ? pct : 0
            let extra: Double = allowance > 0 ? unsynced.today * 100 / allowance : 0
            ring = min(max(basePct + extra, 0), 100)
        }
        return TodayFigures(allowance: allowance, spentToday: spent, left: allowance - unsynced.today, ringPct: ring)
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

/// v8 首頁「今日預算」卡的數字
struct HomeTodayBudget {
    /// 今日預算：今天的快照用 week.today_budget；不是今天但仍同一週的快照用 week.per_day
    let budget: Double
    /// 今日已用：今天的快照的 week.today_spent（不是今天的快照算 0）＋手機今天記、尚未配對的合計
    let used: Double
    /// 剩餘＝max(0, budget − used)
    let remaining: Double
    /// 超出或用完時小字要顯示的今日預算剩餘（算法見 usedUpRemaining）；其他狀態與舊快照用不到，是 0
    let usedUpRemaining: Double
    /// 已用完：week.level 是 "over"、budget ≤ 0，或本週已用（含今天未配對記帳）超過本週預算
    let isUsedUp: Bool
    /// 「本週可用 Y・N 天」的 Y：week.left −手機今天記、尚未配對的合計；缺資料是 nil
    let weekLeft: Double?
    /// 同一行的 N；快照不是今天時剩幾天已經對不上，是 nil
    let weekDaysLeft: Int?
    /// 「使用金額 X / 額度」的額度；缺資料是 nil
    let weekAllowance: Double?
    /// 同一行的 X：week.spent ＋手機今天記、尚未配對的合計
    let weekSpent: Double?
    /// 「超出 Z」＝weekSpent − weekAllowance；沒有超出或缺資料是 nil
    let weekOver: Double?
}

/// v8 首頁數字。電腦端算好的快照，App 只做加減。
/// 對帳未通過時一律不給數字：balance、today 是 nil，goal 是 .hidden，畫面看 isReconcileFailed 顯示原因。
/// 可動用金額與距發薪日不在這裡，沿用 LiquidFigures。
struct HomeFigures {
    let isReconcileFailed: Bool
    /// 快照的 generated_at 是不是今天
    let isSnapshotToday: Bool
    /// 目前餘額＝(holdings.after_cards，沒有就 assets.total) − 尚未配對記帳合計；兩個來源都沒有就是 nil。可能是負數
    let balance: Double?
    let goal: HomeGoalState
    /// nil ＝ 今日預算卡不顯示（快照沒有 week、缺 today_budget／per_day，或舊快照已跨週）
    let today: HomeTodayBudget?

    static func make(snapshot: Snapshot, entries: [Entry], today: Date = Date()) -> HomeFigures {
        let todayKey: String = Formats.dayString(today)
        let isSnapshotToday: Bool = snapshot.generatedAt == todayKey
        if snapshot.reconcileFailed {
            return HomeFigures(isReconcileFailed: true, isSnapshotToday: isSnapshotToday, balance: nil, goal: .hidden, today: nil)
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

        return HomeFigures(
            isReconcileFailed: false,
            isSnapshotToday: isSnapshotToday,
            balance: balance,
            goal: goal,
            today: todayBudget(week: snapshot.week, liquid: snapshot.liquid, isSnapshotToday: isSnapshotToday, unsyncedToday: unsynced.today, unsyncedEarlier: unsynced.all - unsynced.today, today: today)
        )
    }

    /// today 是否落在 start（週一，"yyyy-MM-dd"）起算的七天內；start 缺或格式不對回 false
    private static func isInWeek(start: String?, today: Date) -> Bool {
        guard let start = start else { return false }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        guard let first = f.date(from: start) else { return false }
        let cal = Calendar.current
        let from: Date = cal.startOfDay(for: first)
        let to: Date = cal.startOfDay(for: today)
        guard let offset = cal.dateComponents([.day], from: from, to: to).day else { return false }
        return offset >= 0 && offset < 7
    }

    /// 本週計畫額度花完後的今日預算剩餘。花完不代表今天完全不用花錢，所以改由發薪前可動用平均分給剩下的天數
    private static func usedUpRemaining(week: Snapshot.Week, liquid: Snapshot.Liquid?, unsyncedToday: Double, unsyncedEarlier: Double, todayKey: String) -> Double {
        // 電腦端標明已照發薪日前可動用算好：直接用它的今日預算，App 只扣今天已花與手機尚未入帳的記帳，兩邊數字才會一致
        if week.todayBudgetBasis == "payday", let payday = week.todayBudget {
            let paydaySpent: Double = week.todaySpent ?? 0
            return max(0, payday - paydaySpent - unsyncedToday)
        }
        // 以下是舊快照（沒有 basis）或今天中途才用完本週計畫的退路
        // 快照的今日預算扣完今天花費仍有剩才沿用；扣完是 0 可能只是電腦端仍按週額度計算，要改由可動用自算
        if let given = week.todayBudget, given > 0 {
            let givenSpent: Double = week.todaySpent ?? 0
            let givenLeft: Double = given - givenSpent - unsyncedToday
            if givenLeft > 0 { return givenLeft }
        }
        guard let liquid = liquid, let available = liquid.available else { return 0 }
        guard let days = liquid.daysToPayday, days >= 1 else { return 0 }
        // today_spent 屬於別天時不能算進今天
        let isSpentToday: Bool = liquid.todayDate == todayKey
        let spent: Double = isSpentToday ? (liquid.todaySpent ?? 0) : 0
        // available 已扣掉今天帳本上的支出，加回去才是今天開始時的金額
        // 今天以前、電腦尚未配對的記帳也要扣，才會跟畫面上的「發薪前還可使用」對得起來
        let startPool: Double = available + spent - unsyncedEarlier
        let start: Double = (startPool / Double(days)).rounded(.down)
        if start <= 0 { return 0 }
        return max(0, start - spent - unsyncedToday)
    }

    private static func todayBudget(week: Snapshot.Week?, liquid: Snapshot.Liquid?, isSnapshotToday: Bool, unsyncedToday: Double, unsyncedEarlier: Double, today: Date) -> HomeTodayBudget? {
        guard let week = week else { return nil }
        // 舊快照只在同一週內沿用；跨週後那週的預算已不適用
        if !isSnapshotToday && !isInWeek(start: week.start, today: today) { return nil }
        let source: Double? = isSnapshotToday ? week.todayBudget : week.perDay
        guard let budget = source else { return nil }
        let used: Double = HomeCalc.spentToday(week: week, isSnapshotToday: isSnapshotToday, unsyncedToday: unsyncedToday)
        var weekSpent: Double? = nil
        if let spent = week.spent {
            weekSpent = spent + unsyncedToday
        }
        var weekOver: Double? = nil
        if let spent = weekSpent, let allowance = week.allowance, spent > allowance {
            weekOver = spent - allowance
        }
        let isUsedUp: Bool = week.level == "over" || budget <= 0 || weekOver != nil
        // 本週已用完時剩餘一律是 0（舊快照的 per_day 可能仍大於 0）
        let remaining: Double = isUsedUp ? 0 : max(0, budget - used)
        var overRemaining: Double = 0
        if isUsedUp && isSnapshotToday {
            let todayKey: String = Formats.dayString(today)
            overRemaining = usedUpRemaining(week: week, liquid: liquid, unsyncedToday: unsyncedToday, unsyncedEarlier: unsyncedEarlier, todayKey: todayKey)
        }
        var weekLeft: Double? = nil
        if let left = week.left {
            weekLeft = left - unsyncedToday
        }
        var weekDaysLeft: Int? = nil
        if isSnapshotToday, let days = week.daysLeft, days > 0 {
            weekDaysLeft = days
        }
        return HomeTodayBudget(
            budget: budget,
            used: used,
            remaining: remaining,
            usedUpRemaining: overRemaining,
            isUsedUp: isUsedUp,
            weekLeft: weekLeft,
            weekDaysLeft: weekDaysLeft,
            weekAllowance: week.allowance,
            weekSpent: weekSpent,
            weekOver: weekOver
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
    /// 今日預算格與支出分析的「單日」共用，兩處數字才會一致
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
        // 手機剛記的錢兩邊都扣，算式「存款合計 − 信用卡應繳」才會等於扣卡後餘額
        let unsynced: Double = UnsyncedEntries.make(snapshot: snapshot, entries: entries).all
        return HomeBalancePair(deposit: deposit - unsynced, cardDue: cardDue, afterCards: afterCards - unsynced)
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
        return "\(parts.month ?? 0) 月 \(parts.day ?? 0) 日 週" + names[index]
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

struct SpendWeek {
    let days: [SpendWeekDay]
    let total: Double?
    /// "M/D – M/D"
    let rangeLabel: String
    /// 資料不完整的說明
    let note: String?
    /// 今天帳本上的固定與分期支出，沒算在今天那根長條與週累計裡
    let todayFixedExtra: Double?
    /// 本週生活費「已用／額度」；快照不是本週的就是 nil
    let livingSpent: Double?
    let livingAllowance: Double?
}

/// 單日畫面的內容
struct SpendDayFigures {
    let date: Date
    let amount: Double?
    /// 今天帳本上另有、不算在「今日已花」裡的固定與分期支出
    let fixedExtra: Double?
    /// 這天沒有銀行資料，amount 只有手機記帳
    let phoneOnly: Bool
}

/// 每日支出序列：電腦端帳本的每日合計＋手機尚未配對的記帳
struct SpendSeries {
    private let bank: [String: Double]
    private let phone: [String: Double]
    private let today: Date
    private let todayKey: String
    /// 快照是今天時的今日生活支出
    private let livingToday: Double?
    private let week: Snapshot.Week?

    static func make(snapshot: Snapshot, entries: [Entry], now: Date = Date()) -> SpendSeries {
        var bank: [String: Double] = [:]
        for month in snapshot.months {
            for day in month.daily {
                if let spending = day.spending { bank[day.date] = spending }
            }
        }
        var phone: [String: Double] = [:]
        for entry in entries where !snapshot.isMatched(entry) {
            phone[entry.date, default: 0] += entry.amount
        }
        let todayKey: String = Formats.dayString(now)
        // 快照是今天且有本週資料時，跟今日預算格一樣缺 today_spent 就當 0
        var living: Double? = nil
        if snapshot.generatedAt == todayKey, let week = snapshot.week {
            living = week.todaySpent ?? 0
        }
        return SpendSeries(bank: bank, phone: phone, today: now, todayKey: todayKey, livingToday: living, week: snapshot.week)
    }

    /// 某天的全部支出；沒有任何資料是 nil
    private func total(_ key: String) -> Double? {
        if let value = bank[key] { return value + (phone[key] ?? 0) }
        return phone[key]
    }

    /// 今天的生活支出（跟今日預算格的「已花」同一個算法）；快照不是今天是 nil
    private var spentToday: Double? {
        if livingToday == nil { return nil }
        return HomeCalc.spentToday(week: week, isSnapshotToday: true, unsyncedToday: phone[todayKey] ?? 0)
    }

    /// 今天帳本上超出生活支出的部分（固定與分期）；不足 1 元不提
    private var fixedExtraToday: Double? {
        guard let living = livingToday, let value = bank[todayKey] else { return nil }
        let extra: Double = value - living
        return extra >= 1 ? extra : nil
    }

    /// 快照有沒有帳本的每日支出（舊格式沒有）
    var hasDailyData: Bool {
        return !bank.isEmpty
    }

    /// 可以往回看幾天（到最早一天有銀行資料為止）
    var maxDaysBack: Int {
        guard let first = bank.keys.min(), let date = SpendDates.date(first) else { return 0 }
        return max(0, SpendDates.days(from: date, to: today))
    }

    /// back＝往回幾天，0 是今天
    func day(back: Int) -> SpendDayFigures {
        let date: Date = SpendDates.add(-back, to: today)
        let key: String = Formats.dayString(date)
        if key == todayKey, let spent = spentToday {
            return SpendDayFigures(date: date, amount: spent, fixedExtra: fixedExtraToday, phoneOnly: false)
        }
        return SpendDayFigures(date: date, amount: total(key), fixedExtra: nil, phoneOnly: bank[key] == nil && phone[key] != nil)
    }

    /// 本週（週一～週日）
    func currentWeek() -> SpendWeek {
        let monday: Date = SpendDates.monday(of: today)
        var days: [SpendWeekDay] = []
        var sum: Double? = nil
        var missing: [String] = []
        for offset in 0..<7 {
            let key: String = Formats.dayString(SpendDates.add(offset, to: monday))
            var amount: Double? = nil
            if key <= todayKey {
                // 今天那根跟「單日」、今日預算格的已花同一個數字
                if key == todayKey, let spent = spentToday {
                    amount = spent
                } else {
                    amount = total(key)
                }
                if bank[key] == nil && !(key == todayKey && livingToday != nil) { missing.append(key) }
            }
            if let value = amount { sum = (sum ?? 0) + value }
            days.append(SpendWeekDay(id: offset, key: key, amount: amount, isToday: key == todayKey))
        }

        var note: String? = nil
        if !missing.isEmpty {
            if let first = bank.keys.min(), let last = bank.keys.max() {
                note = missing.contains(where: { $0 < first }) ? "僅含本月資料" : "銀行資料至 " + SpendDates.short(last)
            } else {
                note = "尚無銀行資料"
            }
        }

        let mondayKey: String = days.first?.key ?? ""
        var livingSpent: Double? = nil
        var livingAllowance: Double? = nil
        if let week = week, week.start == mondayKey, let spent = week.spent, let allowance = week.allowance {
            var unsynced: Double = 0
            for day in days where day.key <= todayKey { unsynced += phone[day.key] ?? 0 }
            livingSpent = spent + unsynced
            livingAllowance = allowance
        }

        let range: String = SpendDates.short(mondayKey) + " – " + SpendDates.short(days.last?.key ?? "")
        return SpendWeek(days: days, total: sum, rangeLabel: range, note: note, todayFixedExtra: fixedExtraToday, livingSpent: livingSpent, livingAllowance: livingAllowance)
    }
}
