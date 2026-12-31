// 角色：首頁（v14「深海極光」）。由上到下：
// ① 極光主區（分段切換「存款合計｜扣卡後餘額」＋大字＋算式）  ② 今日預算／發薪前可使用（點右格互換）
// ③ 今日記帳列  ④ 儲蓄里程碑  ⑤ 支出分析（單日／單週／單月，HomeSpendSection.swift）
// ⑥ 資產走勢（HomeTrendSection.swift）
// 金額全部來自電腦端快照；App 只把「手機上剛記、電腦尚未配對」的記帳加減進去（見 BudgetCalc.swift）。
// 距發薪日的天數照手機當天日期算；快照缺哪一塊就不畫哪一塊。首頁不用紅橘色，也不顯示負向提示。
import SwiftUI

struct HomeView: View {
    let snapshot: Snapshot
    let entries: [Entry]
    /// 記帳畫面是否蓋在上面
    let isCovered: Bool
    /// 是否正在重新讀取（首頁不用導覽列，小轉圈畫在主區右上）
    let isBusy: Bool
    /// 記帳紀錄面板要刪除與復原，需要直接操作資料
    @ObservedObject var store: FolderStore

    @State private var showRecent: Bool = false
    /// 捲動後才墊狀態列底色：靜止時極光要透到狀態列後面
    @State private var isScrolled: Bool = false

    /// 記帳畫面開啟前的記帳清單：收起後才換成新的，數字的過渡才看得到
    @State private var heldEntries: [Entry]? = nil

    private var shownEntries: [Entry] {
        return heldEntries ?? entries
    }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            scroll(size: proxy.size, topInset: proxy.safeAreaInsets.top)
        }
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: 0)
                .background(Theme.bg.ignoresSafeArea(edges: .top))
                .opacity(isScrolled ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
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

    private func scroll(size: CGSize, topInset: CGFloat) -> some View {
        let figures: HomeFigures = HomeFigures.make(snapshot: snapshot, entries: shownEntries)
        let pair: HomeBalancePair? = HomeCalc.balancePair(snapshot: snapshot, entries: shownEntries)
        let liquidFigures: LiquidFigures? = LiquidFigures.make(snapshot: snapshot, entries: shownEntries)
        let narrow: Bool = size.width <= 340
        let side: CGFloat = narrow ? 16 : 20
        return ScrollView {
            VStack(spacing: 0) {
                HomeHero(
                    pair: pair,
                    fallbackBalance: figures.balance,
                    isReconcileFailed: figures.isReconcileFailed,
                    badge: figures.isSnapshotToday ? nil : staleBadge,
                    isBusy: isBusy,
                    side: side,
                    topInset: topInset
                )
                .background {
                    GeometryReader { (hero: GeometryProxy) in
                        Color.clear
                            .onChange(of: hero.frame(in: .named("homeScroll")).minY < -4) { (_: Bool, scrolled: Bool) in
                                isScrolled = scrolled
                            }
                    }
                }
                if let issue = notice {
                    Label(issue, systemImage: "clock.arrow.circlepath")
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, side)
                        .padding(.top, 12)
                }
                if !figures.isReconcileFailed {
                    HomePairRow(
                        updatedNote: updatedNote,
                        today: figures.today,
                        isSnapshotToday: figures.isSnapshotToday,
                        dataDate: dataDate,
                        available: liquidFigures?.available,
                        days: snapshot.liquid?.daysToPaydayFromToday,
                        fixedTotal: snapshot.liquid?.fixedOutflowsTotal,
                        savingsGap: snapshot.liquid?.savingsGap,
                        narrow: narrow
                    )
                    .padding(.horizontal, side)
                    .padding(.top, 12)
                    .modifier(HomeRise(delay: 0.05))
                }
                HomeTodayRow(todayEntries: RecentEntries.ofToday(shownEntries), action: { showRecent = true })
                    .padding(.horizontal, side - 8)
                    .padding(.vertical, 6)
                    .modifier(HomeRise(delay: 0.1))
                if showSavings(figures.goal) {
                    HomeSavingsSection(goal: figures.goal, side: side)
                        .modifier(HomeRise(delay: 0.15))
                }
                HomeSpendSection(
                    series: SpendSeries.make(snapshot: snapshot, entries: shownEntries),
                    buckets: buckets,
                    monthTotal: spendMonthTotal,
                    monthLabel: spendMonthLabel,
                    hidesAmounts: figures.isReconcileFailed,
                    phoneNote: UnsyncedEntries.excludedNote(snapshot: snapshot, entries: shownEntries, month: spendMonthKey),
                    updatedNote: updatedNote
                )
                .padding(.horizontal, side)
                .padding(.vertical, 14)
                .modifier(HomeRise(delay: 0.2))
                if let trend = HomeCalc.assetTrend(snapshot: snapshot, entries: shownEntries) {
                    HomeTrendSection(trend: trend, hidesAmounts: figures.isReconcileFailed, side: side)
                        .modifier(HomeRise(delay: 0.25))
                }
            }
        }
        .coordinateSpace(.named("homeScroll"))
    }

    private func showSavings(_ goal: HomeGoalState) -> Bool {
        if case .hidden = goal { return false }
        return true
    }

    // MARK: - 資料日期

    /// 快照日期 "MM/DD"；沒有日期或格式不對是 nil
    private var dataDate: String? {
        guard let stamp = snapshot.generatedAt, Formats.daysFromToday(stamp) != nil else { return nil }
        return Formats.shortDate(stamp)
    }

    /// 主區膠囊的字；只有剛好是昨天才加「（昨日）」
    private var staleBadge: String? {
        guard let stamp = snapshot.generatedAt, let days = Formats.daysFromToday(stamp) else { return nil }
        let text: String = "資料日期 " + Formats.shortDate(stamp)
        return days == -1 ? text + "（昨日）" : text
    }

    /// 資料過期、日期不明的提醒。只是「不是今天」由膠囊表示；對帳未通過在主區說明
    private var notice: String? {
        if snapshot.reconcileFailed { return nil }
        guard let issue = snapshot.dataIssue else { return nil }
        // 過期太久的提醒只寫天數，這裡補上日期
        if snapshot.staleByDays != nil, let stamp = snapshot.generatedAt {
            return issue + "（資料日期 " + Formats.shortDate(stamp) + "）"
        }
        return issue
    }

    /// "銀行更新 HH:MM"；快照不是今天時加上日期。沒有時間就是 nil
    private var updatedNote: String? {
        guard let time = snapshot.generatedTime, time.count >= 5 else { return nil }
        let clock: String = String(time.prefix(5))
        guard let stamp = snapshot.generatedAt, stamp != Formats.dayString(Date()) else { return "銀行更新 " + clock }
        return "銀行更新 " + Formats.shortDate(stamp) + " " + clock
    }

    // MARK: - 支出分析資料

    private var spendMonthTotal: Double? {
        let key: String = spendMonthKey
        if let month = snapshot.months.first(where: { (m: Snapshot.MonthBlock) -> Bool in m.month == key }) {
            return month.spending
        }
        return snapshot.compo?.total
    }

    /// 本月用 compo；沒有 compo 的舊快照退回 months 最後一個月
    private var buckets: [HomeSpendBucket] {
        if let compo = snapshot.compo, !compo.segments.isEmpty {
            let items: [(name: String, amount: Double)] = compo.segments.map { (seg: Snapshot.CompoSegment) -> (name: String, amount: Double) in
                (name: Formats.category(seg.name), amount: seg.amount)
            }
            return HomeCalc.spendBuckets(items: items, rest: compo.rest?.amount ?? 0, restCount: compo.rest?.count)
        }
        guard let month = snapshot.months.last else { return [] }
        let items: [(name: String, amount: Double)] = month.categories.map { (c: Snapshot.CategoryAmount) -> (name: String, amount: Double) in
            (name: Formats.category(c.name), amount: c.amount)
        }
        return HomeCalc.spendBuckets(items: items, rest: 0, restCount: nil)
    }

    private var spendMonthKey: String {
        return snapshot.compo?.month ?? snapshot.months.last?.month ?? ""
    }

    private var spendMonthLabel: String {
        let key: String = spendMonthKey
        guard key.count >= 7, let n = Int(String(key.suffix(2))) else { return "本月" }
        return "\(n) 月"
    }
}

/// 首頁自畫標題列；讀取中／空狀態使用（有資料時首頁沒有大標題）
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

/// 資料日期膠囊（中性色）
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
        // 膠囊跟分段切換同一列，字級再大會折行壓到外框
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
    }
}

/// 各區依序淡入上移（最後一區 0.2＋0.3＝0.5 秒結束）；減少動態效果時直接顯示
private struct HomeRise: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Bool = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                if reduceMotion {
                    shown = true
                } else {
                    withAnimation(Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.3).delay(delay)) { shown = true }
                }
            }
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
            VStack(alignment: .leading, spacing: 2) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - ① 極光主區

private struct HomeHero: View {
    /// nil ＝ 舊快照缺 holdings 欄位或對帳未通過：不顯示分段切換
    let pair: HomeBalancePair?
    /// pair 是 nil 時的單一目前餘額
    let fallbackBalance: Double?
    let isReconcileFailed: Bool
    let badge: String?
    let isBusy: Bool
    let side: CGFloat
    let topInset: CGFloat

    /// 記住上次選的大字；預設扣卡後餘額
    @AppStorage("homeMainShowsDeposit") private var showsDeposit: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var bigSize: CGFloat = 48
    @ScaledMetric(relativeTo: .title3) private var currencySize: CGFloat = 20
    @ScaledMetric(relativeTo: .subheadline) private var formulaSize: CGFloat = 14
    @ScaledMetric(relativeTo: .largeTitle) private var failedSize: CGFloat = 34

    private var selection: Binding<Int> {
        return Binding<Int>(
            get: { showsDeposit ? 0 : 1 },
            set: { (index: Int) in showsDeposit = index == 0 }
        )
    }

    private var mainLabel: String {
        if pair == nil { return "目前餘額" }
        return showsDeposit ? "存款合計" : "扣卡後餘額"
    }

    private var mainValue: Double? {
        guard let pair = pair else { return fallbackBalance }
        return showsDeposit ? pair.deposit : pair.afterCards
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow
            amountRow
                .padding(.top, 4)
            if let pair = pair {
                formula(pair)
                    .padding(.top, 5)
            }
            if isReconcileFailed {
                Text("金額暫不顯示")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, side)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .modifier(HomeRise(delay: 0))
        .background {
            // 上緣延伸到狀態列後面，下緣多 10 讓浪線落在區塊邊界
            AuroraBackground(shift: pair != nil && showsDeposit)
                .padding(.top, -topInset)
                .padding(.bottom, -10)
        }
    }

    private var topRow: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    topTitle
                    if isBusy { ProgressView() }
                    if let text = badge { StaleCapsule(text: text) }
                }
            } else {
                // 資料日期不能被分段切換擠到截斷：同一列放不下就換到下一列
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        topTitle
                        Spacer(minLength: 0)
                        if isBusy { ProgressView() }
                        if let text = badge { StaleCapsule(text: text).fixedSize() }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            topTitle
                            Spacer(minLength: 0)
                            if isBusy { ProgressView() }
                        }
                        if let text = badge { StaleCapsule(text: text) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    @ViewBuilder
    private var topTitle: some View {
        if pair != nil {
            SegmentedPill(titles: ["存款合計", "扣卡後餘額"], selection: selection, label: "主要金額")
        } else {
            Text("目前餘額")
                .font(.headline)
                .foregroundStyle(Theme.text)
        }
    }

    private var amountRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if isReconcileFailed {
                Text("對帳未通過")
                    .font(.system(size: failedSize, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            } else if mainValue == nil {
                Text("尚無資料")
                    .font(.system(size: failedSize, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("NT$")
                    .font(.mtNumber(size: currencySize))
                    .foregroundStyle(Theme.text3)
                NumberText(value: mainValue, font: .mtNumber(size: bigSize), animation: Motion.roll)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenBalance)
    }

    private var spokenBalance: String {
        if isReconcileFailed { return mainLabel + "，對帳未通過" }
        guard let value = mainValue else { return mainLabel + "尚無資料" }
        var text: String = mainLabel + " " + Formats.money(value) + " 元"
        if pair == nil { text += "，存款扣除卡費" }
        return text
    }

    private func formula(_ pair: HomeBalancePair) -> some View {
        let first: Text = showsDeposit
            ? part("信用卡應繳 ", pair.cardDue)
            : part("存款合計 ", pair.deposit)
        let second: Text = showsDeposit
            ? part("扣卡後餘額 ", pair.afterCards)
            : part("− 信用卡應繳 ", pair.cardDue)
        let gap: CGFloat = showsDeposit ? 14 : 4
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: gap) {
                first.lineLimit(1)
                second.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                first.lineLimit(1).minimumScaleFactor(0.6)
                second.lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .font(.system(size: formulaSize, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(Theme.text3)
        .id(showsDeposit)
        .transition(.opacity)
        .animation(Animation.easeInOut(duration: 0.2), value: showsDeposit)
        .accessibilityElement(children: .combine)
    }

    private func part(_ label: String, _ value: Double) -> Text {
        return Text(label) + Text(Formats.money(value)).fontWeight(.semibold)
    }
}

// MARK: - ② 今日預算／發薪前可使用

/// 雙數字列其中一格的內容
private struct HomeSlot {
    /// 互換動畫用來認「同一塊」
    let key: String
    let label: String
    let amount: Double?
    /// 有值時取代數字（例如「資料未更新」）
    let message: String?
    let detail: String?
    /// 今日預算格的「已花」；其他格是 nil
    var spent: Double? = nil
    let color: Color
    let spoken: String
}

private struct HomePairRow: View {
    /// "銀行更新 HH:MM"
    let updatedNote: String?
    /// nil ＝ 沒有今日預算可顯示（舊快照、跨週）
    let today: HomeTodayBudget?
    let isSnapshotToday: Bool
    /// 快照日期 "MM/DD"
    let dataDate: String?
    /// 發薪日前可動用（已扣手機未同步記帳）
    let available: Double?
    let days: Int?
    /// 可動用裡已扣掉的固定扣款合計與儲蓄缺口，只用來組說明文字
    let fixedTotal: Double?
    let savingsGap: Double?
    let narrow: Bool

    /// 左側大格目前放哪一個：false＝今日預算（發薪前可使用在右）
    @AppStorage("homeMainShowsPayday") private var showsPayday: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var space
    @ScaledMetric(relativeTo: .largeTitle) private var mainSize: CGFloat = 48
    @ScaledMetric(relativeTo: .largeTitle) private var mainNarrowSize: CGFloat = 42
    @ScaledMetric(relativeTo: .headline) private var mainTitleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var mainNoteSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var sideTitleSize: CGFloat = 14
    @ScaledMetric(relativeTo: .title2) private var sideNumberSize: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var sideNoteSize: CGFloat = 13
    @ScaledMetric(relativeTo: .title) private var mainMessageSize: CGFloat = 28
    @ScaledMetric(relativeTo: .headline) private var sideMessageSize: CGFloat = 18

    var body: some View {
        let stacked: Bool = dynamicTypeSize.isAccessibilitySize
        let layout: AnyLayout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: narrow ? 8 : 10))
        let main: HomeSlot = showsPayday ? paydaySlot : todaySlot
        let other: HomeSlot = showsPayday ? todaySlot : paydaySlot
        return VStack(alignment: .leading, spacing: 8) {
            // 放在整列上方：互換前後位置不變
            if let updated = updatedNote {
                Text(updated)
                    .font(.system(size: sideNoteSize, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            layout {
                mainCell(main)
                    .frame(maxWidth: .infinity, alignment: .leading)
                sideButton(other, stretched: stacked)
                    .layoutPriority(1)
            }
            .frame(minHeight: 92, alignment: .bottom)
            // 說明放在整列下方：互換前後都在同一處，高度不變。朗讀內容已含在發薪那一格
            if let note = paydayNote {
                Text(note)
                    .font(.system(size: sideNoteSize, weight: .medium))
                    .foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? Animation.easeInOut(duration: 0.2) : Motion.swap, value: showsPayday)
    }

    private func mainCell(_ slot: HomeSlot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(slot.label)
                .font(.system(size: mainTitleSize, weight: .bold))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if let message = slot.message {
                Text(message)
                    .font(.system(size: mainMessageSize, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.vertical, 8)
            } else {
                NumberText(value: slot.amount, font: .mtNumber(size: narrow ? mainNarrowSize : mainSize, weight: .heavy), color: slot.color)
            }
            if let spent = slot.spent {
                Text("已花 " + Formats.money(spent))
                    .font(.system(size: mainTitleSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if let detail = slot.detail {
                Text(detail)
                    .font(.system(size: mainNoteSize, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(HomeSwapMotion(key: slot.key, space: space, startScale: 0.72, reduceMotion: reduceMotion))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(slot.spoken)
    }

    private func sideButton(_ slot: HomeSlot, stretched: Bool) -> some View {
        Button(action: { showsPayday.toggle() }) {
            HStack(spacing: narrow ? 6 : 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(slot.label)
                        .font(.system(size: sideTitleSize, weight: .semibold))
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let message = slot.message {
                        Text(message)
                            .font(.system(size: sideMessageSize, weight: .bold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    } else {
                        NumberText(value: slot.amount, font: .mtNumber(size: sideNumberSize), color: slot.color)
                    }
                    if let spent = slot.spent {
                        Text("已花 " + Formats.money(spent))
                            .font(.system(size: sideNoteSize, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if let detail = slot.detail {
                        Text(detail)
                            .font(.system(size: sideNoteSize, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text3)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .modifier(HomeSwapMotion(key: slot.key, space: space, startScale: 1.25, reduceMotion: reduceMotion))
                if stretched { Spacer(minLength: 8) }
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.vertical, 9)
            .padding(.leading, narrow ? 10 : 14)
            .padding(.trailing, narrow ? 9 : 12)
            .background(Theme.side, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.sideEdge, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .accessibilityLabel("互換今日預算與發薪前可使用")
        .accessibilityValue(slot.spoken)
    }

    /// 發薪前金額是負數時的說明：只列實際有扣的項目，兩項都沒扣就不顯示
    private var paydayNote: String? {
        guard let value = available, value < 0 else { return nil }
        var items: [String] = []
        if (fixedTotal ?? 0) > 0 { items.append("固定扣款") }
        if (savingsGap ?? 0) > 0 { items.append("儲蓄") }
        if items.isEmpty { return nil }
        return "發薪前金額已扣除" + items.joined(separator: "與")
    }

    private var paydaySlot: HomeSlot {
        var label: String = "發薪前可使用"
        var amount: Double? = nil
        var spoken: String = "發薪前可使用尚無資料"
        if let value = available {
            if value < 0 { label = "發薪前不足" }
            amount = abs(value)
            spoken = label + " " + Formats.money(abs(value)) + " 元"
        }
        var detail: String? = nil
        if let n = days {
            detail = "距發薪日 \(n) 天"
            spoken += "，距發薪日 \(n) 天"
        }
        if let note = paydayNote { spoken += "，" + note }
        let message: String? = amount == nil ? "尚無資料" : nil
        return HomeSlot(key: "payday", label: label, amount: amount, message: message, detail: detail, color: Theme.text, spoken: spoken)
    }

    private var todaySlot: HomeSlot {
        // 快照不是今天時不講今天的事
        if !isSnapshotToday {
            var detail: String = "資料日期不明"
            if let date = dataDate { detail = "依 " + date + " 資料" }
            return makeTodaySlot(amount: nil, message: "資料未更新", detail: detail, spoken: "今日預算資料未更新，" + detail)
        }
        guard let today = today else {
            return makeTodaySlot(amount: nil, message: "尚無資料", detail: nil, spoken: "今日預算尚無資料")
        }
        if today.isUsedUp {
            let left: Double = today.usedUpRemaining
            return makeTodaySlot(amount: left, detail: nil, spent: today.used, spoken: "今日預算 " + Formats.money(left) + " 元，已花 " + Formats.money(today.used) + " 元")
        }
        let spoken: String = "今日預算 " + Formats.money(today.remaining) + " 元，已花 " + Formats.money(today.used) + " 元"
        return makeTodaySlot(amount: today.remaining, detail: nil, spent: today.used, spoken: spoken)
    }

    private func makeTodaySlot(amount: Double?, message: String? = nil, detail: String?, spent: Double? = nil, spoken: String) -> HomeSlot {
        return HomeSlot(key: "today", label: "今日預算", amount: amount, message: message, detail: detail, spent: spent, color: Theme.today, spoken: spoken)
    }
}

/// 互換時兩塊從對方原位置滑到定位；減少動態效果時只淡入
private struct HomeSwapMotion: ViewModifier {
    let key: String
    let space: Namespace.ID
    let startScale: CGFloat
    let reduceMotion: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content
                .id(key)
                .transition(.opacity)
        } else {
            content
                .id(key)
                .matchedGeometryEffect(id: key, in: space, properties: .position, anchor: .leading)
                .transition(.scale(scale: startScale, anchor: .leading).combined(with: .opacity))
        }
    }
}

// MARK: - ③ 今日記帳

private struct HomeTodayRow: View {
    /// 今日的記帳，新的在前
    let todayEntries: [Entry]
    let action: () -> Void
    @ScaledMetric(relativeTo: .headline) private var textSize: CGFloat = 17
    @ScaledMetric(relativeTo: .title2) private var amountSize: CGFloat = 22

    private var countText: String {
        return "今日記帳 \(todayEntries.count) 筆"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.today)
                HomeSplitRow(
                    alignment: .firstTextBaseline,
                    leading: Text(countText)
                        .font(.system(size: textSize, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text),
                    trailing: total
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("開啟記帳紀錄")
        .accessibilityAction { action() }
    }

    @ViewBuilder
    private var total: some View {
        if !todayEntries.isEmpty {
            NumberText(value: RecentEntries.total(todayEntries), font: .mtNumber(size: amountSize), color: Theme.today)
        }
    }

    private var spoken: String {
        guard let latest = todayEntries.first else { return countText }
        var text: String = countText
        if todayEntries.count > 1 { text += "，合計 " + Formats.money(RecentEntries.total(todayEntries)) + " 元" }
        text += "，最新"
        if let time = RecentEntries.clock(latest.createdAt) { text += " " + time }
        if !latest.category.isEmpty && latest.category != "(未分類)" { text += " " + latest.category }
        text += "，" + Formats.money(latest.amount) + " 元"
        return text
    }
}

// MARK: - ④ 儲蓄里程碑

private struct HomeSavingsSection: View {
    let goal: HomeGoalState
    let side: CGFloat
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 16
    @ScaledMetric(relativeTo: .footnote) private var remainSize: CGFloat = 13
    @ScaledMetric(relativeTo: .headline) private var savedLabelSize: CGFloat = 17
    @ScaledMetric(relativeTo: .largeTitle) private var savedSize: CGFloat = 38
    @ScaledMetric(relativeTo: .headline) private var lineSize: CGFloat = 16
    @ScaledMetric(relativeTo: .headline) private var lineNumberSize: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            goalBlock
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, side)
        .padding(.vertical, 14)
        .background(Theme.card)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder
    private var goalBlock: some View {
        switch goal {
        case .hidden:
            EmptyView()
        case .allReached:
            VStack(alignment: .leading, spacing: 4) {
                Text("儲蓄目標")
                    .font(.system(size: titleSize, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text("目標已全數達成")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
        case .next(let next):
            VStack(alignment: .leading, spacing: 2) {
                HomeSplitRow(
                    alignment: .firstTextBaseline,
                    leading: Text("儲蓄目標 " + title(next))
                        .font(.system(size: titleSize, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text),
                    trailing: remainText(next)
                )
                if let actual = next.actual {
                    savedRow(actual, banks: next.banks)
                    if let step = HomeCalc.milestone(saved: actual, target: next.target) {
                        milestoneRow(step, saved: actual)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func remainText(_ next: Snapshot.NextGoal) -> some View {
        if let remaining = next.remaining {
            Text("尚差 " + Formats.money(remaining))
                .font(.system(size: remainSize, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.text3)
        }
    }

    /// 存放銀行接在金額後面；一行放不下就換行
    private func savedRow(_ actual: Double, banks: [String]) -> some View {
        let amount = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("已存")
                .font(.system(size: savedLabelSize, weight: .bold))
                .foregroundStyle(Theme.save)
            NumberText(value: actual, font: .mtNumber(size: savedSize), color: Theme.save)
        }
        let place: Text? = banks.isEmpty ? nil : Text("存於" + banks.joined(separator: "、"))
            .font(.system(size: remainSize, weight: .medium))
            .foregroundStyle(Theme.text2)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                amount
                if let text = place { text.lineLimit(1) }
            }
            VStack(alignment: .leading, spacing: 2) {
                amount
                if let text = place { text.fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private func milestoneRow(_ step: HomeMilestone, saved: Double) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "flag")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.save)
            milestoneText(step, saved: saved)
                .font(.system(size: lineSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
        }
    }

    /// 已存 0 時「再存」與「達成」是同一個數字，只寫下一階段。
    /// 放不下一行時整段換行，不在「達成」中間斷開
    @ViewBuilder
    private func milestoneText(_ step: HomeMilestone, saved: Double) -> some View {
        let reach: Text = Text(Formats.money(step.goal)).font(.mtNumber(size: lineNumberSize))
        if saved == 0 {
            (Text("下一階段 ") + reach)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        } else {
            let need: Text = Text(Formats.money(step.need)).font(.mtNumber(size: lineNumberSize))
            let first: Text = Text("再存 ") + need + Text("，")
            let second: Text = Text("達成 ") + reach
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    first.lineLimit(1)
                    second.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    first.lineLimit(1).minimumScaleFactor(0.5)
                    second.lineLimit(1).minimumScaleFactor(0.5)
                }
            }
        }
    }

    private func title(_ next: Snapshot.NextGoal) -> String {
        if let label = next.label, !label.isEmpty { return label }
        if let target = next.target {
            // 整千的大數用「萬」
            if target >= 10000 && target.truncatingRemainder(dividingBy: 1000) == 0 {
                return String(format: "%g 萬", target / 10000)
            }
            return Formats.money(target)
        }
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
            if let actual = next.actual {
                parts.append("已存 " + Formats.money(actual) + " 元")
                if !next.banks.isEmpty { parts.append("存於" + next.banks.joined(separator: "、")) }
                if let step = HomeCalc.milestone(saved: actual, target: next.target) {
                    if actual == 0 {
                        parts.append("下一階段 " + Formats.money(step.goal) + " 元")
                    } else {
                        parts.append("再存 " + Formats.money(step.need) + " 元，達成 " + Formats.money(step.goal) + " 元")
                    }
                }
            }
            if let remaining = next.remaining { parts.append("尚差 " + Formats.money(remaining) + " 元") }
            if let pct = next.pct { parts.append("進度 " + String(format: "%.1f%%", pct)) }
        }
        return parts.joined(separator: "，")
    }
}
