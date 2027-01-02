// 角色：看懂電腦端產生的 snapshot.json（金錢快照）的翻譯官。
// 電腦端把帳本算成一包只有彙總數字的 JSON，這裡把它讀成 Swift 結構給各畫面用。
// 每一欄都用「寬鬆讀法」：欄位缺少或型別不對只會讓該欄變空，不會讓 App 當掉。
// v5 新增（DESIGN_v2）：liquid（可動用）、cards（卡費）、fixed_outflows（必定開支）、actions（待處理）、
// accounts[].available、generated_time、reconcile_issues、stale_days；全部 optional，後端還沒給就退回舊畫面。
// v8 新增（首頁）：week（本週與今日預算）、next_goal（下一個儲蓄目標）、holdings.after_cards（存款扣除卡費）。
import Foundation

private extension KeyedDecodingContainer {
    /// 讀不到或型別不對就回 nil，不丟錯。
    func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        let value: T? = try? self.decodeIfPresent(type, forKey: key)
        return value
    }
}

/// 陣列裡單筆解不開就留 nil，不讓整個陣列跟著失敗
private struct Skippable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

struct Snapshot: Decodable {
    let generatedAt: String?
    /// "HH:mm"，配合 generatedAt 顯示頁尾「資料日期 MM/DD HH:mm」
    let generatedTime: String?
    let currentMonth: String?
    let reconcileOk: Bool?
    /// 對帳沒過時的帳戶名清單（只有名稱）
    let reconcileIssues: [String]
    /// 電腦端定義幾天算過期；沒有就用 App 預設
    let staleDaysOverride: Int?
    let freeMoney: FreeMoney?
    let assets: Assets?
    /// 可動用（nil ＝ 後端尚未提供 → 首頁退回本月剩餘在最上面）
    let liquid: Liquid?
    /// nil ＝ 欄位不存在（區塊不顯示）；空陣列 ＝ 有欄位但沒有卡費
    let cards: [Card]?
    let fixedOutflows: [FixedOutflow]?
    let actions: [ActionItem]?
    /// v6：本月支出圓餅（程式算好的前幾大類）；nil ＝ 舊快照，退回 months 最後一個月
    let compo: Compo?
    /// v6：近三個月各類別並排；nil ＝ 舊快照，退回 months 最後三個月合計
    let recent3: Recent3?
    let months: [MonthBlock]
    let due: [DueItem]
    let pending: [PendingItem]
    let subscriptions: [Subscription]
    let cardMove: [String]
    /// 電腦端已配對進帳本的手動記帳 id；舊快照沒有這欄就是空陣列
    let matchedEntryIds: [String]
    /// v8：本週預算與今日預算；nil ＝ 舊快照
    let week: Week?
    /// v8：下一個還沒存到的目標；nil 時要再看 nextGoalAllReached 才知道是「全部達成」還是「沒有這欄」
    let nextGoal: NextGoal?
    /// v8：next_goal 欄位存在而且是 null（電腦端表示目標全部達成）
    let nextGoalAllReached: Bool
    /// v8：nil ＝ 舊快照，目前餘額退回 assets.total
    let holdings: Holdings?
    /// 固定扣款清單；電腦端稽核出錯時整個鍵不存在，畫面當成沒有資料
    let fixedCharges: [FixedCharge]
    /// 固定扣款核對日期 "yyyy-MM-dd"；沒有就是空字串
    let fixedChargesCheckedAt: String
    /// 走勢資料；nil ＝ 舊快照
    let trend: Trend?

    enum CodingKeys: String, CodingKey {
        case generatedAt = "generated_at"
        case generatedTime = "generated_time"
        case currentMonth = "current_month"
        case reconcileOk = "reconcile_ok"
        case reconcileIssues = "reconcile_issues"
        case staleDaysOverride = "stale_days"
        case freeMoney = "free_money"
        case assets, months, due, pending, subscriptions, liquid, cards, actions, compo, recent3
        case fixedOutflows = "fixed_outflows"
        case cardMove = "card_move"
        case matchedEntryIds = "matched_entry_ids"
        case week, holdings, trend
        case nextGoal = "next_goal"
        case fixedCharges = "fixed_charges"
        case fixedChargesCheckedAt = "fixed_charges_checked_at"
    }

    init(from decoder: Decoder) throws {
        // 最外層一定要是 JSON 物件；裡面每一欄容錯
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.lenient(String.self, .generatedAt)
        generatedTime = c.lenient(String.self, .generatedTime)
        currentMonth = c.lenient(String.self, .currentMonth)
        reconcileOk = c.lenient(Bool.self, .reconcileOk)
        reconcileIssues = c.lenient([String].self, .reconcileIssues) ?? []
        staleDaysOverride = c.lenient(Int.self, .staleDaysOverride)
        freeMoney = c.lenient(FreeMoney.self, .freeMoney)
        assets = c.lenient(Assets.self, .assets)
        liquid = c.lenient(Liquid.self, .liquid)
        cards = c.lenient([Card].self, .cards)
        fixedOutflows = c.lenient([FixedOutflow].self, .fixedOutflows)
        actions = c.lenient([ActionItem].self, .actions)
        compo = c.lenient(Compo.self, .compo)
        recent3 = c.lenient(Recent3.self, .recent3)
        months = c.lenient([MonthBlock].self, .months) ?? []
        due = c.lenient([DueItem].self, .due) ?? []
        pending = c.lenient([PendingItem].self, .pending) ?? []
        subscriptions = c.lenient([Subscription].self, .subscriptions) ?? []
        cardMove = c.lenient([String].self, .cardMove) ?? []
        matchedEntryIds = c.lenient([String].self, .matchedEntryIds) ?? []
        week = c.lenient(Week.self, .week)
        nextGoal = c.lenient(NextGoal.self, .nextGoal)
        // 「欄位是 null」和「沒有欄位」在畫面上是兩回事，所以這裡要分開記
        let goalIsNull: Bool? = try? c.decodeNil(forKey: .nextGoal)
        nextGoalAllReached = c.contains(.nextGoal) && (goalIsNull ?? false)
        holdings = c.lenient(Holdings.self, .holdings)
        trend = c.lenient(Trend.self, .trend)
        fixedCharges = c.lenient([FixedCharge].self, .fixedCharges) ?? []
        fixedChargesCheckedAt = c.lenient(String.self, .fixedChargesCheckedAt) ?? ""
    }

    /// 這筆手動記帳電腦端配對進帳本了嗎（以快照清單為準；entries.json 自己的 matched 欄位也算）
    func isMatched(_ entry: Entry) -> Bool {
        return entry.matched || matchedEntryIds.contains(entry.id)
    }

    /// 資料超過幾天算過期（App 預設；快照有 stale_days 就用快照的）
    static let defaultStaleDays: Int = 3

    var staleDays: Int {
        if let d = staleDaysOverride, d > 0 { return d }
        return Snapshot.defaultStaleDays
    }

    /// 對帳沒過（紅線：對帳全 OK 才報數字）
    var reconcileFailed: Bool { reconcileOk == false }

    /// 資料過期幾天；nil ＝ 沒過期（或日期不明）
    var staleByDays: Int? {
        guard let stamp = generatedAt, let days = Formats.daysFromToday(stamp) else { return nil }
        if -days > staleDays { return -days }
        return nil
    }

    /// 數字不可信的原因；nil 代表可信。
    var dataIssue: String? {
        if reconcileFailed { return "對帳未通過" }
        guard let stamp = generatedAt, Formats.daysFromToday(stamp) != nil else { return "資料日期不明" }
        if let n = staleByDays { return "資料已 \(n) 天未更新" }
        return nil
    }

    /// 本月那一塊
    var thisMonth: MonthBlock? {
        if let key = currentMonth {
            let found: MonthBlock? = months.first(where: { (m: MonthBlock) -> Bool in m.month == key })
            if found != nil { return found }
        }
        return months.last
    }

    /// v8：本週（週一到今天）生活費預算；數字全部由電腦端算好
    struct Week: Decodable {
        /// 本週週一 "yyyy-MM-dd"；快照不是今天時用來判斷有沒有跨週
        let start: String?
        let allowance: Double?
        let spent: Double?
        let left: Double?
        let daysLeft: Int?
        let perDay: Double?
        /// "ok" / "warn" / "over"
        let level: String?
        /// 快照當天開始時本週剩餘 ÷ 本週剩幾天（含當天）；已用完＝0
        let todayBudget: Double?
        /// 快照當天帳本裡的生活支出
        let todaySpent: Double?
        /// today_budget 是怎麼算的："week"＝照本週計畫；"payday"＝本週計畫用完，改照發薪日前可動用 ÷ 剩下天數。舊快照沒有這個欄位
        let todayBudgetBasis: String?
        /// 本週計畫超出多少（沒超出是 0）；舊快照沒有
        let overBy: Double?

        enum CodingKeys: String, CodingKey {
            case start, allowance, spent, left, level
            case daysLeft = "days_left"
            case perDay = "per_day"
            case todayBudget = "today_budget"
            case todaySpent = "today_spent"
            case todayBudgetBasis = "today_budget_basis"
            case overBy = "over_by"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            start = c.lenient(String.self, .start)
            allowance = c.lenient(Double.self, .allowance)
            spent = c.lenient(Double.self, .spent)
            left = c.lenient(Double.self, .left)
            daysLeft = c.lenient(Int.self, .daysLeft)
            perDay = c.lenient(Double.self, .perDay)
            level = c.lenient(String.self, .level)
            todayBudget = c.lenient(Double.self, .todayBudget)
            todaySpent = c.lenient(Double.self, .todaySpent)
            todayBudgetBasis = c.lenient(String.self, .todayBudgetBasis)
            overBy = c.lenient(Double.self, .overBy)
        }
    }

    /// v8：下一個儲蓄目標
    struct NextGoal: Decodable {
        let label: String?
        let target: Double?
        /// 累積金額
        let actual: Double?
        /// 尚差（電腦端算好，App 不自己減）
        let remaining: Double?
        /// 進度百分比 0～100
        let pct: Double?
        /// 存放帳戶名稱；舊快照是空陣列
        let accounts: [String]
        /// 存放銀行名稱；舊快照是空陣列
        let banks: [String]

        enum CodingKeys: String, CodingKey { case label, target, actual, remaining, pct, accounts, banks }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            label = c.lenient(String.self, .label)
            target = c.lenient(Double.self, .target)
            actual = c.lenient(Double.self, .actual)
            remaining = c.lenient(Double.self, .remaining)
            pct = c.lenient(Double.self, .pct)
            accounts = c.lenient([String].self, .accounts) ?? []
            banks = c.lenient([String].self, .banks) ?? []
        }
    }

    /// 走勢。首頁只讀資產那一塊
    struct Trend: Decodable {
        let assets: AssetSeries?

        enum CodingKeys: String, CodingKey { case assets }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            assets = c.lenient(AssetSeries.self, .assets)
        }
    }

    struct AssetSeries: Decodable {
        /// 舊到新，一天一筆
        let days: [AssetDay]

        enum CodingKeys: String, CodingKey { case days }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            days = c.lenient([AssetDay].self, .days) ?? []
        }
    }

    struct AssetDay: Decodable {
        let date: String
        let total: Double?
        /// 當天的存款合計；舊快照沒有
        let savings: Double?

        enum CodingKeys: String, CodingKey { case date, total, savings }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = c.lenient(String.self, .date) ?? ""
            total = c.lenient(Double.self, .total)
            savings = c.lenient(Double.self, .savings)
        }
    }

    /// 一天的帳本支出。spending 含固定支出；新快照另拆成 living＋fixed（兩者相加等於 spending）
    struct DaySpending: Decodable {
        let date: String
        let spending: Double?
        /// 生活花費；舊快照沒有
        let living: Double?
        /// 固定扣款與分期；舊快照沒有
        let fixed: Double?
        /// 當日明細；舊快照沒有就是空陣列，格式不對的那一筆略過
        let items: [DayItem]

        enum CodingKeys: String, CodingKey { case date, spending, living, fixed, items }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = c.lenient(String.self, .date) ?? ""
            spending = c.lenient(Double.self, .spending)
            living = c.lenient(Double.self, .living)
            fixed = c.lenient(Double.self, .fixed)
            let rows: [Skippable<DayItem>] = c.lenient([Skippable<DayItem>].self, .items) ?? []
            items = rows.compactMap { (row: Skippable<DayItem>) -> DayItem? in row.value }
        }
    }

    /// 當日明細的一筆。只有 amount 缺少或型別不對才整筆不收，少列一筆畫面看不出來；
    /// title 缺了是空字串、kind 缺少或不認得當 living，其餘欄位缺了只是不顯示
    struct DayItem: Decodable {
        /// "HH:MM"；沒有時間是 nil
        let time: String?
        /// 店名原文
        let title: String
        /// 支出為正、退款為負
        let amount: Double
        let category: String?
        /// "living" / "fixed"
        let kind: String
        /// 帳戶顯示名
        let account: String?
        /// 地點（街道）；缺欄位、型別不對或空字串都是 nil
        let place: String?
        /// 卡片帳單名稱原文（含付款管道字頭），命名店名用的鍵；缺欄位、型別不對或空白都是 nil
        let titleRaw: String?
        /// false ＝ 電腦端認不出這家店；其餘情況一律 true
        let titleKnown: Bool
        /// "alias" ＝ 標題已經是使用者命名的店名
        let titleSource: String?

        var isFixed: Bool { kind == "fixed" }

        enum CodingKeys: String, CodingKey {
            case time, title, amount, category, kind, account, place
            case titleRaw = "title_raw"
            case titleKnown = "title_known"
            case titleSource = "title_source"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            amount = try c.decode(Double.self, forKey: .amount)
            title = c.lenient(String.self, .title) ?? ""
            kind = c.lenient(String.self, .kind) ?? "living"
            time = c.lenient(String.self, .time)
            category = c.lenient(String.self, .category)
            account = c.lenient(String.self, .account)
            let street: String = (c.lenient(String.self, .place) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            place = street.isEmpty ? nil : street
            // 不改動原字串：它要跟店名檔的 raw 一字不差
            let raw: String = c.lenient(String.self, .titleRaw) ?? ""
            titleRaw = raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : raw
            titleKnown = c.lenient(Bool.self, .titleKnown) ?? true
            titleSource = c.lenient(String.self, .titleSource)
        }
    }

    /// v8：存款與卡費彙總。v14 首頁大字可切換「存款合計／扣卡後餘額」，多讀前兩欄
    struct Holdings: Decodable {
        let afterCards: Double?
        let depositTotal: Double?
        let cardDue: Double?

        enum CodingKeys: String, CodingKey {
            case afterCards = "after_cards"
            case depositTotal = "deposit_total"
            case cardDue = "card_due"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            afterCards = c.lenient(Double.self, .afterCards)
            depositTotal = c.lenient(Double.self, .depositTotal)
            cardDue = c.lenient(Double.self, .cardDue)
        }
    }

    struct FreeMoney: Decodable {
        let income: Double?
        let necessarySpent: Double?
        let necessaryDue: Double?
        let savingTarget: Double?
        let freeBudget: Double?
        let otherSpent: Double?
        let freeLeft: Double?
        let status: String?

        enum CodingKeys: String, CodingKey {
            case income, status
            case necessarySpent = "necessary_spent"
            case necessaryDue = "necessary_due"
            case savingTarget = "saving_target"
            case freeBudget = "free_budget"
            case otherSpent = "other_spent"
            case freeLeft = "free_left"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            income = c.lenient(Double.self, .income)
            necessarySpent = c.lenient(Double.self, .necessarySpent)
            necessaryDue = c.lenient(Double.self, .necessaryDue)
            savingTarget = c.lenient(Double.self, .savingTarget)
            freeBudget = c.lenient(Double.self, .freeBudget)
            otherSpent = c.lenient(Double.self, .otherSpent)
            freeLeft = c.lenient(Double.self, .freeLeft)
            status = c.lenient(String.self, .status)
        }
    }

    /// 可動用：每一欄都可能缺；available 缺就當整塊沒有
    struct Liquid: Decodable {
        let available: Double?
        let accountsAvailable: Double?
        let cardsUnbilledTotal: Double?
        let cardsStatementDueTotal: Double?
        let fixedOutflowsTotal: Double?
        let actionsDueTotal: Double?
        /// 本期儲蓄目標還差多少（後端有算才有；規格外欄位，有才顯示）
        let savingsGap: Double?
        let reserve: Double?
        let nextPayday: String?
        let daysToPayday: Int?
        let dailyAllowance: Double?
        /// v6：今日（快照最後一天）日期與已花、已花占今日額度的百分比（0～100）、是否超過
        let todayDate: String?
        let todaySpent: Double?
        let todaySpentPct: Double?
        let todayOver: Bool?

        enum CodingKeys: String, CodingKey {
            case available, reserve
            case todayDate = "today_date"
            case todaySpent = "today_spent"
            case todaySpentPct = "today_spent_pct"
            case todayOver = "today_over"
            case accountsAvailable = "accounts_available"
            case cardsUnbilledTotal = "cards_unbilled_total"
            case cardsStatementDueTotal = "cards_statement_due_total"
            case fixedOutflowsTotal = "fixed_outflows_total"
            case actionsDueTotal = "actions_due_total"
            case savingsGap = "savings_gap"
            case nextPayday = "next_payday"
            case daysToPayday = "days_to_payday"
            case dailyAllowance = "daily_allowance"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            available = c.lenient(Double.self, .available)
            accountsAvailable = c.lenient(Double.self, .accountsAvailable)
            cardsUnbilledTotal = c.lenient(Double.self, .cardsUnbilledTotal)
            cardsStatementDueTotal = c.lenient(Double.self, .cardsStatementDueTotal)
            fixedOutflowsTotal = c.lenient(Double.self, .fixedOutflowsTotal)
            actionsDueTotal = c.lenient(Double.self, .actionsDueTotal)
            savingsGap = c.lenient(Double.self, .savingsGap)
            reserve = c.lenient(Double.self, .reserve)
            nextPayday = c.lenient(String.self, .nextPayday)
            daysToPayday = c.lenient(Int.self, .daysToPayday)
            dailyAllowance = c.lenient(Double.self, .dailyAllowance)
            todayDate = c.lenient(String.self, .todayDate)
            todaySpent = c.lenient(Double.self, .todaySpent)
            todaySpentPct = c.lenient(Double.self, .todaySpentPct)
            todayOver = c.lenient(Bool.self, .todayOver)
        }

        /// 畫面上的「距發薪日」：next_payday 減手機今天；沒有或格式不對才用快照的 days_to_payday。
        /// 發薪日已過（資料沒更新）回 0。只供顯示；每日額度等金額的除法仍用快照的 daysToPayday
        var daysToPaydayFromToday: Int? {
            if let next = nextPayday, let days = Formats.daysFromToday(next) { return max(0, days) }
            guard let days = daysToPayday else { return nil }
            return max(0, days)
        }
    }

    /// v6：本月支出圓餅。segments 是前幾大類，rest 是其餘合併；欄位缺了就是空
    struct Compo: Decodable {
        let month: String?
        let total: Double?
        let segments: [CompoSegment]
        let rest: CompoRest?

        enum CodingKeys: String, CodingKey { case month, total, segments, rest }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            month = c.lenient(String.self, .month)
            total = c.lenient(Double.self, .total)
            segments = c.lenient([CompoSegment].self, .segments) ?? []
            rest = c.lenient(CompoRest.self, .rest)
        }
    }

    struct CompoSegment: Decodable, Identifiable {
        let name: String
        let amount: Double
        let pct: Double?
        var id: String { name }

        enum CodingKeys: String, CodingKey { case name, amount, pct }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            amount = c.lenient(Double.self, .amount) ?? 0
            pct = c.lenient(Double.self, .pct)
        }
    }

    struct CompoRest: Decodable {
        let count: Int?
        let amount: Double
        let pct: Double?

        enum CodingKeys: String, CodingKey { case count, amount, pct }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            count = c.lenient(Int.self, .count)
            amount = c.lenient(Double.self, .amount) ?? 0
            pct = c.lenient(Double.self, .pct)
        }
    }

    /// v6：近三個月（舊到新）各類別當月實數
    struct Recent3: Decodable {
        let months: [Recent3Month]
        let rows: [Recent3Row]
        let totals: [Double]

        enum CodingKeys: String, CodingKey { case months, rows, totals }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            months = c.lenient([Recent3Month].self, .months) ?? []
            rows = c.lenient([Recent3Row].self, .rows) ?? []
            totals = c.lenient([Double].self, .totals) ?? []
        }
    }

    struct Recent3Month: Decodable, Identifiable {
        let month: String
        let spending: Double
        let settled: Bool
        var id: String { month }

        enum CodingKeys: String, CodingKey { case month, spending, settled }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            month = c.lenient(String.self, .month) ?? ""
            spending = c.lenient(Double.self, .spending) ?? 0
            settled = c.lenient(Bool.self, .settled) ?? false
        }
    }

    struct Recent3Row: Decodable, Identifiable {
        let name: String
        let necessary: Bool
        let amounts: [Double]
        var id: String { name }

        enum CodingKeys: String, CodingKey { case name, necessary, amounts }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            necessary = c.lenient(Bool.self, .necessary) ?? false
            amounts = c.lenient([Double].self, .amounts) ?? []
        }
    }

    /// 一張卡：未出帳、已出帳未繳
    struct Card: Decodable, Identifiable {
        let name: String
        /// "credit" / "debit"；簽帳金融卡不列進卡費（已反映在帳戶可用餘額）
        let kind: String
        let unbilled: Double
        let closingDate: String
        let statementAmount: Double?
        let statementDueDate: String
        let statementPaid: Bool
        let asOf: String
        let stale: Bool
        var id: String { name }

        var isCredit: Bool { kind != "debit" }
        /// 已出帳且還沒繳的金額；nil ＝ 沒有要顯示的
        var statementDue: Double? {
            guard let amt = statementAmount, !statementPaid, amt > 0 else { return nil }
            return amt
        }

        enum CodingKeys: String, CodingKey {
            case name, kind, unbilled, stale
            case closingDate = "closing_date"
            case statementAmount = "statement_amount"
            case statementDueDate = "statement_due_date"
            case statementPaid = "statement_paid"
            case asOf = "as_of"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            kind = c.lenient(String.self, .kind) ?? "credit"
            unbilled = c.lenient(Double.self, .unbilled) ?? 0
            closingDate = c.lenient(String.self, .closingDate) ?? ""
            statementAmount = c.lenient(Double.self, .statementAmount)
            statementDueDate = c.lenient(String.self, .statementDueDate) ?? ""
            statementPaid = c.lenient(Bool.self, .statementPaid) ?? false
            asOf = c.lenient(String.self, .asOf) ?? ""
            stale = c.lenient(Bool.self, .stale) ?? false
        }
    }

    /// 必定開支一筆（到下次發薪日前會扣的固定支出）
    struct FixedOutflow: Decodable, Identifiable {
        let title: String
        let amount: Double
        let date: String
        let account: String
        let auto: Bool
        let paid: Bool
        var id: String { date + title }

        enum CodingKeys: String, CodingKey {
            case title, amount, date, account, auto, paid
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = c.lenient(String.self, .title) ?? "—"
            amount = c.lenient(Double.self, .amount) ?? 0
            date = c.lenient(String.self, .date) ?? ""
            account = c.lenient(String.self, .account) ?? ""
            auto = c.lenient(Bool.self, .auto) ?? true
            paid = c.lenient(Bool.self, .paid) ?? false
        }
    }

    /// 固定扣款一筆；清單順序由電腦端排好（需核對的在前），App 不重排
    struct FixedCharge: Decodable, Identifiable {
        /// 列識別只能用 id：title 可能重複
        let id: String
        let title: String
        let category: String
        /// "月" / "年"
        let period: String
        /// 設定金額（估計型＝估計值）
        let amount: Double?
        /// 1～31；0＝估計型或未設日子
        let day: Int
        let account: String
        let lastDate: String?
        let lastAmount: Double?
        /// 只有估計型有：近三個月平均，不是實扣
        let averageAmount: Double?
        let nextDate: String?
        let paid: Bool
        /// "一致" / "不同" / "未設定" / "無紀錄"
        let check: String
        let diffs: [String]
        let estimate: Bool

        var isYearly: Bool { period == "年" }

        /// 電腦端判定日期不符
        var hasDateDifference: Bool {
            return check == "不同" && diffs.contains { (line: String) -> Bool in line.hasPrefix("日期") }
        }

        /// 實扣減設定（整數元）。電腦端沒判定金額不符就是 nil：有些項目刻意不比金額，不能自己標多扣
        var amountDifference: Double? {
            guard check == "不同",
                  diffs.contains(where: { (line: String) -> Bool in line.hasPrefix("金額") }),
                  let actual = lastAmount,
                  let planned = amount else { return nil }
            let difference: Double = (actual - planned).rounded()
            return difference == 0 ? nil : difference
        }

        /// 與扣款紀錄不符時列上顯示的字；相符是 nil。估計項目本來就會跟實扣不同，不標
        var mismatchLabel: String? {
            if estimate { return nil }
            switch check {
            case "不同":
                let amountDiff: Bool = diffs.contains { (line: String) -> Bool in line.hasPrefix("金額") }
                let dateDiff: Bool = diffs.contains { (line: String) -> Bool in line.hasPrefix("日期") }
                if amountDiff && dateDiff { return "金額、日期不符" }
                if amountDiff { return "金額不符" }
                if dateDiff { return "日期不符" }
                return "與紀錄不符"
            case "未設定": return "未設定扣款"
            case "無紀錄": return "尚無扣款紀錄"
            default: return nil
            }
        }

        /// 列上的「待核對」標籤與各處「待核對 N 項」共用：
        /// 還沒扣、也沒有任何扣款紀錄的新項目不算待核對（展開明細仍寫 mismatchLabel 的原句）
        var reviewLabel: String? {
            if !paid && check == "無紀錄" { return nil }
            return mismatchLabel
        }

        enum CodingKeys: String, CodingKey {
            case id, title, category, period, amount, day, account, paid, check, diffs, estimate
            case lastDate = "last_date"
            case lastAmount = "last_amount"
            case averageAmount = "average_amount"
            case nextDate = "next_date"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // 缺 id 時給亂數，避免多列共用同一個識別而互相蓋掉
            id = c.lenient(String.self, .id) ?? UUID().uuidString
            title = c.lenient(String.self, .title) ?? "—"
            category = c.lenient(String.self, .category) ?? ""
            period = c.lenient(String.self, .period) ?? ""
            amount = c.lenient(Double.self, .amount)
            day = c.lenient(Int.self, .day) ?? 0
            account = c.lenient(String.self, .account) ?? ""
            lastDate = c.lenient(String.self, .lastDate)
            lastAmount = c.lenient(Double.self, .lastAmount)
            averageAmount = c.lenient(Double.self, .averageAmount)
            nextDate = c.lenient(String.self, .nextDate)
            paid = c.lenient(Bool.self, .paid) ?? false
            // 缺核對結果不當成異常，免得每列都掛標記
            check = c.lenient(String.self, .check) ?? "一致"
            diffs = c.lenient([String].self, .diffs) ?? []
            estimate = c.lenient(Bool.self, .estimate) ?? false
        }
    }

    /// 待處理一筆：kind 決定左側標籤，target 決定點了去哪
    struct ActionItem: Decodable, Identifiable {
        let kind: String
        let title: String
        let date: String
        let amount: Double?
        let count: Int?
        let target: String
        var id: String { kind + "|" + title + "|" + date }

        enum CodingKeys: String, CodingKey {
            case kind, title, date, amount, count, target
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = c.lenient(String.self, .kind) ?? "todo"
            title = c.lenient(String.self, .title) ?? "—"
            date = c.lenient(String.self, .date) ?? ""
            amount = c.lenient(Double.self, .amount)
            count = c.lenient(Int.self, .count)
            target = c.lenient(String.self, .target) ?? ""
        }

        /// App 自己補的列（對帳未通過、未設定發薪日、後端缺欄位、舊快照退回）
        init(kind: String, title: String, date: String, amount: Double?, count: Int?, target: String) {
            self.kind = kind
            self.title = title
            self.date = date
            self.amount = amount
            self.count = count
            self.target = target
        }

        /// 左側 2～4 字標籤（規格 3.2）；不認得的 kind 當「事項」
        var label: String {
            switch kind {
            case "pay": return "待繳"
            case "transfer": return "待轉帳"
            case "confirm": return "待確認"
            case "data": return "待補資料"
            case "setup": return "設定"
            default: return "事項"
            }
        }
    }

    struct Assets: Decodable {
        let total: Double?
        let accounts: [Account]
        let notCounted: [String]

        enum CodingKeys: String, CodingKey {
            case total, accounts
            case notCounted = "not_counted"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            total = c.lenient(Double.self, .total)
            accounts = c.lenient([Account].self, .accounts) ?? []
            notCounted = c.lenient([String].self, .notCounted) ?? []
        }
    }

    struct Account: Decodable, Identifiable {
        let name: String
        let balance: Double
        /// 可用餘額（含未入帳簽帳扣款）；沒有就退回 balance
        let available: Double?
        /// 帳本最後一筆交易的日期
        let asOf: String
        /// 最後一次確認餘額的日期（stale 看的是這個）；舊快照沒有這欄是空字串
        let seen: String
        let stale: Bool
        var id: String { name }

        var shownBalance: Double { available ?? balance }

        enum CodingKeys: String, CodingKey {
            case name, balance, stale, available, seen
            case asOf = "as_of"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            balance = c.lenient(Double.self, .balance) ?? 0
            available = c.lenient(Double.self, .available)
            asOf = c.lenient(String.self, .asOf) ?? ""
            seen = c.lenient(String.self, .seen) ?? ""
            stale = c.lenient(Bool.self, .stale) ?? false
        }
    }

    struct MonthBlock: Decodable, Identifiable {
        let month: String
        let income: Double
        let spending: Double
        let left: Double
        let settled: Bool
        let categories: [CategoryAmount]
        /// 每日支出；舊快照是空陣列
        let daily: [DaySpending]
        var id: String { month }

        enum CodingKeys: String, CodingKey {
            case month, income, spending, left, settled, categories, daily
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            month = c.lenient(String.self, .month) ?? ""
            income = c.lenient(Double.self, .income) ?? 0
            spending = c.lenient(Double.self, .spending) ?? 0
            left = c.lenient(Double.self, .left) ?? 0
            settled = c.lenient(Bool.self, .settled) ?? false
            categories = c.lenient([CategoryAmount].self, .categories) ?? []
            daily = c.lenient([DaySpending].self, .daily) ?? []
        }
    }

    struct CategoryAmount: Decodable, Identifiable {
        let name: String
        let amount: Double
        let pct: Double?
        let necessary: Bool
        var id: String { name }

        enum CodingKeys: String, CodingKey {
            case name, amount, pct, necessary
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            amount = c.lenient(Double.self, .amount) ?? 0
            pct = c.lenient(Double.self, .pct)
            necessary = c.lenient(Bool.self, .necessary) ?? false
        }
    }

    struct DueItem: Decodable, Identifiable {
        let title: String
        let date: String
        let amount: Double?
        let paidGuess: Bool
        var id: String { date + title }

        enum CodingKeys: String, CodingKey {
            case title, date, amount
            case paidGuess = "paid_guess"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = c.lenient(String.self, .title) ?? "—"
            date = c.lenient(String.self, .date) ?? ""
            amount = c.lenient(Double.self, .amount)
            paidGuess = c.lenient(Bool.self, .paidGuess) ?? false
        }
    }

    /// 待補資料：只取日期＋金額＋類別（隱私規則：不顯示店名與問題原文）
    struct PendingItem: Decodable, Identifiable {
        let date: String
        let amount: Double
        let category: String
        var id: String { date + category + String(amount) }

        enum CodingKeys: String, CodingKey {
            case date, amount, category
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = c.lenient(String.self, .date) ?? ""
            amount = c.lenient(Double.self, .amount) ?? 0
            category = c.lenient(String.self, .category) ?? "—"
        }
    }

    struct Subscription: Decodable, Identifiable {
        let name: String
        let amount: Double
        let period: String
        let note: String
        var id: String { name + period }

        enum CodingKeys: String, CodingKey {
            case name, amount, period, note
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = c.lenient(String.self, .name) ?? "—"
            amount = c.lenient(Double.self, .amount) ?? 0
            period = c.lenient(String.self, .period) ?? ""
            note = c.lenient(String.self, .note) ?? ""
        }
    }
}
