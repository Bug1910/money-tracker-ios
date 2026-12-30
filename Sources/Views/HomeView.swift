// 角色：首頁（v12「目前餘額大字」款）。最上面是標題列（資料不是今天時右側標資料日期），下面由上到下：
// ① 目前餘額（大字＋可切換小字＋今日記帳）  ② 本週生活費（超過額度時收掉）  ③ 儲蓄目標  ④ 支出分布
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

    /// 記帳畫面開啟前的記帳清單：收起後才換成新的，數字的過渡才看得到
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
        var showSavings: Bool = true
        if case .hidden = figures.goal { showSavings = false }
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
                HomeBalanceCard(
                    balance: figures.balance,
                    today: figures.today,
                    isReconcileFailed: figures.isReconcileFailed,
                    isSnapshotToday: figures.isSnapshotToday,
                    dataDate: dataDate,
                    available: figures.isReconcileFailed ? nil : liquidFigures?.available,
                    days: snapshot.liquid?.daysToPaydayFromToday,
                    recentRow: recentRow
                )
                .modifier(RiseIn(delay: 0))
                // 本週數字跟今日預算同一組；缺今日預算的舊快照，本週卡一起不顯示
                if let today = figures.today, !today.isUsedUp, let allowance = today.weekAllowance, let spent = today.weekSpent {
                    HomeWeekCard(allowance: allowance, spent: spent, left: today.weekLeft, daysLeft: today.weekDaysLeft)
                        .modifier(RiseIn(delay: 0.06))
                }
                if showSavings {
                    HomeSavingsCard(goal: figures.goal)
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

/// 主卡可切換小字的一種內容
private struct HomeHint {
    let label: String
    let amount: String
    var detail: String? = nil
    /// 說明固定換行；false 時一行放得下就跟金額排同一行
    var detailOnOwnLine: Bool = false
    let spoken: String
}

/// ① 目前餘額大字＋可切換小字＋今日記帳
private struct HomeBalanceCard: View {
    /// nil ＝ 沒有餘額資料或對帳未通過
    let balance: Double?
    /// nil ＝ 沒有今日預算可顯示（舊快照、跨週或對帳未通過）
    let today: HomeTodayBudget?
    let isReconcileFailed: Bool
    let isSnapshotToday: Bool
    /// 快照日期 "MM/DD"
    let dataDate: String?
    /// 發薪日前可動用（已扣手機未同步記帳）
    let available: Double?
    let days: Int?
    let recentRow: HomeRecentRow
    /// 記住上次選的內容；預設是發薪前可使用
    @AppStorage("homeHintShowsToday") private var showsToday: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var balanceSize: CGFloat = 56

    var body: some View {
        // 兩顆按鈕要各自點得到，整張卡不能合成一個旁白元素
        VStack(alignment: .leading, spacing: 0) {
            balanceBlock
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenBalance)
            if isReconcileFailed {
                Text("對帳未通過，暫不顯示金額")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            } else {
                hintButton
                    .padding(.top, 8)
            }
            recentRow
                .padding(.top, 10)
        }
        .animation(reduceMotion ? nil : Animation.easeInOut(duration: 0.2), value: showsToday)
        .mtCard(vertical: 14)
    }

    private var balanceBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            HomeSplitRow(
                alignment: .firstTextBaseline,
                leading: Text("目前餘額").font(.headline).foregroundStyle(Theme.text),
                trailing: Text("存款扣除卡費").font(.footnote).foregroundStyle(Theme.text2)
            )
            NumberText(value: balance, font: .system(size: balanceSize, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var spokenBalance: String {
        guard let value = balance else { return "目前餘額尚無資料" }
        return "目前餘額 " + Formats.money(value) + " 元，存款扣除卡費"
    }

    private var hintButton: some View {
        let hint: HomeHint = showsToday ? todayHint : paydayHint
        return Button(action: { showsToday.toggle() }) {
            HStack(spacing: 10) {
                // 兩種內容都排進同一格、只顯示其中一種：格子高度取較高的那種，切換時卡片不會變高變矮
                ZStack(alignment: .leading) {
                    hintContent(paydayHint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(showsToday ? 0 : 1)
                    hintContent(todayHint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(showsToday ? 1 : 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.left.arrow.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Theme.line.opacity(0.14), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(hint.spoken)
        .accessibilityHint("點兩下切換顯示")
    }

    @ViewBuilder
    private func hintContent(_ hint: HomeHint) -> some View {
        if hint.detailOnOwnLine {
            ViewThatFits(in: .horizontal) {
                hintTwoLines(hint)
                hintStacked(hint)
            }
        } else {
            ViewThatFits(in: .horizontal) {
                hintOneLine(hint)
                hintTwoLines(hint)
                hintStacked(hint)
            }
        }
    }

    private func hintOneLine(_ hint: HomeHint) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            hintMain(hint)
            if let detail = hint.detail {
                hintSecondary(detail)
            }
        }
    }

    private func hintTwoLines(_ hint: HomeHint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            hintMain(hint)
            if let detail = hint.detail {
                hintSecondary(detail)
            }
        }
    }

    /// 大字級的排法：標籤、金額各自一行，金額只縮小、不從數字中間斷開
    private func hintStacked(_ hint: HomeHint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hint.label)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            hintAmount(hint.amount)
            if let detail = hint.detail {
                hintSecondary(detail)
            }
        }
    }

    private func hintMain(_ hint: HomeHint) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(hint.label)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .padding(.trailing, 6)
            hintAmount(hint.amount)
        }
    }

    private func hintAmount(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private func hintSecondary(_ text: String) -> some View {
        Text(text)
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Theme.text2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var paydayHint: HomeHint {
        var label: String = "發薪前還可使用"
        var amount: String = "—"
        var spoken: String = "發薪前還可使用尚無資料"
        if let value = available {
            if value < 0 { label = "發薪前不足" }
            amount = Formats.money(abs(value))
            spoken = label + " " + amount + " 元"
        }
        var detail: String? = nil
        if let n = days {
            detail = "距發薪日 \(n) 天"
            spoken += "，距發薪日 \(n) 天"
        }
        return HomeHint(label: label, amount: amount, detail: detail, spoken: spoken)
    }

    private var todayHint: HomeHint {
        // 快照不是今天時不講今天的事
        if !isSnapshotToday {
            var detail: String = "資料日期不明"
            if let date = dataDate { detail = "依 " + date + " 資料" }
            return HomeHint(label: "今日預算", amount: "—", detail: detail, spoken: "今日預算尚無資料，" + detail)
        }
        guard let today = today else {
            return HomeHint(label: "今日預算", amount: "—", spoken: "今日預算尚無資料")
        }
        if today.isUsedUp {
            let left: String = Formats.money(today.usedUpRemaining)
            var detail: String = "本週計畫額度已用完"
            var spokenDetail: String = detail
            if let over = today.weekOver, over > 0 {
                detail = "本週計畫超出 " + Formats.money(over)
                spokenDetail = detail + " 元"
            }
            let spoken: String = "今日預算 " + left + " 元，" + spokenDetail
            return HomeHint(label: "今日預算", amount: left, detail: detail, detailOnOwnLine: true, spoken: spoken)
        }
        let amount: String = Formats.money(today.remaining)
        var detail: String = "今日尚無支出"
        var spokenDetail: String = detail
        if today.used > 0 {
            detail = "今日使用 " + Formats.money(today.used)
            spokenDetail = detail + " 元"
        }
        return HomeHint(label: "今日預算", amount: amount, detail: detail, spoken: "今日預算 " + amount + " 元，" + spokenDetail)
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

/// ③ 儲蓄目標
private struct HomeSavingsCard: View {
    let goal: HomeGoalState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            goalBlock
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
