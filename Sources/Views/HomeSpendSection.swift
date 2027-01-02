// 角色：首頁「支出分析」。右側文字頁籤「單日｜單週｜單月」，一次只顯示一種內容。
// 每日數字由 BudgetCalc.swift 的 SpendSeries 算好，單月類別沿用 HomeCalc.spendBuckets；這裡只排版。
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
    /// 「未含 N 筆待對帳支出（金額）」；沒有就是 nil
    let phoneNote: String?
    /// "銀行更新 HH:MM"
    let updatedNote: String?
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
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 18
    @ScaledMetric(relativeTo: .subheadline) private var tabSize: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var captionSize: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var noteSize: CGFloat = 13
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize: CGFloat = 40
    @ScaledMetric(relativeTo: .largeTitle) private var daySize: CGFloat = 52
    @ScaledMetric(relativeTo: .headline) private var rowSize: CGFloat = 16
    @ScaledMetric(relativeTo: .title3) private var rowAmountSize: CGFloat = 20
    @ScaledMetric(relativeTo: .caption) private var barValueSize: CGFloat = 12
    @ScaledMetric(relativeTo: .footnote) private var timeWidth: CGFloat = 42

    private var current: Int {
        return min(max(range, 0), 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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
            .animation(reduceMotion ? nil : Animation.easeInOut(duration: 0.19), value: current)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: dayBack) { (_: Int, _: Int) in showsAllItems = false }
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
        // 間距不可拿掉：最大字級時三個字會連成一串
        HStack(spacing: 8) {
            tab(0, "單日")
            tab(1, "單週")
            tab(2, "單月")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("統計期間")
    }

    private func tab(_ index: Int, _ name: String) -> some View {
        let selected: Bool = current == index
        return Button(action: { range = index }) {
            VStack(spacing: 4) {
                Text(name)
                    .font(.system(size: tabSize, weight: selected ? .bold : .semibold))
                    .foregroundStyle(selected ? Theme.text : Theme.text3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Capsule()
                    .fill(selected ? Theme.today : Color.clear)
                    .frame(width: 22, height: 2.5)
            }
            .frame(minWidth: 52, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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

    // MARK: - 單日

    @ViewBuilder
    private var dayPanel: some View {
        let limit: Int = series.maxDaysBack
        let back: Int = min(max(dayBack, 0), limit)
        let figures: SpendDayFigures = series.day(back: back)
        let detail: DayDetail = series.detail(on: figures.date, names: store.merchantNames)
        HStack(spacing: 4) {
            stepButton("chevron.left", label: "前一日", enabled: back < limit) { dayBack = back + 1 }
            Text(SpendDates.long(figures.date))
                .font(.system(size: rowSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            stepButton("chevron.right", label: "後一日", enabled: back > 0) { dayBack = back - 1 }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

        VStack(spacing: 4) {
            Text("當日支出")
                .font(.system(size: captionSize, weight: .semibold))
                .foregroundStyle(Theme.text2)
            NumberText(value: figures.amount, font: .mtNumber(size: daySize))
            if figures.amount == nil {
                note("尚無銀行資料")
            } else if figures.phoneOnly {
                note("僅含手機記帳")
            }
            if figures.amount != nil && detail.missingCount > 0 {
                // 一行放不下只在「，」後換行
                let missing: String = "金額待補 \(detail.missingCount) 筆，未計入合計"
                ViewThatFits(in: .horizontal) {
                    note(missing).lineLimit(1)
                    note(missing.replacingOccurrences(of: "，", with: "，\n"))
                }
            }
            if let extra = figures.fixedExtra {
                note("另有固定支出 " + Formats.money(extra))
            }
            if let updated = updatedNote {
                note(updated)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)

        detailBlock(detail)
    }

    // MARK: - 當日明細

    private static let detailRowLimit: Int = 8

    @ViewBuilder
    private func detailBlock(_ detail: DayDetail) -> some View {
        if detail.count == 0 {
            note("尚無明細")
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        } else {
            let shown: DayDetail = showsAllItems ? detail : detail.prefix(HomeSpendSection.detailRowLimit)
            let hasTime: Bool = detail.hasTime
            VStack(alignment: .leading, spacing: 10) {
                detailHeading("當日明細", size: rowSize, color: Theme.text)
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
                        withAnimation(reduceMotion ? nil : Animation.easeInOut(duration: 0.19)) { showsAllItems = true }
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
        caption("週生活支出", week.rangeLabel)
        // 舊格式快照沒有每日支出、手機也沒記帳時，不畫 0 與空圖（0 會被看成這週沒花錢）
        if !series.hasDailyData && (week.total ?? 0) == 0 {
            note("尚無每日支出資料")
        } else {
            NumberText(value: week.total, font: .mtNumber(size: totalSize))
            if let text = week.note {
                note(text)
            }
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

    /// 有固定扣款清單時整段可點，跟事項頁的入口去同一處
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
        let shown: [SpendFixedItem] = Array(week.fixedItems.prefix(HomeSpendSection.fixedRowLimit))
        let hidden: Int = week.fixedItems.count - shown.count
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                if let total = week.fixedTotal {
                    fixedRow("本週固定支出", total, isHeader: true)
                } else {
                    Text("固定支出")
                        .font(.system(size: rowSize, weight: .bold))
                        .foregroundStyle(Theme.text)
                }
                ForEach(shown) { (item: SpendFixedItem) in
                    fixedRow(item.title, item.amount, isHeader: false)
                }
                if hidden > 0 {
                    note("另有 \(hidden) 項")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
    }

    /// 左名稱、右金額；放不下改兩行
    private func fixedRow(_ name: String, _ value: Double, isHeader: Bool) -> some View {
        let title: Text = Text(name)
            .font(.system(size: isHeader ? rowSize : captionSize, weight: isHeader ? .bold : .medium))
            .foregroundStyle(isHeader ? Theme.text : Theme.text2)
        let amount: Text = Text(Formats.money(value))
            .font(.system(size: isHeader ? rowSize : captionSize, weight: isHeader ? .bold : .semibold))
            .foregroundStyle(Theme.text)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                title.lineLimit(1)
                Spacer(minLength: 0)
                amount.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                title.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                amount.lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .monospacedDigit()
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
            height = max(3, CGFloat(amount / largest) * 108)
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
            .frame(height: 136)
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

    private func bar(ratio: Double, color: Color) -> some View {
        GeometryReader { (proxy: GeometryProxy) in
            RoundedRectangle(cornerRadius: 4.5)
                .fill(color)
                .frame(width: ratio > 0 ? max(9, proxy.size.width * CGFloat(min(ratio, 1))) : 0)
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }

    // MARK: - 單月

    @ViewBuilder
    private var monthPanel: some View {
        caption("月累計支出", monthLabel + "支出")
        NumberText(value: monthTotal, font: .mtNumber(size: totalSize))
        if let text = phoneNote {
            // 一行放不下時金額整段換到下一行，字詞才不會從中間折開
            ViewThatFits(in: .horizontal) {
                note(text).lineLimit(1)
                note(text.replacingOccurrences(of: "（", with: "\n（"))
            }
        }
        if buckets.isEmpty {
            note("本月尚無支出紀錄")
        } else {
            categoryList
        }
    }

    private var categoryList: some View {
        var sum: Double = 0
        var largest: Double = 0
        for bucket in buckets {
            sum += bucket.amount
            largest = max(largest, bucket.amount)
        }
        return VStack(spacing: 12) {
            ForEach(buckets) { (bucket: HomeSpendBucket) in
                categoryRow(bucket, share: sum > 0 ? bucket.amount / sum : 0, ratio: largest > 0 ? bucket.amount / largest : 0)
            }
        }
        .padding(.top, 4)
    }

    /// 細橫條畫在深底上，要用亮色（Theme.tile 是放白字的深色塊底色，細條看不清）
    private static func categoryColor(_ index: Int) -> Color {
        let colors: [Color] = [Theme.accent, Theme.today, Theme.save, Theme.stale]
        return colors[min(max(index, 0), colors.count - 1)]
    }

    private func categoryRow(_ bucket: HomeSpendBucket, share: Double, ratio: Double) -> some View {
        let percent: String = Formats.percent(share * 100, amount: bucket.amount)
        let name: Text = Text(bucket.name)
            .font(.system(size: rowSize, weight: .semibold))
            .foregroundStyle(Theme.text)
        let amount: Text = Text(Formats.money(bucket.amount))
            .font(.mtNumber(size: rowAmountSize))
            .foregroundStyle(Theme.text)
        let pct: Text = Text(percent)
            .font(.system(size: captionSize, weight: .semibold))
            .foregroundStyle(Theme.text3)
        return VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    name.lineLimit(1)
                    Spacer(minLength: 0)
                    amount.lineLimit(1)
                    pct.monospacedDigit().lineLimit(1).frame(minWidth: 40, alignment: .trailing)
                }
                VStack(alignment: .leading, spacing: 2) {
                    name.fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        amount.lineLimit(1).minimumScaleFactor(0.5)
                        pct.monospacedDigit().lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            bar(ratio: ratio, color: HomeSpendSection.categoryColor(bucket.id))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bucket.name + " " + Formats.money(bucket.amount) + " 元，占 " + percent)
    }
}
