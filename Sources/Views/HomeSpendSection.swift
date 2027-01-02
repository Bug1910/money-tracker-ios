// 角色：首頁「支出分析」。右側文字頁籤「單日｜單週｜單月」，一次只顯示一種內容。
// 每日數字由 BudgetCalc.swift 的 SpendSeries 算好，單月由 MonthSpend 算好（含手機記帳，跟支出頁同一套）
// 再用 HomeCalc.spendBuckets 併成前三類＋其餘；這裡只排版。
// 單週的某一天可點，跳到單日並列出當日明細。
// 版面原則：放不下就換行或改直排，不擠、不裁；對帳未通過時三個檔位都不顯示金額。
import SwiftUI

struct HomeSpendSection: View {
    /// 命名的店名存在這裡，改了畫面要跟著換
    @ObservedObject var store: FolderStore
    let snapshot: Snapshot
    let series: SpendSeries
    /// 單月：金額大到小，第四名以後併成的那一類在最後
    let buckets: [HomeSpendBucket]
    let monthTotal: Double?
    /// "12 月"
    let monthLabel: String
    let hidesAmounts: Bool
    /// 單月的手機記帳說明：「含手機記帳 N 筆（金額）」「金額待補 N 筆」；都沒有是空的
    let phoneNotes: [String]
    /// 切到支出頁並停在固定扣款清單
    let openFixedCharges: () -> Void

    /// 0 單日／1 單週／2 單月
    @AppStorage("homeSpendRange") private var range: Int = 1
    /// 單日往回幾天；0 是今天
    @State private var dayBack: Int = 0
    /// 當日明細超過上限時是否全部列出；換日後收回
    @State private var showsAllItems: Bool = false
    /// 正在命名的那一家
    @State private var naming: MerchantNameTarget? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .body) private var categoryAmountSize: CGFloat = Spec.rowAmountSize
    /// 占比欄固定寬度，各列才對得齊
    @ScaledMetric(relativeTo: .subheadline) private var percentWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .subheadline) private var captionSize: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var noteSize: CGFloat = 14
    @ScaledMetric(relativeTo: .title) private var totalSize: CGFloat = 27
    @ScaledMetric(relativeTo: .title) private var daySize: CGFloat = 26
    @ScaledMetric(relativeTo: .headline) private var rowSize: CGFloat = 16
    @ScaledMetric(relativeTo: .title3) private var rowAmountSize: CGFloat = 20
    @ScaledMetric(relativeTo: .caption) private var barValueSize: CGFloat = 12
    @ScaledMetric(relativeTo: .footnote) private var timeWidth: CGFloat = 42

    private var current: Int {
        return min(max(range, 0), 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            // 疊在同一個位置交叉淡入
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    panel
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(current)
                .transition(.opacity)
            }
            .animation(reduceMotion ? nil : Motion.chartSwitch, value: current)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: dayBack) { (_: Int, _: Int) in showsAllItems = false }
        .onReceive(LaunchRouter.shared.closePanels) { (_: Void) in naming = nil }
        .sheet(item: $naming) { (target: MerchantNameTarget) in
            MerchantNameSheet(store: store, target: target, sameCount: snapshot.itemCount(raw: target.raw))
        }
    }

    // MARK: - 標題與頁籤

    private var header: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedHeader
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        title
                        Spacer(minLength: 8)
                        tabs
                    }
                    stackedHeader
                }
            }
        }
    }

    private var stackedHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
            tabs
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        Text("支出分析")
            .font(.system(size: titleSize, weight: .bold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private var tabs: some View {
        let selection: Binding<Int> = Binding<Int>(
            get: { current },
            set: { (index: Int) in range = index }
        )
        return SegmentedPill(titles: ["單日", "單週", "單月"], selection: selection, style: .underline, label: "統計期間")
    }

    // MARK: - 內容

    @ViewBuilder
    private var panel: some View {
        if hidesAmounts {
            note("金額暫不顯示")
        } else if current == 0 {
            dayPanel
        } else if current == 1 {
            weekPanel
        } else {
            monthPanel
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: noteSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text3)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 左標題、右期間；放不下改兩行
    private func caption(_ leading: String, _ trailing: String) -> some View {
        let first: Text = Text(leading)
            .font(.system(size: captionSize, weight: .semibold))
            .foregroundStyle(Theme.text2)
        let second: Text = Text(trailing)
            .font(.system(size: noteSize, weight: .medium))
            .foregroundStyle(Theme.text3)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                first.lineLimit(1)
                Spacer(minLength: 12)
                second.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                first.fixedSize(horizontal: false, vertical: true)
                second.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .monospacedDigit()
    }

    /// 左邊小標＋合計、右邊期間與說明；放不下時說明整句移到下面。
    /// inline：小標與合計同一行（單週）。不是 inline 的說明每句固定一行，放不下寧可略縮小也不拆開
    private func summaryHead(_ title: String, value: Double?, trailing: [String], inline: Bool) -> some View {
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: inline ? .firstTextBaseline : .bottom, spacing: 12) {
                summaryTotal(title, value: value, inline: inline).fixedSize()
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    ForEach(trailing, id: \.self) { (text: String) in
                        note(text).lineLimit(1)
                    }
                }
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    summaryTotal(title, value: value, inline: inline).fixedSize()
                    summaryTotal(title, value: value, inline: false)
                }
                ForEach(trailing, id: \.self) { (text: String) in
                    note(text)
                        .lineLimit(inline ? nil : 1)
                        .minimumScaleFactor(inline ? 1 : 0.5)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func summaryTotal(_ title: String, value: Double?, inline: Bool) -> some View {
        let layout: AnyLayout = inline
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout {
            Text(title)
                .font(.system(size: captionSize, weight: .semibold))
                .foregroundStyle(Theme.text2)
            NumberText(value: value, font: .mtNumber(size: totalSize))
        }
    }

    // MARK: - 單日

    @ViewBuilder
    private var dayPanel: some View {
        let limit: Int = series.maxDaysBack
        let back: Int = min(max(dayBack, 0), limit)
        let figures: SpendDayFigures = series.day(back: back)
        let ordered: DayDetail = series.detail(on: figures.date, names: store.merchantNames)
        // 首頁明細新的在上，跟記帳紀錄面板同方向
        let detail: DayDetail = DayDetail(living: newestFirst(ordered.living), fixed: newestFirst(ordered.fixed))
        dayHeader(back: back, limit: limit, figures: figures)

        if figures.amount == nil {
            note("尚無銀行資料")
        } else if figures.phoneOnly {
            note("僅含手機記帳")
        }
        if let extra = figures.fixedExtra {
            note("另有固定支出 " + Formats.money(extra))
        }

        // 沒有當日支出數字時不提「未計入合計」
        detailBlock(detail, missing: figures.amount == nil ? 0 : detail.missingCount)
    }

    /// 左邊換日、右邊當日支出；放不下改兩行
    private func dayHeader(back: Int, limit: Int, figures: SpendDayFigures) -> some View {
        let previous = stepButton("chevron.left", label: "前一日", enabled: back < limit) { dayBack = back + 1 }
        let next = stepButton("chevron.right", label: "後一日", enabled: back > 0) { dayBack = back - 1 }
        let date: Text = Text(SpendDates.long(figures.date))
            .font(.system(size: rowSize, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Theme.text)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    previous
                    date.lineLimit(1).fixedSize()
                    next
                }
                Spacer(minLength: 0)
                daySum(figures.amount, alignment: .trailing)
                    .padding(.trailing, 12)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 0) {
                    previous
                    date
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                    next
                }
                daySum(figures.amount, alignment: .leading)
                    .padding(.horizontal, 12)
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func daySum(_ amount: Double?, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text("當日支出")
                .font(.system(size: noteSize, weight: .semibold))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
            NumberText(value: amount, font: .mtNumber(size: daySize))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 當日明細

    private static let detailRowLimit: Int = 8

    /// 傳進來的是「有時間的由早到晚、沒時間的在後」：有時間的反過來，沒時間的順序不動。
    /// 同一分鐘的兩筆手機記帳照完整時間戳排，跟記帳紀錄面板一致
    private func newestFirst(_ rows: [DayDetailRow]) -> [DayDetailRow] {
        let timed: [DayDetailRow] = rows.filter { (row: DayDetailRow) -> Bool in row.time != nil }
        let untimed: [DayDetailRow] = rows.filter { (row: DayDetailRow) -> Bool in row.time == nil }
        let flipped: [DayDetailRow] = Array(timed.reversed())
        let sortedRows: [DayDetailRow] = flipped.sorted { (a: DayDetailRow, b: DayDetailRow) -> Bool in
            let first: String = a.time ?? ""
            let second: String = b.time ?? ""
            if first != second { return first > second }
            let firstStamp: String = a.phone?.createdAt ?? ""
            let secondStamp: String = b.phone?.createdAt ?? ""
            if firstStamp != secondStamp { return firstStamp > secondStamp }
            return a.id > b.id
        }
        return sortedRows + untimed
    }

    @ViewBuilder
    private func detailBlock(_ detail: DayDetail, missing: Int) -> some View {
        if detail.count == 0 {
            note("尚無明細")
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        } else {
            let shown: DayDetail = showsAllItems ? detail : detail.prefix(HomeSpendSection.detailRowLimit)
            let hasTime: Bool = detail.hasTime
            VStack(alignment: .leading, spacing: 6) {
                detailTitle(missing: missing)
                ForEach(shown.living) { (row: DayDetailRow) in
                    detailRow(row, hasTime: hasTime)
                }
                if !shown.fixed.isEmpty {
                    detailHeading("固定支出", size: captionSize, color: Theme.text2)
                        .padding(.top, 2)
                    ForEach(shown.fixed) { (row: DayDetailRow) in
                        detailRow(row, hasTime: hasTime)
                    }
                }
                if shown.count < detail.count {
                    Button(action: {
                        withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { showsAllItems = true }
                    }) {
                        Text("全部 \(detail.count) 筆")
                            .font(.system(size: captionSize, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            // 一律用完整高度：展開後最後一列的金額曾被垂直壓縮而縮小字級
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 6)
        }
    }

    /// 「當日明細」與金額待補的說明併一行；放不下改兩行，只在「，」後換行
    @ViewBuilder
    private func detailTitle(missing: Int) -> some View {
        let heading = detailHeading("當日明細", size: rowSize, color: Theme.text)
        if missing > 0 {
            let text: String = "金額待補 \(missing) 筆，未計入合計"
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    heading.lineLimit(1)
                    Spacer(minLength: 0)
                    note(text).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    heading
                    note(text).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    heading
                    note(text.replacingOccurrences(of: "，", with: "，\n"))
                }
            }
        } else {
            heading
        }
    }

    private func detailHeading(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }

    /// 可命名的列整列可點；兩種列的最小高度相同，列距才一致
    @ViewBuilder
    private func detailRow(_ row: DayDetailRow, hasTime: Bool) -> some View {
        if row.canName, let raw = row.titleRaw {
            Button(action: { naming = MerchantNameTarget(raw: raw) }) {
                detailContent(row, hasTime: hasTime)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityLabel(spokenRow(row) + (row.isNamed ? "，已命名" : "，可命名"))
            .accessibilityHint("編輯店名")
        } else {
            detailContent(row, hasTime: hasTime)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenRow(row))
        }
    }

    /// 左時間、中店名與分類帳戶、右金額；大字級改直排。手機記帳走共用排法
    private func detailContent(_ row: DayDetailRow, hasTime: Bool) -> some View {
        Group {
            if let entry = row.phone {
                phoneContent(entry, title: row.title, time: row.time, hasTime: hasTime)
            } else if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    if let time = row.time { detailTime(time) }
                    detailLabels(row)
                    detailAmount(row.amount)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if hasTime {
                        // 沒時間的列留白，店名才對得齊
                        detailTime(row.time ?? " ")
                            .frame(width: timeWidth, alignment: .leading)
                    }
                    detailLabels(row)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    detailAmount(row.amount)
                        .layoutPriority(1)
                }
            }
        }
    }

    /// 這裡只列還沒對帳的手機記帳
    private func phoneHead(_ entry: Entry) -> [String] {
        return entry.headParts(when: RecentEntries.clock(entry.createdAt), isMatched: false, isPending: store.isPending(entry), showsSaved: false)
    }

    /// 時間的位置跟帳本列一樣（左邊時間欄；大字級在最上面一行），副標第一行就不再重複
    private func phoneContent(_ entry: Entry, title: String, time: String?, hasTime: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if hasTime && !dynamicTypeSize.isAccessibilitySize {
                // 沒時間的列留白，店名才對得齊
                detailTime(time ?? " ")
                    .frame(width: timeWidth, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                if dynamicTypeSize.isAccessibilitySize, let time = time {
                    detailTime(time)
                }
                PhoneEntryLines(
                    title: title,
                    head: phoneHead(entry),
                    tail: entry.tailParts,
                    titleFont: .system(size: captionSize, weight: .semibold),
                    detailFont: .system(size: noteSize, weight: .medium).monospacedDigit(),
                    detailColor: Theme.text3,
                    stacked: dynamicTypeSize.isAccessibilitySize,
                    amount: detailAmount(entry.amount, missing: entry.isAmountMissing),
                    hidesTime: time != nil
                )
            }
        }
    }

    private func detailTime(_ text: String) -> some View {
        Text(text)
            .font(.system(size: noteSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text3)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func detailLabels(_ row: DayDetailRow) -> some View {
        let oneLine: Bool = row.canName && !row.isNamed && row.title.allSatisfy { (c: Character) -> Bool in c.isASCII }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // 店名不限行數：大字級窄畫面限兩行會被截掉。
                // 例外是還沒命名的帳單原文（長英文會從字中間斷開）：一行加刪節號，點開看全部
                Text(row.title)
                    .font(.system(size: captionSize, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .lineLimit(oneLine ? 1 : nil)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                if row.isNamed { NamedMark() }
            }
            if row.canName && !row.isNamed {
                // 放不下一行時膠囊換到下一行
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if let text = row.subtitle { note(text).lineLimit(1) }
                        NamePill()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !row.subtitleParts.isEmpty { subtitleLines(row.subtitleParts) }
                        NamePill()
                    }
                }
            } else if !row.subtitleParts.isEmpty {
                subtitleLines(row.subtitleParts)
            }
        }
    }

    /// 跟 note 同一個字級，放不下只在「・」處換行
    private func subtitleLines(_ parts: [String]) -> some View {
        DotSeparatedLines(parts: parts, font: .system(size: noteSize, weight: .medium).monospacedDigit(), color: Theme.text3)
    }

    /// 退款寫「−N」並用次要文字色
    private func detailAmount(_ value: Double, missing: Bool = false) -> some View {
        let isRefund: Bool = value.rounded() < 0
        let shown: String = missing ? "—" : Formats.signed(value)
        return Text(shown)
            .font(.mtNumber(size: rowSize, weight: .semibold))
            .foregroundStyle(isRefund ? Theme.text2 : Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func spokenRow(_ row: DayDetailRow) -> String {
        if let entry = row.phone {
            var spokenParts: [String] = [row.title] + phoneHead(entry) + entry.tailParts
            // 金額待補的筆副標已經寫了，不再唸「0 元」
            if !entry.isAmountMissing {
                spokenParts.append((row.amount < 0 ? "退款 " : "") + Formats.money(abs(row.amount)) + " 元")
            }
            return spokenParts.joined(separator: "，")
        }
        var parts: [String] = []
        if let time = row.time { parts.append(time) }
        parts.append(row.title)
        if let category = row.category { parts.append(category) }
        if let account = row.account { parts.append(account) }
        if let place = row.place { parts.append(place) }
        if row.amount.rounded() < 0 {
            parts.append("退款 " + Formats.money(-row.amount) + " 元")
        } else {
            parts.append(Formats.money(row.amount) + " 元")
        }
        return parts.joined(separator: "，")
    }

    private func stepButton(_ icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(enabled ? Theme.accent : Theme.line)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    // MARK: - 單週

    @ViewBuilder
    private var weekPanel: some View {
        let week: SpendWeek = series.currentWeek()
        // 舊格式快照沒有每日支出、手機也沒記帳時，不畫 0 與空圖（0 會被看成這週沒花錢）
        if !series.hasDailyData && (week.total ?? 0) == 0 {
            caption("週生活支出", week.rangeLabel)
            note("尚無每日支出資料")
        } else {
            let weekNotes: [String] = [week.rangeLabel, week.note].compactMap { (text: String?) -> String? in text }
            summaryHead("週生活支出", value: week.total, trailing: weekNotes, inline: true)
            if week.hasMixedDays {
                note("部分日期含固定支出")
            }
            if dynamicTypeSize.isAccessibilitySize {
                weekRows(week.days)
            } else {
                weekColumns(week.days)
            }
        }
        if week.fixedTotal != nil || !week.fixedItems.isEmpty {
            fixedBlock(week)
        }
    }

    // MARK: - 單週的固定支出

    private static let fixedRowLimit: Int = 4

    /// 第一行合計、第二行項目名稱；各項金額在固定扣款清單看。有清單時整列可點，跟事項頁的入口去同一處
    @ViewBuilder
    private func fixedBlock(_ week: SpendWeek) -> some View {
        if week.hasChargeList {
            Button(action: openFixedCharges) {
                fixedContent(week, showsChevron: true)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(spokenFixed(week))
            .accessibilityHint("開啟固定扣款清單")
        } else {
            fixedContent(week, showsChevron: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenFixed(week))
        }
    }

    private func fixedContent(_ week: SpendWeek, showsChevron: Bool) -> some View {
        let name: Text = Text(week.fixedTotal == nil ? "固定支出" : "本週固定支出")
            .font(.system(size: rowSize, weight: .bold))
            .foregroundStyle(Theme.text)
        let amount: Text? = week.fixedTotal.map { (total: Double) -> Text in
            Text(Formats.money(total))
                .font(.system(size: rowSize, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.text)
        }
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        name.lineLimit(1)
                        Spacer(minLength: 0)
                        if let value = amount { value.lineLimit(1) }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        if let value = amount { value.lineLimit(1).minimumScaleFactor(0.5) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !week.fixedItems.isEmpty {
                    fixedNames(week.fixedItems)
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    /// 「甲、乙 等 N 項」；一行放不下就一個名稱一行，名稱才不會從中間折開
    private func fixedNames(_ items: [SpendFixedItem]) -> some View {
        let shown: [SpendFixedItem] = Array(items.prefix(2))
        let more: String? = items.count > shown.count ? "等 \(items.count) 項" : nil
        var line: String = shown.map { (item: SpendFixedItem) -> String in item.title }.joined(separator: "、")
        if let text = more { line += " " + text }
        return ViewThatFits(in: .horizontal) {
            note(line).lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(shown) { (item: SpendFixedItem) in
                    note(item.title)
                }
                if let text = more {
                    note(text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func spokenFixed(_ week: SpendWeek) -> String {
        var parts: [String] = []
        if let total = week.fixedTotal {
            parts.append("本週固定支出 " + Formats.money(total) + " 元")
        } else {
            parts.append("固定支出")
        }
        for item in week.fixedItems.prefix(HomeSpendSection.fixedRowLimit) {
            parts.append(item.title + " " + Formats.money(item.amount) + " 元")
        }
        let hidden: Int = week.fixedItems.count - HomeSpendSection.fixedRowLimit
        if hidden > 0 { parts.append("另有 \(hidden) 項") }
        return parts.joined(separator: "，")
    }

    private static let weekNames: [String] = ["一", "二", "三", "四", "五", "六", "日"]

    private func largestAmount(_ days: [SpendWeekDay]) -> Double {
        var largest: Double = 0
        for day in days { largest = max(largest, day.amount ?? 0) }
        return largest
    }

    private func spokenDay(_ day: SpendWeekDay) -> String {
        let name: String = "週" + HomeSpendSection.weekNames[day.id]
        if let amount = day.amount { return name + " " + Formats.money(amount) + " 元" }
        return name + " 尚無資料"
    }

    private func weekColumns(_ days: [SpendWeekDay]) -> some View {
        let largest: Double = largestAmount(days)
        // 每欄要有 44 點可點：欄距 0、長條區吃進左右邊距（最窄 320 寬的邊距是 16，不會出畫面）
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(days) { (day: SpendWeekDay) in
                weekColumn(day, largest: largest)
            }
        }
        .padding(.horizontal, -10)
        .padding(.top, 4)
    }

    /// 未來日、沒有資料的日子不可點
    @ViewBuilder
    private func dayTarget<Content: View>(_ day: SpendWeekDay, content: Content) -> some View {
        if day.amount != nil, let back = series.daysBack(to: day.key) {
            Button(action: {
                dayBack = back
                range = 0
            }) {
                content.contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(spokenDay(day))
            .accessibilityHint("檢視當日明細")
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenDay(day))
        }
    }

    private func weekColumn(_ day: SpendWeekDay, largest: Double) -> some View {
        var height: CGFloat = 0
        if let amount = day.amount, amount > 0, largest > 0 {
            height = max(3, CGFloat(amount / largest) * 92)
        }
        let shape = UnevenRoundedRectangle(
            cornerRadii: RectangleCornerRadii(topLeading: 5, bottomLeading: 0, bottomTrailing: 0, topTrailing: 5)
        )
        let column = VStack(spacing: 4) {
            VStack(spacing: 2) {
                Spacer(minLength: 0)
                if let amount = day.amount {
                    Text(Formats.money(amount))
                        .font(.system(size: barValueSize, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        // 欄距是 0，相鄰的五位數金額靠這裡分開
                        .padding(.horizontal, 1)
                }
                shape
                    .fill(day.isToday ? Theme.today : Theme.bar1)
                    .frame(maxWidth: 22)
                    .frame(height: height)
            }
            .frame(height: 116)
            // 欄距是 0，各欄的底線會接成一條基準線
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            Text(HomeSpendSection.weekNames[day.id])
                .font(.system(size: noteSize, weight: day.isToday ? .heavy : .semibold))
                .foregroundStyle(day.isToday ? Theme.today : Theme.text3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        return dayTarget(day, content: column)
    }

    /// 大字級：七根直條放不下，改成一天一列
    private func weekRows(_ days: [SpendWeekDay]) -> some View {
        let largest: Double = largestAmount(days)
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(days) { (day: SpendWeekDay) in
                dayTarget(day, content: weekRow(day, largest: largest))
            }
        }
    }

    private func weekRow(_ day: SpendWeekDay, largest: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("週" + HomeSpendSection.weekNames[day.id])
                .font(.system(size: rowSize, weight: .semibold))
                .foregroundStyle(day.isToday ? Theme.today : Theme.text2)
            if let amount = day.amount {
                Text(Formats.money(amount))
                    .font(.mtNumber(size: rowAmountSize))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                bar(ratio: largest > 0 ? amount / largest : 0, color: day.isToday ? Theme.today : Theme.bar1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bar(ratio: Double, color: Color, height: CGFloat = 9) -> some View {
        GeometryReader { (proxy: GeometryProxy) in
            RoundedRectangle(cornerRadius: height / 2)
                .fill(color)
                .frame(width: ratio > 0 ? max(height, proxy.size.width * CGFloat(min(ratio, 1))) : 0)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    // MARK: - 單月

    @ViewBuilder
    private var monthPanel: some View {
        // 左邊標題直接帶月份；右邊每句一行（最多兩句），筆數與金額不拆開
        summaryHead(monthLabel + "支出", value: monthTotal, trailing: phoneNotes, inline: false)
        if buckets.isEmpty {
            note("本月尚無支出紀錄")
        } else {
            categoryList
        }
    }

    private var categoryList: some View {
        var sum: Double = 0
        for bucket in buckets {
            sum += bucket.amount
        }
        // 100% ＝該月合計，占比才會跟支出頁一樣（有退款成負數的分類時，各條加總不等於合計）
        var base: Double = sum
        if let total = monthTotal, total > 0 { base = total }
        return VStack(spacing: 10) {
            ForEach(buckets) { (bucket: HomeSpendBucket) in
                categoryRow(bucket, share: base > 0 ? bucket.amount / base : 0)
            }
        }
        .padding(.top, 4)
    }

    /// 跟支出頁同一套分類顏色；併成的那一條（「其餘 N 類」「甲與乙」）用「其他」的顏色
    private static func categoryColor(_ bucket: HomeSpendBucket) -> Color {
        let merged: Bool = bucket.id == 3 && (bucket.name.hasPrefix("其餘") || bucket.name.contains("與"))
        return SpendPalette.category(merged ? "其他" : bucket.name)
    }

    private func categoryRow(_ bucket: HomeSpendBucket, share: Double) -> some View {
        let percent: String = Formats.percent(share * 100, amount: bucket.amount)
        let name: Text = Text(bucket.name)
            .font(.system(size: rowSize, weight: .semibold))
            .foregroundStyle(Theme.text)
        let amount: Text = Text(Formats.money(bucket.amount))
            .font(.mtNumber(size: categoryAmountSize))
            .foregroundStyle(Theme.text)
        let pct = Text(percent)
            .font(.system(size: captionSize, weight: .semibold))
            .foregroundStyle(Theme.text3)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: percentWidth, alignment: .trailing)
        return VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name.lineLimit(1)
                    Spacer(minLength: 0)
                    amount.lineLimit(1)
                    pct
                }
                VStack(alignment: .leading, spacing: 2) {
                    name.fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        amount.lineLimit(1).minimumScaleFactor(0.5)
                        Spacer(minLength: 0)
                        pct
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // 條長＝占本月合計的比例，跟右邊的百分比同一個基準
            bar(ratio: share, color: HomeSpendSection.categoryColor(bucket), height: 6)
                .background(Theme.line.opacity(0.7), in: RoundedRectangle(cornerRadius: 3))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bucket.name + " " + Formats.money(bucket.amount) + " 元，占 " + percent)
    }
}
