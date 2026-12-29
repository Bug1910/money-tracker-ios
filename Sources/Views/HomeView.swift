// 角色：首頁（v8）。由上到下：
// ① 目前餘額＋存錢目標（刻度圓環）  ② 今日預算（剩餘／已用圓環）  ③ 可動用金額＋距發薪日  ④ 支出分布
// 金額全部來自電腦端快照；App 只把「手機上剛記、電腦尚未配對」的記帳加減進去（見 BudgetCalc.swift 的 HomeFigures）。
// 距發薪日的天數照手機當天日期算；快照不是今天時，今日預算與可動用金額兩張卡標出資料日期。
// 預算用完以中性色呈現。
import SwiftUI
import Charts

struct HomeView: View {
    let snapshot: Snapshot
    let entries: [Entry]
    /// 目前分頁是不是首頁
    let isHomeTab: Bool
    /// 記帳畫面是否蓋在上面
    let isCovered: Bool

    @Environment(\.scenePhase) private var scenePhase
    /// 記帳畫面開啟前的記帳清單：收起後才換成新的，數字與圓環的過渡才看得到
    @State private var heldEntries: [Entry]? = nil
    @State private var cardHeights: [Int: CGFloat] = [:]

    private var shownEntries: [Entry] {
        return heldEntries ?? entries
    }

    /// 持續動態只在 App 在前景、首頁可見時播放
    private var isPaused: Bool {
        return scenePhase != .active || !isHomeTab || isCovered
    }

    var body: some View {
        let figures: HomeFigures = HomeFigures.make(snapshot: snapshot, entries: shownEntries)
        return GeometryReader { (proxy: GeometryProxy) in
            scroll(figures: figures, visible: proxy.size.height, below: proxy.safeAreaInsets.bottom)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: isCovered) { (_: Bool, covered: Bool) in
            heldEntries = covered ? entries : nil
        }
    }

    private func scroll(figures: HomeFigures, visible: CGFloat, below: CGFloat) -> some View {
        let push = foldPush(hasToday: figures.today != nil, visible: visible, below: below)
        let tag: String? = dataTag(isSnapshotToday: figures.isSnapshotToday)
        return ScrollView {
            VStack(spacing: 10) {
                HomeBalanceCard(figures: figures, notice: notice(isSnapshotToday: figures.isSnapshotToday), paused: isPaused)
                    .measureHeight(1, into: $cardHeights)
                    .modifier(RiseIn(delay: 0))
                if let today = figures.today {
                    HomeTodayCard(today: today, dataTag: tag, paused: isPaused)
                        .measureHeight(2, into: $cardHeights)
                        .modifier(RiseIn(delay: 0.06))
                }
                paydayCard(dataTag: tag)
                    .measureHeight(3, into: $cardHeights)
                    .modifier(RiseIn(delay: 0.12))
                    .padding(.top, push.payday)
                spendCard
                    .measureHeight(4, into: $cardHeights)
                    .padding(.top, push.spend)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
    }

    /// 首屏規則：可動用卡與支出分布卡不露半張；放不下的第一張整張推到畫面之外
    private func foldPush(hasToday: Bool, visible: CGFloat, below: CGFloat) -> (payday: CGFloat, spend: CGFloat) {
        let noPush: (payday: CGFloat, spend: CGFloat) = (payday: 0, spend: 0)
        guard let first = cardHeights[1], let third = cardHeights[3] else { return noPush }
        var top: CGFloat = 4 + first + 10
        if hasToday {
            guard let second = cardHeights[2] else { return noPush }
            top += second + 10
        }
        let screenBottom: CGFloat = visible + below
        if top + third > visible - 2 && top < screenBottom {
            return (payday: screenBottom - top, spend: 0)
        }
        guard let fourth = cardHeights[4] else { return noPush }
        let spendTop: CGFloat = top + third + 10
        if spendTop + fourth > visible - 2 && spendTop < screenBottom {
            return (payday: 0, spend: screenBottom - spendTop)
        }
        return noPush
    }

    /// 資料過期、日期不明的提醒；不是今天的快照至少標出資料日期。對帳未通過另有說明
    private func notice(isSnapshotToday: Bool) -> String? {
        if snapshot.reconcileFailed { return nil }
        if let issue = snapshot.dataIssue {
            // 過期太久的提醒只寫天數，這裡補上日期
            if snapshot.staleByDays != nil, let stamp = snapshot.generatedAt {
                return issue + "（資料日期 " + Formats.shortDate(stamp) + "）"
            }
            return issue
        }
        if !isSnapshotToday, let stamp = snapshot.generatedAt {
            return "資料日期 " + Formats.shortDate(stamp)
        }
        return nil
    }

    /// 卡片標題旁的「MM/DD 資料」；快照是今天、日期不明或對帳未通過（不給金額）時沒有
    private func dataTag(isSnapshotToday: Bool) -> String? {
        if isSnapshotToday || snapshot.reconcileFailed { return nil }
        guard let stamp = snapshot.generatedAt, Formats.daysFromToday(stamp) != nil else { return nil }
        return Formats.shortDate(stamp) + " 資料"
    }

    // MARK: - ③ 可動用金額與距發薪日

    private func paydayCard(dataTag: String?) -> some View {
        let figures: LiquidFigures? = LiquidFigures.make(snapshot: snapshot, entries: shownEntries)
        let available: Double? = snapshot.reconcileFailed ? nil : figures?.available
        let isShort: Bool = (available ?? 0) < 0
        let days: Int? = snapshot.liquid?.daysToPaydayFromToday
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                availableCell(available: available, isShort: isShort, dataTag: dataTag)
                    .frame(maxWidth: .infinity, alignment: .leading)
                paydayCell(days: days)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 6) {
                availableCell(available: available, isShort: isShort, dataTag: dataTag)
                paydayCell(days: days)
            }
        }
        .mtCard(vertical: 10)
    }

    private func availableCell(available: Double?, isShort: Bool, dataTag: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeCardTitle(title: isShort ? "不足金額" : "可動用金額", font: .footnote, color: Theme.text2, tag: dataTag)
            NumberText(value: available.map { (v: Double) -> Double in abs(v) }, font: .title3.weight(.semibold))
            Text(available == nil ? "尚無資料" : (isShort ? "發薪前不足" : "發薪前可支用"))
                .font(.caption)
                .foregroundStyle(Theme.text2)
        }
        .accessibilityElement(children: .combine)
    }

    private func paydayCell(days: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("距發薪日")
                .font(.footnote)
                .foregroundStyle(Theme.text2)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                NumberText(value: days.map { (d: Int) -> Double in Double(d) }, font: .title3.weight(.semibold))
                if days != nil {
                    Text("天").font(.subheadline.weight(.medium)).foregroundStyle(Theme.text2)
                }
            }
        }
        .accessibilityElement(children: .combine)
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
        VStack(alignment: .leading, spacing: 14) {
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
                        AnimatedBar(ratio: top > 0 ? c.amount / top : 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("本月尚無支出紀錄")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text2)
            }
        }
        .mtCard(vertical: 10)
    }

    private func pctText(_ pct: Double?, amount: Double) -> String {
        guard let pct = pct else { return "" }
        return Formats.percent(pct, amount: amount)
    }
}

/// ① 目前餘額＋存錢目標
private struct HomeBalanceCard: View {
    let figures: HomeFigures
    let notice: String?
    let paused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize: CGFloat = 44

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            balanceBlock
            goalBlock
        }
        .mtCard(vertical: 10)
    }

    private var balanceBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("目前餘額")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.text2)
            NumberText(value: figures.balance, font: .system(size: balanceSize, weight: .bold))
            if figures.isReconcileFailed {
                Text("對帳未通過，暫不顯示金額")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            } else if figures.balance != nil {
                Text("全部存款扣除卡費")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            } else {
                Text("尚無餘額資料")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            if let issue = notice {
                Label(issue, systemImage: "clock.arrow.circlepath")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                    .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var goalBlock: some View {
        switch figures.goal {
        case .hidden:
            EmptyView()
        case .allReached:
            divider
            VStack(alignment: .leading, spacing: 4) {
                Text("存錢目標").font(.headline).foregroundStyle(Theme.text)
                Text("目標已全數達成").font(.subheadline).foregroundStyle(Theme.text2)
            }
            .accessibilityElement(children: .combine)
        case .next(let goal):
            divider
            HomeGoalRow(goal: goal, paused: paused)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.line.opacity(0.28))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// 存錢目標：左圓右字，放不下時上下排。VoiceOver 整列讀成一個元素
private struct HomeGoalRow: View {
    let goal: Snapshot.NextGoal
    let paused: Bool
    @ScaledMetric(relativeTo: .title) private var rawDial: CGFloat = 136

    private var dialSize: CGFloat {
        return min(rawDial, 200)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                dial
                info.frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 8) {
                dial
                info.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var ratio: Double {
        return min(max((goal.pct ?? 0) / 100, 0), 1)
    }

    private var title: String {
        if let label = goal.label, !label.isEmpty { return label }
        if let target = goal.target { return Formats.money(target) }
        return ""
    }

    private var pctText: String? {
        guard let pct = goal.pct else { return nil }
        return String(format: "%.1f%%", pct)
    }

    private var spoken: String {
        var text: String = "存錢目標 " + title
        // 目標名稱缺的時候 title 是金額，要補單位
        if (goal.label ?? "").isEmpty && goal.target != nil { text += " 元" }
        if let actual = goal.actual { text += "，儲蓄帳戶已存 " + Formats.money(actual) + " 元" }
        if let remaining = goal.remaining { text += "，尚差 " + Formats.money(remaining) + " 元" }
        if let pct = pctText { text += "，進度 " + pct }
        return text
    }

    private var dial: some View {
        let scale: CGFloat = dialSize / 136
        return ZStack {
            GoalRing(target: ratio, paused: paused)
            VStack(spacing: 0) {
                Text("已存")
                    .font(.system(size: 12 * scale, weight: .medium))
                    .foregroundStyle(Theme.text2)
                NumberText(value: goal.actual, font: .system(size: 26 * scale, weight: .bold))
                Text("儲蓄帳戶")
                    .font(.system(size: 11 * scale))
                    .foregroundStyle(Theme.text2)
            }
            .padding(.horizontal, 24 * scale)
        }
        .frame(width: dialSize, height: dialSize)
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("存錢目標").font(.headline).foregroundStyle(Theme.text)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // 尚差刻意比已存低一階，避免看起來有壓力
            VStack(alignment: .leading, spacing: 0) {
                Text("尚差").font(.footnote).foregroundStyle(Theme.text2)
                NumberText(value: goal.remaining, font: .body.weight(.medium), color: Theme.text2)
            }
            if let pct = pctText {
                Text("進度 " + pct)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text2)
            }
        }
    }
}

/// ② 今日預算
private struct HomeTodayCard: View {
    let today: HomeTodayBudget
    /// 快照不是今天時的「MM/DD 資料」
    let dataTag: String?
    let paused: Bool
    @ScaledMetric(relativeTo: .title) private var rawDial: CGFloat = 136

    private var dialSize: CGFloat {
        return min(rawDial, 200)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HomeCardTitle(title: "今日預算", font: .headline, color: Theme.text, tag: dataTag)
            // 依序嘗試：左右排單行 → 左右排兩行 → 上下排
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 16) {
                    dial
                    info(wrapped: false).frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(alignment: .center, spacing: 16) {
                    dial
                    info(wrapped: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(spacing: 6) {
                    dial
                    info(wrapped: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dataTag.map { (tag: String) -> String in tag + "，" + spoken } ?? spoken)
        .mtCard(vertical: 10)
    }

    private var spoken: String {
        if today.isUsedUp {
            var text: String = "今日預算剩餘 0 元，本週預算已用完"
            if let over = today.weekOver { text += "，超出 " + Formats.money(over) + " 元" }
            if let allowance = today.weekAllowance, let spent = today.weekSpent {
                text += "，本週預算 " + Formats.money(allowance) + " 元，已用 " + Formats.money(spent) + " 元"
            }
            return text
        }
        var text: String = "今日預算剩餘 " + Formats.money(today.remaining) + " 元"
        text += "，預算 " + Formats.money(today.budget) + " 元"
        text += "，已用 " + Formats.money(today.used) + " 元"
        if today.used <= 0 && dataTag == nil { text += "，今日尚無支出" }
        if let left = today.weekRemaining, let days = today.weekDaysLeft {
            text += "，本週剩餘 " + Formats.money(left) + " 元，\(days) 天"
        }
        return text
    }

    private var dial: some View {
        let scale: CGFloat = dialSize / 136
        return ZStack {
            TodayArcRing(target: today.ringRatio, isIdle: today.isUsedUp, paused: paused)
            VStack(spacing: 0) {
                Text("剩餘")
                    .font(.system(size: 12 * scale, weight: .medium))
                    .foregroundStyle(Theme.text2)
                NumberText(value: today.remaining, font: .system(size: 36 * scale, weight: .bold))
            }
            .padding(.horizontal, 20 * scale)
        }
        .frame(width: dialSize, height: dialSize)
    }

    @ViewBuilder
    private func info(wrapped: Bool) -> some View {
        if today.isUsedUp {
            usedUpInfo(wrapped: wrapped)
        } else {
            normalInfo(wrapped: wrapped)
        }
    }

    private func normalInfo(wrapped: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if wrapped {
                VStack(alignment: .leading, spacing: 2) {
                    pair("預算", today.budget, font: .callout)
                    pair("已用", today.used, font: .callout)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    pair("預算", today.budget, font: .callout)
                    Text("・").font(.callout).foregroundStyle(Theme.text)
                    pair("已用", today.used, font: .callout)
                }
            }
            // 快照不是今天時，銀行端今天的支出未知，不標「今日尚無支出」
            if today.used <= 0 && dataTag == nil {
                Text("今日尚無支出")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            if let left = today.weekRemaining, let days = today.weekDaysLeft {
                // 單行或兩行由外層選到的排法決定（內層再包一層 ViewThatFits 會讓外層跳過「左右兩行」直接變上下排）
                if wrapped {
                    VStack(alignment: .leading, spacing: 2) {
                        pair("本週剩餘", left, font: .footnote, isMain: false)
                        divisor(days)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        pair("本週剩餘", left, font: .footnote, isMain: false)
                        divisor(days)
                    }
                }
            }
        }
    }

    private func usedUpInfo(wrapped: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("本週預算已用完")
                .font(.callout.weight(.semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let over = today.weekOver {
                pair("超出", over, font: .callout)
            }
            if let allowance = today.weekAllowance, let spent = today.weekSpent {
                if wrapped {
                    VStack(alignment: .leading, spacing: 2) {
                        pair("本週預算", allowance, font: .footnote, isMain: false)
                        pair("已用", spent, font: .footnote, isMain: false)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        pair("本週預算", allowance, font: .footnote, isMain: false)
                        Text("・").font(.footnote).foregroundStyle(Theme.text2)
                        pair("已用", spent, font: .footnote, isMain: false)
                    }
                }
            }
        }
    }

    /// 「標題 金額」一組；主要行的金額用粗體
    private func pair(_ title: String, _ value: Double, font: Font, isMain: Bool = true) -> some View {
        let color: Color = isMain ? Theme.text : Theme.text2
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(title)
                .font(font)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            NumberText(value: value, font: isMain ? font.weight(.semibold) : font, color: color)
        }
    }

    private func divisor(_ days: Int) -> some View {
        Text("÷ \(days) 天")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// 卡片標題，資料不是今天時旁邊加小字日期；一行放不下就換到下一行
private struct HomeCardTitle: View {
    let title: String
    let font: Font
    let color: Color
    let tag: String?

    var body: some View {
        if let tag = tag {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleText
                    tagText(tag)
                }
                VStack(alignment: .leading, spacing: 0) {
                    titleText
                    tagText(tag)
                }
            }
        } else {
            titleText
        }
    }

    private var titleText: some View {
        Text(title)
            .font(font)
            .foregroundStyle(color)
    }

    private func tagText(_ tag: String) -> some View {
        Text(tag)
            .font(.caption)
            .foregroundStyle(Theme.text2)
    }
}

/// 量卡片高度，供首屏規則使用
private extension View {
    func measureHeight(_ id: Int, into heights: Binding<[Int: CGFloat]>) -> some View {
        background(
            GeometryReader { (proxy: GeometryProxy) in
                Color.clear
                    .onAppear { heights.wrappedValue[id] = proxy.size.height }
                    .onChange(of: proxy.size.height) { (_: CGFloat, height: CGFloat) in
                        heights.wrappedValue[id] = height
                    }
            }
        )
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
            .padding(.horizontal, 30)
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
