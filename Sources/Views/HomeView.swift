// 角色：首頁（定案款 H2「深海極光」）。由上到下：
// ① 極光主區（分段切換＋銀行更新時間、大字、算式、近 30 日走勢線）  ② 今日花費｜發薪前可使用（點右卡互換）
// ③ 今日記帳列  ④ 儲蓄目標  ⑤ 支出分析（單日／單週／單月，HomeSpendSection.swift）
// ⑥ 資產走勢（HomeTrendSection.swift）。②③④ 與走勢線的畫法在 HomeParts.swift。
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
    /// 切到支出頁並停在固定扣款清單
    let openFixedCharges: () -> Void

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
        .onReceive(LaunchRouter.shared.closePanels) { (_: Void) in
            showRecent = false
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
        // 今天金額待補的手機記帳筆數（沒算進今日花費，要交代）
        let missingToday: Int = RecentEntries.ofToday(shownEntries).filter { (e: Entry) -> Bool in e.isAmountMissing }.count
        let side: CGFloat = narrow ? 14 : 16
        // 單月跟支出頁「本月」同一個算法（含手機記帳），兩頁的合計與分類才會一樣
        let monthKey: String = spendMonthKey
        let monthSpend: MonthSpend = MonthSpend.make(snapshot: snapshot, entries: shownEntries, month: monthKey)
        let hasMonthData: Bool = monthSpend.phoneCount > 0 || snapshot.months.contains { (m: Snapshot.MonthBlock) -> Bool in m.month == monthKey }
        return ScrollView {
            VStack(spacing: 0) {
                HomeHero(
                    snapshot: snapshot,
                    entries: shownEntries,
                    updatedNote: updatedNote,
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
                    HomePairCards(
                        spentToday: figures.spentToday,
                        isSnapshotToday: figures.isSnapshotToday,
                        missingToday: missingToday,
                        dataDate: dataDate,
                        available: liquidFigures?.available,
                        days: snapshot.liquid?.daysToPaydayFromToday,
                        fixedTotal: snapshot.liquid?.fixedOutflowsTotal,
                        savingsGap: snapshot.liquid?.savingsGap,
                        width: size.width - side * 2,
                        narrow: narrow
                    )
                    .padding(.horizontal, side)
                    .padding(.top, 4)
                    .modifier(HomeRise(delay: 0.05))
                }
                HomeTodayRow(todayEntries: RecentEntries.ofToday(shownEntries), action: { showRecent = true })
                    .padding(.horizontal, side)
                    .padding(.top, 4)
                    .modifier(HomeRise(delay: 0.1))
                if showSavings(figures.goal) {
                    HomeSavingsCard(goal: figures.goal, side: side)
                        .modifier(HomeRise(delay: 0.15))
                }
                // 上半（現況）與下半（分析）的分界
                Rectangle()
                    .fill(Theme.card)
                    .frame(height: 6)
                    .accessibilityHidden(true)
                HomeSpendSection(
                    store: store,
                    snapshot: snapshot,
                    series: SpendSeries.make(snapshot: snapshot, entries: shownEntries),
                    buckets: buckets(monthSpend),
                    monthTotal: hasMonthData ? monthSpend.total : nil,
                    monthLabel: spendMonthLabel,
                    hidesAmounts: figures.isReconcileFailed,
                    phoneNotes: phoneNotes(monthSpend),
                    openFixedCharges: openFixedCharges
                )
                .padding(.horizontal, side)
                .padding(.top, 2)
                .padding(.bottom, 12)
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

    private func buckets(_ spend: MonthSpend) -> [HomeSpendBucket] {
        let items: [(name: String, amount: Double)] = spend.categories.map { (c: MonthCategorySpend) -> (name: String, amount: Double) in
            (name: c.name, amount: c.amount)
        }
        return HomeCalc.spendBuckets(items: items, rest: 0, restCount: nil)
    }

    private func phoneNotes(_ spend: MonthSpend) -> [String] {
        var notes: [String] = []
        if spend.phoneCount > 0 {
            notes.append("含手機記帳 \(spend.phoneCount) 筆（" + Formats.signed(spend.phoneTotal) + "）")
        }
        if spend.missingCount > 0 {
            notes.append("金額待補 \(spend.missingCount) 筆")
        }
        return notes
    }

    /// 跟支出頁「本月」挑同一個月份
    private var spendMonthKey: String {
        return snapshot.thisMonth?.month ?? MonthSpend.monthKeys(snapshot: snapshot, entries: shownEntries).last ?? ""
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

/// 各區依序淡入上移（最後一區 0.25＋0.25＝0.5 秒結束）；減少動態效果時直接顯示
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
                    withAnimation(Motion.chartSwitch.delay(delay)) { shown = true }
                }
            }
    }
}

// MARK: - ① 極光主區

private struct HomeHero: View {
    let snapshot: Snapshot
    let entries: [Entry]
    /// "銀行更新 HH:MM"
    let updatedNote: String?
    /// nil ＝ 舊快照缺 holdings 欄位或對帳未通過：不顯示分段切換
    let pair: HomeBalancePair?
    /// pair 是 nil 時的單一目前餘額
    let fallbackBalance: Double?
    let isReconcileFailed: Bool
    /// 快照不是今天時有值
    let badge: String?
    let isBusy: Bool
    let side: CGFloat
    let topInset: CGFloat

    /// 記住上次選的大字；預設扣卡後餘額
    @AppStorage("homeMainShowsDeposit") private var showsDeposit: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var bigSize: CGFloat = Spec.homeBalanceSize
    @ScaledMetric(relativeTo: .title3) private var currencySize: CGFloat = 15
    @ScaledMetric(relativeTo: .footnote) private var formulaSize: CGFloat = 14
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
        let spark: HomeSpark? = HomeSpark.make(snapshot: snapshot, entries: entries, showsDeposit: showsDeposit)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                topRow
                amountRow
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                if pair != nil || spark != nil {
                    formula(spanNote: spark.map { (s: HomeSpark) -> String in "近 \(s.values.count) 日" })
                        .padding(.top, 2)
                }
                if isReconcileFailed {
                    Text("金額暫不顯示")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, side)
            // 走勢線貼齊左右邊
            if let spark = spark {
                HomeSparkline(spark: spark)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .modifier(HomeRise(delay: 0))
        .background {
            // 上緣延伸到狀態列後面，下緣往下暈到小卡後面再淡出
            AuroraBackground(shift: pair != nil && showsDeposit, showsWave: false)
                .mask(
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: Color.black, location: 0.72),
                            Gradient.Stop(color: Color.clear, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .padding(.top, -topInset)
                .padding(.bottom, -34)
        }
    }

    private var topRow: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    topTitle
                    if isBusy { ProgressView() }
                    status
                }
            } else {
                // 銀行更新時間不能被分段切換擠到截斷：同一列放不下就換到下一列
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        topTitle
                        Spacer(minLength: 0)
                        if isBusy { ProgressView() }
                        status.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            topTitle
                            Spacer(minLength: 0)
                            if isBusy { ProgressView() }
                        }
                        status.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    /// 快照是今天：一行小字。不是今天：改用有時鐘的膠囊（字裡帶日期）
    @ViewBuilder
    private var status: some View {
        if let text = badge {
            StaleCapsule(text: updatedNote ?? text)
        } else if let text = updatedNote {
            Text(text)
                .font(.system(size: formulaSize, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.text3)
        }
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

    /// 算式行；右端是走勢線的期間（朗讀已含在走勢線那邊）
    @ViewBuilder
    private func formula(spanNote: String?) -> some View {
        if let pair = pair {
            let first: Text = showsDeposit
                ? part("信用卡應繳 ", pair.cardDue)
                : part("存款合計 ", pair.deposit)
            let second: Text = showsDeposit
                ? part("扣卡後餘額 ", pair.afterCards)
                : part("− 信用卡應繳 ", pair.cardDue)
            let gap: CGFloat = showsDeposit ? 12 : 4
            ViewThatFits(in: .horizontal) {
                HStack(spacing: gap) {
                    first.lineLimit(1)
                    second.lineLimit(1)
                    if let note = spanNote {
                        Spacer(minLength: 8)
                        spanText(note)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    first.lineLimit(1).minimumScaleFactor(0.6)
                    second.lineLimit(1).minimumScaleFactor(0.6)
                    if let note = spanNote {
                        spanText(note).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .font(.system(size: formulaSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text3)
            .id(showsDeposit)
            .transition(.opacity)
            .animation(reduceMotion ? nil : Motion.segmentSwitch, value: showsDeposit)
            .accessibilityElement(children: .combine)
        } else if let note = spanNote {
            spanText(note)
                .font(.system(size: formulaSize, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func spanText(_ text: String) -> some View {
        Text(text)
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    private func part(_ label: String, _ value: Double) -> Text {
        return Text(label) + Text(Formats.money(value)).fontWeight(.semibold)
    }
}
