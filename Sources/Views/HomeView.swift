// 角色：首頁（v10「今日額度儀表」款）。最上面是標題列（資料不是今天時右側標資料日期），下面由上到下：
// ① 今日預算（半圓儀表＋今日記帳＋發薪日前可動用）  ② 本週生活費（超過額度時收掉）  ③ 儲蓄目標＋目前餘額  ④ 支出分布
// 金額全部來自電腦端快照；App 只把「手機上剛記、電腦尚未配對」的記帳加減進去（見 BudgetCalc.swift 的 HomeFigures）。
// 距發薪日的天數照手機當天日期算；快照缺哪一塊就不畫哪一塊。超過額度用中性色呈現。
import SwiftUI
import Charts

struct HomeView: View {
    let snapshot: Snapshot
    let entries: [Entry]
    /// 記帳畫面是否蓋在上面
    let isCovered: Bool
    /// 是否正在重新讀取（首頁不用導覽列，小轉圈畫在標題列）
    let isBusy: Bool
    /// 記帳紀錄面板要刪除與復原，需要直接操作資料
    @ObservedObject var store: FolderStore

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showRecent: Bool = false

    /// 記帳畫面開啟前的記帳清單：收起後才換成新的，數字與儀表的過渡才看得到
    @State private var heldEntries: [Entry]? = nil

    private var shownEntries: [Entry] {
        return heldEntries ?? entries
    }

    var body: some View {
        let figures: HomeFigures = HomeFigures.make(snapshot: snapshot, entries: shownEntries)
        return VStack(spacing: 0) {
            HomeHeader(isBusy: isBusy, badge: figures.isSnapshotToday ? nil : staleBadge)
            scroll(figures: figures)
                // 內容往上捲到標題列下緣時漸層淡出，字不會被硬切一半
                .overlay(alignment: .top) {
                    LinearGradient(colors: [Theme.bg, Theme.bg.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 12)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
        .background(Theme.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: isCovered) { (_: Bool, covered: Bool) in
            heldEntries = covered ? entries : nil
        }
        .sheet(isPresented: $showRecent) {
            RecentEntriesSheet(snapshot: snapshot, store: store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
    }

    private func scroll(figures: HomeFigures) -> some View {
        let liquidFigures: LiquidFigures? = LiquidFigures.make(snapshot: snapshot, entries: shownEntries)
        let showMain: Bool = figures.today != nil || figures.isReconcileFailed || snapshot.liquid != nil
        var showSavings: Bool = figures.balance != nil
        if case .hidden = figures.goal {} else { showSavings = true }
        let recentRow = HomeRecentRow(todayEntries: RecentEntries.ofToday(shownEntries), action: { showRecent = true })
        // 大字級時卡片變高，底部多留空間，最後幾張卡才能完整捲到記帳鈕上方
        let bottomSpace: CGFloat = dynamicTypeSize >= DynamicTypeSize.xxLarge ? 96 : 16
        return ScrollView {
            VStack(spacing: 10) {
                if let issue = notice {
                    Label(issue, systemImage: "clock.arrow.circlepath")
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if showMain {
                    HomeBudgetCard(
                        today: figures.today,
                        isReconcileFailed: figures.isReconcileFailed,
                        isSnapshotToday: figures.isSnapshotToday,
                        dataDate: dataDate,
                        hasLiquid: snapshot.liquid != nil,
                        available: figures.isReconcileFailed ? nil : liquidFigures?.available,
                        days: snapshot.liquid?.daysToPaydayFromToday,
                        nextPayday: snapshot.liquid?.nextPayday,
                        weekStart: snapshot.week?.start,
                        recentRow: recentRow
                    )
                    .modifier(RiseIn(delay: 0))
                } else {
                    // 沒有儀表卡時，剛記的帳仍要看得到
                    recentRow
                        .mtCard(vertical: 14)
                        .modifier(RiseIn(delay: 0))
                }
                // 本週數字跟今日預算同一組；缺今日預算的舊快照，本週卡一起不顯示
                if let today = figures.today, !today.isUsedUp, let allowance = today.weekAllowance, let spent = today.weekSpent {
                    HomeWeekCard(allowance: allowance, spent: spent, left: today.weekLeft, daysLeft: today.weekDaysLeft)
                        .modifier(RiseIn(delay: 0.06))
                }
                if showSavings {
                    HomeSavingsCard(goal: figures.goal, balance: figures.balance)
                        .modifier(RiseIn(delay: 0.12))
                }
                spendCard
            }
            .padding(.horizontal, 16)
            // 與標題列下緣的漸層同高：沒捲動時第一張卡不被蓋到
            .padding(.top, 12)
            .padding(.bottom, bottomSpace)
        }
    }

    // MARK: - 標題列

    /// 快照日期 "MM/DD"；沒有日期或格式不對是 nil
    private var dataDate: String? {
        guard let stamp = snapshot.generatedAt, Formats.daysFromToday(stamp) != nil else { return nil }
        return Formats.shortDate(stamp)
    }

    /// 標題列膠囊的字；只有剛好是昨天才加「（昨日）」
    private var staleBadge: String? {
        guard let stamp = snapshot.generatedAt, let days = Formats.daysFromToday(stamp) else { return nil }
        let text: String = "資料日期 " + Formats.shortDate(stamp)
        return days == -1 ? text + "（昨日）" : text
    }

    /// 資料過期、日期不明的提醒。只是「不是今天」由標題列膠囊表示；對帳未通過在主卡說明
    private var notice: String? {
        if snapshot.reconcileFailed { return nil }
        guard let issue = snapshot.dataIssue else { return nil }
        // 過期太久的提醒只寫天數，這裡補上日期
        if snapshot.staleByDays != nil, let stamp = snapshot.generatedAt {
            return issue + "（資料日期 " + Formats.shortDate(stamp) + "）"
        }
        return issue
    }

    // MARK: - ④ 支出分布

    struct SpendSlice: Identifiable {
        let id: Int
        let name: String
        let amount: Double
        let pct: Double?
        let color: Color
    }

    private var slices: [SpendSlice] {
        var list: [SpendSlice] = []
        if let compo = snapshot.compo, !compo.segments.isEmpty {
            for (i, seg) in compo.segments.enumerated() where seg.amount > 0 {
                list.append(SpendSlice(id: i, name: seg.name, amount: seg.amount, pct: seg.pct, color: Theme.slice(i)))
            }
            if let rest = compo.rest, rest.amount > 0 {
                list.append(SpendSlice(id: 99, name: "其他", amount: rest.amount, pct: rest.pct, color: Theme.slice(9)))
            }
        }
        return list
    }

    /// 沒有 compo 的舊快照：退回 months 最後一個月的前幾大類
    private var fallbackCategories: [Snapshot.CategoryAmount] {
        guard let month = snapshot.months.last else { return [] }
        let sorted: [Snapshot.CategoryAmount] = month.categories
            .filter { (c: Snapshot.CategoryAmount) -> Bool in c.amount > 0 }
            .sorted { (a: Snapshot.CategoryAmount, b: Snapshot.CategoryAmount) -> Bool in a.amount > b.amount }
        return Array(sorted.prefix(5))
    }

    private var spendMonthLabel: String {
        let key: String = snapshot.compo?.month ?? snapshot.months.last?.month ?? ""
        guard key.count >= 7, let n = Int(String(key.suffix(2))) else { return "本月" }
        return "\(n) 月"
    }

    private var spendTotal: Double {
        if let t = snapshot.compo?.total { return t }
        var sum: Double = 0
        for s in slices { sum += s.amount }
        return sum
    }

    private var spendCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("支出分布").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(spendMonthLabel).font(.subheadline).foregroundStyle(Theme.text2)
            }
            if !slices.isEmpty {
                SpendDonut(slices: slices, total: spendTotal, monthLabel: spendMonthLabel)
                ForEach(slices) { (s: SpendSlice) in
                    HStack(spacing: 10) {
                        Circle().fill(s.color).frame(width: 10, height: 10).accessibilityHidden(true)
                        Text(Formats.category(s.name)).foregroundStyle(Theme.text)
                        Spacer()
                        Text(Formats.money(s.amount))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .layoutPriority(1)
                        Text(pctText(s.pct, amount: s.amount))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.text2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .layoutPriority(1)
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .font(.subheadline)
                    .frame(minHeight: 28)
                    .accessibilityElement(children: .combine)
                }
            } else if !fallbackCategories.isEmpty {
                let top: Double = fallbackCategories.first?.amount ?? 1
                ForEach(fallbackCategories) { (c: Snapshot.CategoryAmount) in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(Formats.category(c.name)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(Formats.money(c.amount))
                                .monospacedDigit()
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .layoutPriority(1)
                        }
                        .font(.subheadline)
                        AnimatedBar(ratio: c.pct.map { $0 / 100 } ?? (top > 0 ? c.amount / top : 0))
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("本月尚無支出紀錄")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
        }
        .mtCard(vertical: 14)
    }

    private func pctText(_ pct: Double?, amount: Double) -> String {
        guard let pct = pct else { return "" }
        return Formats.percent(pct, amount: amount)
    }
}

/// 首頁自畫標題列；有資料與讀取中／空狀態共用同一個，位置與字級不會跳
struct HomeHeader: View {
    var isBusy: Bool = false
    /// 右側資料日期膠囊的字；nil 就不畫
    var badge: String? = nil

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title
                Spacer(minLength: 8)
                if isBusy { ProgressView() }
                if let text = badge { StaleCapsule(text: text) }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 8)
                    if isBusy { ProgressView() }
                }
                if let text = badge { StaleCapsule(text: text) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var title: some View {
        Text("首頁")
            .font(.title2.weight(.bold))
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 標題列右側的資料日期膠囊（中性色）
private struct StaleCapsule: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock").accessibilityHidden(true)
            Text(text)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.footnote)
        .foregroundStyle(Theme.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
        // 膠囊在固定的標題列裡，字級再大會折行壓到外框
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
    }
}

/// 左標籤、右數值；放不下時改上下排
private struct HomeSplitRow<Leading: View, Trailing: View>: View {
    var alignment: VerticalAlignment = .center
    let leading: Leading
    let trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: alignment, spacing: 12) {
                leading
                Spacer(minLength: 0)
                trailing
            }
            VStack(alignment: .leading, spacing: 4) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct HomeDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line.opacity(0.28))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// ① 今日預算：半圓儀表＋發薪日前可動用
private struct HomeBudgetCard: View {
    /// nil ＝ 沒有今日預算可顯示（舊快照、跨週或對帳未通過）
    let today: HomeTodayBudget?
    let isReconcileFailed: Bool
    let isSnapshotToday: Bool
    /// 快照日期 "MM/DD"
    let dataDate: String?
    /// 快照有沒有 liquid 欄位
    let hasLiquid: Bool
    let available: Double?
    let days: Int?
    let nextPayday: String?
    /// 快照的本週週一 "yyyy-MM-dd"
    let weekStart: String?
    let recentRow: HomeRecentRow
    @ScaledMetric(relativeTo: .title2) private var amountSize: CGFloat = 24
    @ScaledMetric(relativeTo: .title3) private var quietAmountSize: CGFloat = 18

    private var showGauge: Bool {
        return today != nil || isReconcileFailed
    }

    /// 本週超過額度（或已用完）：整張卡收斂
    private var isUsedUp: Bool {
        return today?.isUsedUp ?? false
    }

    var body: some View {
        // 記帳列是按鈕，上下兩塊分開做旁白，整張卡合成一個元素會讓它點不到
        VStack(spacing: 0) {
            if showGauge {
                gaugeBlock
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spokenBudget)
            }
            recentRow
                .padding(.top, showGauge ? 10 : 0)
            // 快照沒有 liquid 欄位（舊快照）就不畫發薪日那一列
            if hasLiquid {
                HomeDivider()
                    .padding(.top, 12)
                    .padding(.bottom, 11)
                paydayRow
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spokenPayday)
            }
        }
        .mtCard(vertical: 14)
    }

    private var gaugeBlock: some View {
        VStack(spacing: 0) {
            HomeSplitRow(
                alignment: .firstTextBaseline,
                leading: Text("今日預算").font(.headline).foregroundStyle(Theme.text),
                trailing: deadline
            )
            gauge
                .padding(.top, 4)
            statusLine
                .padding(.top, 8)
            if let reset = resetDay {
                Text("\(reset.month)/\(reset.day) 起新一週預算")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
    }

    /// 儀表下方副標：一行放不下時，在語意斷點拆成兩段
    private var statusLine: some View {
        let parts: [String] = statusParts
        return ViewThatFits(in: .horizontal) {
            statusText(status)
            VStack(spacing: 0) {
                ForEach(parts, id: \.self) { (part: String) in
                    statusText(part)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.text)
            .monospacedDigit()
            .multilineTextAlignment(.center)
    }

    private var statusParts: [String] {
        let text: String = status
        if isReconcileFailed { return ["對帳未通過", "暫不顯示金額"] }
        // 「依 MM/DD 資料」拆開讀不通，整句交給系統換行
        if text.hasSuffix("資料") { return [text] }
        guard let split = text.lastIndex(of: " ") else { return [text] }
        let head: String = String(text[..<split])
        let tail: String = String(text[text.index(after: split)...])
        return [head, tail]
    }

    @ViewBuilder
    private var deadline: some View {
        // 超出時今天沒有額度可用，截止時間沒有意義
        if isSnapshotToday && today != nil && !isUsedUp {
            Text("24:00 截止")
                .font(.footnote)
                .foregroundStyle(Theme.text2)
        }
    }

    /// 弧長＝今日預算尚未使用的比例
    private var fraction: Double {
        guard let today = today, !today.isUsedUp else { return 0 }
        return 1 - today.ringRatio
    }

    private var gauge: some View {
        let value: Double? = today?.remaining
        let isEmpty: Bool = (value ?? 0) <= 0
        let weight: Font.Weight = isEmpty ? .regular : .bold
        return BudgetGauge(fraction: fraction)
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    NumberText(value: value, font: .system(size: 76, weight: weight), color: isEmpty ? Theme.text2 : Theme.text)
                    if value != nil {
                        Text("元")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text2)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    }
                }
                // 數字上緣處的弧內寬度比儀表窄，左右內縮避免壓到弧
                .padding(.horizontal, 48)
            }
    }

    private var status: String {
        if isReconcileFailed { return "對帳未通過，暫不顯示金額" }
        guard let today = today else { return "" }
        if today.isUsedUp {
            if let over = today.weekOver { return "本週生活費超出 " + Formats.money(over) }
            return "本週額度已用完"
        }
        // 快照不是今天時不講今天的事
        if !isSnapshotToday {
            if let date = dataDate { return "依 " + date + " 資料" }
            return "資料日期不明"
        }
        if today.used <= 0 { return "今日尚無支出" }
        return "今日使用 " + Formats.money(today.used)
    }

    /// 超過額度時，下一週開始的日期（本週週一加 7 天）；週一缺或格式不對是 nil
    private var resetDay: (month: Int, day: Int)? {
        guard isUsedUp, let start = weekStart, let offset = Formats.daysFromToday(start) else { return nil }
        let cal = Calendar.current
        guard let next = cal.date(byAdding: .day, value: offset + 7, to: Date()) else { return nil }
        let parts: DateComponents = cal.dateComponents([.month, .day], from: next)
        guard let month = parts.month, let day = parts.day else { return nil }
        return (month: month, day: day)
    }

    private var isShort: Bool {
        return (available ?? 0) < 0
    }

    /// 下次發薪日寫成「M 月 D 日」；沒有、格式不對或已過是 nil
    private var paydayText: String? {
        guard let next = nextPayday, next.count >= 10, let ahead = Formats.daysFromToday(next), ahead >= 0 else { return nil }
        let parts: [Substring] = next.prefix(10).split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        return "\(month) 月 \(day) 日"
    }

    private var paydayTitle: String {
        if isUsedUp, let date = paydayText {
            return date + (isShort ? "發薪前不足" : "發薪前可動用")
        }
        return isShort ? "發薪日前不足" : "發薪日前可動用"
    }

    private var paydayDetail: String? {
        // 沒有金額時（對帳未通過、舊快照）天數仍算得出來
        if let n = days { return available == nil ? "尚無資料・距發薪日 \(n) 天" : "距發薪日 \(n) 天" }
        return available == nil ? "尚無資料" : nil
    }

    private var paydayRow: some View {
        let shown: Double? = available.map { (v: Double) -> Double in abs(v) }
        let size: CGFloat = isUsedUp ? quietAmountSize : amountSize
        return HomeSplitRow(
            leading: VStack(alignment: .leading, spacing: 0) {
                Text(paydayTitle)
                    .font(isUsedUp ? Font.footnote : Font.subheadline.weight(.semibold))
                    .foregroundStyle(isUsedUp ? Theme.text2 : Theme.text)
                if let detail = paydayDetail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            },
            trailing: NumberText(value: shown, font: .system(size: size, weight: isUsedUp ? .medium : .semibold), color: isUsedUp ? Theme.text2 : Theme.text)
        )
    }

    private var spokenBudget: String {
        var parts: [String] = []
        if let today = today {
            parts.append("今日預算可用 " + Formats.money(today.remaining) + " 元")
            let hasAmount: Bool = today.isUsedUp ? today.weekOver != nil : (isSnapshotToday && today.used > 0)
            parts.append(hasAmount ? status + " 元" : status)
            if let reset = resetDay { parts.append("\(reset.month) 月 \(reset.day) 日起新一週預算") }
            if isSnapshotToday && !today.isUsedUp { parts.append("24:00 截止") }
        } else if isReconcileFailed {
            parts.append("今日預算，" + status)
        }
        return parts.joined(separator: "，")
    }

    private var spokenPayday: String {
        var parts: [String] = []
        if let value = available {
            parts.append(paydayTitle + " " + Formats.money(abs(value)) + " 元")
        } else {
            parts.append(paydayTitle + "尚無資料")
        }
        if let n = days { parts.append("距發薪日 \(n) 天") }
        return parts.joined(separator: "，")
    }
}

/// ② 本週生活費
private struct HomeWeekCard: View {
    let allowance: Double
    let spent: Double
    let left: Double?
    /// 快照不是今天時是 nil
    let daysLeft: Int?

    private var detail: String? {
        guard let left = left else { return nil }
        var text: String = "本週可用 " + Formats.money(left)
        if let days = daysLeft { text += "・\(days) 天" }
        return text
    }

    private var spoken: String {
        var text: String = "本週生活費，使用金額 " + Formats.money(spent) + " 元，額度 " + Formats.money(allowance) + " 元"
        if let left = left { text += "，本週可用 " + Formats.money(left) + " 元" }
        if let days = daysLeft { text += "，本週尚有 \(days) 天" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomeSplitRow(
                leading: Text("本週生活費").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text),
                trailing: Text("使用金額 " + Formats.money(spent) + " / " + Formats.money(allowance))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.text)
            )
            AnimatedBar(ratio: allowance > 0 ? spent / allowance : 0)
            if let line = detail {
                Text(line)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .mtCard(vertical: 14)
    }
}

/// ③ 儲蓄目標＋目前餘額
private struct HomeSavingsCard: View {
    let goal: HomeGoalState
    /// nil ＝ 沒有餘額資料，那一列不畫
    let balance: Double?
    @ScaledMetric(relativeTo: .title3) private var amountSize: CGFloat = 20

    private var hasGoal: Bool {
        if case .hidden = goal { return false }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            goalBlock
            if let value = balance {
                if hasGoal {
                    HomeDivider()
                        .padding(.top, 12)
                        .padding(.bottom, 11)
                }
                balanceRow(value)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .mtCard(vertical: 14)
    }

    @ViewBuilder
    private var goalBlock: some View {
        switch goal {
        case .hidden:
            EmptyView()
        case .allReached:
            VStack(alignment: .leading, spacing: 4) {
                Text("儲蓄目標").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text("目標已全數達成").font(.footnote).foregroundStyle(Theme.text2)
            }
        case .next(let next):
            VStack(alignment: .leading, spacing: 8) {
                HomeSplitRow(
                    leading: Text("儲蓄目標 " + title(next))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.text),
                    trailing: savedText(next)
                )
                AnimatedBar(ratio: min(max((next.pct ?? 0) / 100, 0), 1))
            }
        }
    }

    @ViewBuilder
    private func savedText(_ next: Snapshot.NextGoal) -> some View {
        if let actual = next.actual {
            Text("累積金額 " + Formats.money(actual))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.text)
        }
    }

    private func balanceRow(_ value: Double) -> some View {
        HomeSplitRow(
            leading: VStack(alignment: .leading, spacing: 0) {
                Text("目前餘額").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text("存款扣除卡費").font(.footnote).foregroundStyle(Theme.text2)
            },
            trailing: NumberText(value: value, font: .system(size: amountSize, weight: .semibold))
        )
    }

    private func title(_ next: Snapshot.NextGoal) -> String {
        if let label = next.label, !label.isEmpty { return label }
        if let target = next.target { return Formats.money(target) }
        return ""
    }

    private var spoken: String {
        var parts: [String] = []
        switch goal {
        case .hidden:
            break
        case .allReached:
            parts.append("儲蓄目標已全數達成")
        case .next(let next):
            var text: String = "儲蓄目標 " + title(next)
            // 目標名稱缺的時候 title 是金額，要補單位
            if (next.label ?? "").isEmpty && next.target != nil { text += " 元" }
            parts.append(text)
            if let actual = next.actual { parts.append("儲蓄帳戶累積金額 " + Formats.money(actual) + " 元") }
            if let remaining = next.remaining { parts.append("尚差 " + Formats.money(remaining) + " 元") }
            if let pct = next.pct { parts.append("進度 " + String(format: "%.1f%%", pct)) }
        }
        if let value = balance {
            parts.append("目前餘額 " + Formats.money(value) + " 元，存款扣除卡費")
        }
        return parts.joined(separator: "，")
    }
}

/// 支出分布甜甜圈（Swift Charts 的 SectorMark），中央放合計；進場淡入＋微放大
struct SpendDonut: View {
    let slices: [HomeView.SpendSlice]
    let total: Double
    let monthLabel: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        ZStack {
            Chart(slices) { (s: HomeView.SpendSlice) in
                SectorMark(
                    angle: .value("金額", s.amount),
                    innerRadius: .ratio(0.64),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(s.color)
            }
            .chartLegend(.hidden)
            VStack(spacing: 2) {
                Text("支出").font(.caption).foregroundStyle(Theme.text2)
                Text(Formats.money(total))
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            // 圓環內孔直徑約 121 點：中央文字限寬、限字級，才不會蓋到環
            .frame(maxWidth: 104)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .frame(height: 190)
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared || reduceMotion ? 1 : 0.9)
        .onAppear {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.82)) { appeared = true }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(monthLabel + "支出分布，合計 " + Formats.money(total) + " 元，明細見下方清單")
    }
}
