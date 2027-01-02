// 角色：支出頁（v6）。舊的「分類」「分析」兩頁合在這裡。
// 上面一個切換：「本月」一張合計卡（累計走勢，可選月份）＋一張分類占比卡（有明細的分類整列可點進分類明細）；
// 「近三個月」三根月份直條（點了看那個月）＋分類對比；「固定扣款」整頁是固定扣款清單（FixedChargesView）。
// 合計與分類都含電腦還沒配對的手機記帳（算法在 BudgetCalc.swift 的 MonthSpend）；圖在 SpendCharts.swift。
import SwiftUI

struct SpendView: View {
    let snapshot: Snapshot
    /// 手機上的記帳；還沒配對的會疊進各月合計
    let entries: [Entry]
    /// 交給分類明細頁跟著記帳與重讀即時更新；本頁標題列的小轉圈也看它
    @ObservedObject var store: FolderStore

    /// 0 本月／1 近三個月／2 固定扣款。由外層保管，事項頁才能直接帶到固定扣款
    @Binding var mode: Int
    /// 事項頁每帶過來一次就加一；變了就捲回最上面（只看 mode 不夠：原本就停在固定扣款時不會變）
    let jump: Int
    @State private var selectedMonth: String = ""
    /// 正在看哪個分類的明細；nil ＝ 沒有
    @State private var selected: CategorySelection? = nil
    /// 分類對比裡展開中的分類
    @State private var expanded: Set<String> = []

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 捲動後才墊狀態列底色：靜止時極光要透到狀態列後面
    @State private var isScrolled: Bool = false
    /// 分類列占比欄的寬度
    @ScaledMetric(relativeTo: .footnote) private var percentWidth: CGFloat = 40
    /// 分類列名稱欄至少要有的寬度（放得下「已對帳 99 筆」），不夠就整列改直排
    @ScaledMetric(relativeTo: .footnote) private var nameMinWidth: CGFloat = 92

    private var monthKeys: [String] {
        return MonthSpend.monthKeys(snapshot: snapshot, entries: entries)
    }

    /// 正在看的月份 "yyyy-MM"；還沒選或選的月份已經不在了，就是快照的本月
    private var activeKey: String {
        if monthKeys.contains(selectedMonth) { return selectedMonth }
        return snapshot.thisMonth?.month ?? monthKeys.last ?? ""
    }

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            // 固定扣款要滿版分層，用自己的捲動頁；另外兩個模式是卡片頁
            ZStack {
                if mode == 2 {
                    fixedPage(proxy: proxy)
                } else {
                    cardPage
                }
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
            // 標題自己畫（系統大標題上方留白太高），做法同首頁
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: mode) { (old: Int, new: Int) in
                // 固定扣款是另一個捲動頁，換過去時從頂端開始
                if old == 2 || new == 2 { isScrolled = false }
            }
            .navigationDestination(item: $selected) { (selection: CategorySelection) in
                CategoryDetailView(store: store, selection: selection)
            }
            .onAppear {
                if selectedMonth.isEmpty { selectedMonth = snapshot.thisMonth?.month ?? "" }
            }
            .onChange(of: jump) { (_: Int, _: Int) in
                selected = nil
                proxy.scrollTo(SpendView.topID, anchor: .top)
            }
        }
    }

    private var modePill: some View {
        SegmentedPill(titles: [monthTabTitle, "近三個月", "固定扣款"], selection: $mode, style: .solid, label: "範圍")
    }

    /// 第一段的字：看的是本月才寫「本月」，月份選單切到別的月份就寫那個月（要短，大字級才放得下）
    private var monthTabTitle: String {
        let key: String = activeKey
        guard let current = snapshot.thisMonth?.month, key != current,
              key.count >= 7, let number = Int(String(key.suffix(2))) else { return "本月" }
        // 去年同一個月號只寫「1 月」會被當成這個月，帶上年份
        if key.suffix(2) == current.suffix(2) { return String(key.prefix(4)) + "/" + String(key.suffix(2)) }
        return "\(number) 月"
    }

    private var pageHeader: some View {
        HStack(spacing: 8) {
            Text("支出")
                .specFont(.pageTitle)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if store.busy { ProgressView() }
        }
        .padding(.top, 36)
        .background {
            GeometryReader { (head: GeometryProxy) in
                Color.clear
                    .onChange(of: head.frame(in: .named(SpendView.scrollSpace)).minY < -4) { (_: Bool, scrolled: Bool) in
                        isScrolled = scrolled
                    }
            }
        }
    }

    private var cardPage: some View {
        ScrollView {
            VStack(spacing: Spec.cardGap) {
                pageHeader
                    .id(SpendView.topID)
                modePill
                if snapshot.reconcileFailed {
                    // 對帳未通過：跟首頁一致，不顯示任何支出金額
                    Text("對帳未通過・金額暫不顯示")
                        .foregroundStyle(Theme.text2)
                        .frame(minHeight: 44)
                        .mtCard()
                } else if mode == 0 {
                    monthCards
                } else {
                    threeMonthCards
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .background(alignment: .top) {
                AuroraBackground(fadeTop: true, waveOpacity: Spec.dimmedWaveOpacity)
                    .frame(height: 320)
            }
        }
        .coordinateSpace(.named(SpendView.scrollSpace))
    }

    private func fixedPage(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                pageHeader
                    .padding(.horizontal, 16)
                    .id(SpendView.topID)
                modePill
                    .padding(.horizontal, 16)
                    .padding(.top, Spec.cardGap)
                FixedChargesView(snapshot: snapshot, proxy: proxy)
            }
        }
        .coordinateSpace(.named(SpendView.scrollSpace))
    }

    private static let topID: String = "spendTop"
    private static let scrollSpace: String = "spendScroll"

    // MARK: - 本月

    @ViewBuilder
    private var monthCards: some View {
        let spend: MonthSpend = MonthSpend.make(snapshot: snapshot, entries: entries, month: activeKey)
        totalCard(spend)
        categoryCard(spend)
    }

    private func totalCard(_ spend: MonthSpend) -> some View {
        let previousKey: String = MonthSpend.previousKey(spend.month)
        var previous: MonthSpend? = nil
        if monthKeys.contains(previousKey) {
            previous = MonthSpend.make(snapshot: snapshot, entries: entries, month: previousKey)
        }
        let isCurrent: Bool = spend.month == snapshot.thisMonth?.month
        let currentName: String = isCurrent ? "本月" : shortMonth(spend.month)
        let previousName: String = isCurrent ? "上月" : shortMonth(previousKey)
        let currentPoints: [SpendCumulativePoint] = spend.points
        let previousPoints: [SpendCumulativePoint] = previous?.points ?? []
        let showsChart: Bool = !currentPoints.isEmpty && (currentPoints.count >= 2 || previousPoints.count >= 2)
        let axisEnd: Int = previousPoints.isEmpty ? spend.daysInMonth : max(spend.daysInMonth, previous?.daysInMonth ?? 0)
        var delta: Double? = nil
        if let previous = previous { delta = spend.delta(from: previous) }

        let deltaTitle: String = isCurrent ? "較上月同期" : "較 " + previousName + "同期"

        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    totalTitle.fixedSize()
                    Spacer(minLength: 0)
                    monthMenu.fixedSize()
                }
                VStack(alignment: .leading, spacing: 0) {
                    totalTitle
                    monthMenu
                }
            }
            totalRow(spend.total, deltaTitle: deltaTitle, delta: delta)
            if spend.phoneCount > 0 {
                let amount: String = "（" + Formats.signed(spend.phoneTotal) + "）"
                noteLines("含手機記帳 \(spend.phoneCount) 筆", amount)
            }
            if spend.missingCount > 0 {
                noteLines("金額待補 \(spend.missingCount) 筆，", "未計入合計")
            }
            if showsChart {
                SpendCumulativeChart(current: currentPoints, previous: previousPoints, lastDay: axisEnd, currentName: currentName, previousName: previousName)
                    .padding(.top, 4)
            }
        }
        .mtCard()
    }

    /// 合計與較上期同一行；放不下時整句換到下一行
    @ViewBuilder
    private func totalRow(_ total: Double, deltaTitle: String, delta: Double?) -> some View {
        if let value = delta {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    totalNumber(total).fixedSize()
                    Spacer(minLength: 0)
                    deltaPill(deltaTitle, value: value).fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    totalNumber(total)
                    deltaPill(deltaTitle, value: value)
                }
            }
        } else {
            totalNumber(total)
        }
    }

    private func totalNumber(_ total: Double) -> some View {
        Text(Formats.signed(total))
            .specFont(.amount)
            .foregroundStyle(Theme.text)
            .contentTransition(reduceMotion ? ContentTransition.identity : ContentTransition.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityLabel("支出合計 " + Formats.money(total) + " 元")
    }

    private var totalTitle: some View {
        // 朗讀併在下面的大數字上
        Text("支出合計")
            .font(.body.weight(.bold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    private var monthMenu: some View {
        let selection: Binding<String> = Binding<String>(
            get: { activeKey },
            set: { (key: String) in selectedMonth = key }
        )
        return Menu {
            Picker("月份", selection: selection) {
                ForEach(Array(monthKeys.reversed()), id: \.self) { (key: String) in
                    Text(monthLabel(key)).tag(key)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(monthLabel(activeKey))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("月份")
        .accessibilityValue(monthLabel(activeKey))
    }

    /// 一行放不下時在指定處換行，詞與金額才不會從中間折開
    private func noteLines(_ first: String, _ second: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(first + second).lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                Text(first)
                Text(second)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold).monospacedDigit())
        .foregroundStyle(Theme.text2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(first + second)
    }

    /// 中性色：花得多或少不加評價
    private func deltaPill(_ title: String, value: Double) -> some View {
        var figure: String = "±0"
        if value.rounded() > 0 { figure = "+" + Formats.money(value) }
        if value.rounded() < 0 { figure = "−" + Formats.money(-value) }
        return ViewThatFits(in: .horizontal) {
            Text(title + " " + figure).lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                Text(figure).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .font(.footnote.weight(.semibold).monospacedDigit())
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .background(Theme.frame, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + " " + figure + " 元")
    }

    private func categoryCard(_ spend: MonthSpend) -> some View {
        let items: [MonthCategorySpend] = spend.categories.filter { (c: MonthCategorySpend) -> Bool in
            c.amount > 0 || c.phoneAmount != 0
        }
        let positive: [MonthCategorySpend] = items.filter { (c: MonthCategorySpend) -> Bool in c.amount > 0 }
        let block: Snapshot.MonthBlock? = snapshot.months.first(where: { (m: Snapshot.MonthBlock) -> Bool in m.month == spend.month })
        var noDetail: Bool = false
        if let block = block {
            noDetail = block.daily.allSatisfy { (day: Snapshot.DaySpending) -> Bool in day.items.isEmpty }
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                cardTitle("分類占比")
                Spacer(minLength: 0)
                if !items.isEmpty {
                    Text("\(items.count) 類")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                }
            }
            if items.isEmpty {
                Text("尚無支出紀錄")
                    .foregroundStyle(Theme.text2)
                    .frame(minHeight: 44)
            } else {
                SpendShareBar(items: positive)
                VStack(spacing: 0) {
                    ForEach(items) { (item: MonthCategorySpend) in
                        if item.id != items.first?.id {
                            separator
                        }
                        categoryEntry(item, month: spend.month)
                    }
                }
                if noDetail {
                    Text("僅提供近三個月明細")
                        .font(.footnote)
                        .foregroundStyle(Theme.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .mtCard()
    }

    private var separator: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(.body.weight(.bold))
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
    }

    /// 有明細（或手機記帳）的分類整列是按鈕；沒有的只是一列資料
    @ViewBuilder
    private func categoryEntry(_ item: MonthCategorySpend, month: String) -> some View {
        let detail: CategoryDetail = CategoryDetail.make(snapshot: snapshot, entries: entries, month: month, category: item.name, names: store.merchantNames)
        if detail.hasAny {
            Button(action: { selected = CategorySelection(month: month, category: item.name) }) {
                categoryRow(item, detail: detail)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityHint("開啟明細")
        } else {
            categoryRow(item, detail: nil)
                .accessibilityElement(children: .combine)
        }
    }

    private func categoryRow(_ item: MonthCategorySpend, detail: CategoryDetail?) -> some View {
        return Group {
            if typeSize >= .xxLarge {
                // 大字級橫排放不下：金額與占比改到分類名下面
                categoryLayout(item, detail: detail, stacked: true)
            } else {
                ViewThatFits(in: .horizontal) {
                    categoryLayout(item, detail: detail, stacked: false)
                    categoryLayout(item, detail: detail, stacked: true)
                }
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 52)
    }

    private func categoryLayout(_ item: MonthCategorySpend, detail: CategoryDetail?, stacked: Bool) -> some View {
        let parts: [String] = detail?.countParts ?? []
        var percent: String = ""
        if let pct = item.pct, item.amount > 0 { percent = Formats.percent(pct, amount: item.amount) }
        let minName: CGFloat? = stacked ? nil : nameMinWidth

        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(SpendPalette.category(item.name))
                .frame(width: 4, height: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                categoryName(item)
                if !parts.isEmpty {
                    DotSeparatedLines(parts: parts, font: .footnote.weight(.semibold).monospacedDigit(), color: Theme.text3)
                }
                if stacked {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        categoryAmount(item.amount)
                        percentText(percent)
                    }
                }
            }
            .frame(minWidth: minName, idealWidth: minName, maxWidth: .infinity, alignment: .leading)
            if !stacked {
                categoryAmount(item.amount)
                    .fixedSize()
                    .layoutPriority(1)
                // 占比欄固定寬度，各列的金額與占比才會對齊
                percentText(percent)
                    .frame(width: percentWidth, alignment: .trailing)
            }
            // 不能點的列留著同樣寬度，金額才對齊
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.accent)
                .opacity(detail == nil ? 0 : 1)
                .accessibilityHidden(true)
        }
    }

    private func percentText(_ text: String) -> some View {
        Text(text)
            .monospacedDigit()
            .specFont(.note)
            .foregroundStyle(Theme.text3)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func categoryName(_ item: MonthCategorySpend) -> some View {
        let name = Text(item.name)
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                name.fixedSize()
                if item.necessary { necessaryTag }
            }
            VStack(alignment: .leading, spacing: 2) {
                name
                if item.necessary { necessaryTag }
            }
        }
    }

    private var necessaryTag: some View {
        Text("必要")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 1)
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            .fixedSize()
    }

    private func categoryAmount(_ value: Double) -> some View {
        Text(Formats.signed(value))
            .specFont(.rowAmount)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    // MARK: - 近三個月

    /// 近三個月裡的一個月
    private struct ThreeMonth: Identifiable {
        let id: String
        /// 快照合計加上手機記帳
        let total: Double
        let settled: Bool
        let spend: MonthSpend
        let color: Color
    }

    /// 分類對比的一類，amounts 由舊到新
    private struct CompareItem: Identifiable {
        let id: String
        let amounts: [Double]
    }

    /// 有 recent3 用電腦端的三個月；舊快照用 months 最後三個月
    private var threeMonths: [ThreeMonth] {
        var source: [(key: String, spending: Double, settled: Bool)] = []
        if let r3 = snapshot.recent3, !r3.months.isEmpty {
            source = r3.months.map { (m: Snapshot.Recent3Month) -> (key: String, spending: Double, settled: Bool) in
                (key: m.month, spending: m.spending, settled: m.settled)
            }
        } else {
            source = snapshot.months.suffix(3).map { (m: Snapshot.MonthBlock) -> (key: String, spending: Double, settled: Bool) in
                (key: m.month, spending: m.spending, settled: m.settled)
            }
        }
        // 三階藍色：越新的月份對比越高
        let shades: [Color] = [Theme.bar1, Theme.bar2, Theme.bar3]
        var list: [ThreeMonth] = []
        for (index, item) in source.enumerated() {
            let spend: MonthSpend = MonthSpend.make(snapshot: snapshot, entries: entries, month: item.key)
            let shade: Int = min(max(index + shades.count - source.count, 0), shades.count - 1)
            list.append(ThreeMonth(id: item.key, total: item.spending + spend.phoneTotal, settled: item.settled, spend: spend, color: shades[shade]))
        }
        return list
    }

    /// 電腦端排好的前六類（各月疊上手機記帳），再補上只有手機記帳才有的分類
    private func compareItems(_ months: [ThreeMonth]) -> [CompareItem] {
        guard let r3 = snapshot.recent3, !r3.rows.isEmpty, !r3.months.isEmpty else { return [] }
        var order: [String] = []
        var base: [String: [Double]] = [:]
        for row in r3.rows.prefix(6) {
            let name: String = Formats.category(row.name)
            if base[name] == nil {
                order.append(name)
                base[name] = Array(repeating: 0, count: months.count)
            }
            for index in months.indices where index < row.amounts.count {
                base[name]?[index] += row.amounts[index]
            }
        }
        var items: [CompareItem] = order.map { (name: String) -> CompareItem in
            let amounts: [Double] = months.indices.map { (index: Int) -> Double in
                (base[name]?[index] ?? 0) + months[index].spend.phoneAmount(of: name)
            }
            return CompareItem(id: name, amounts: amounts)
        }
        var seen: Set<String> = Set(order)
        for month in months {
            for category in month.spend.categories where category.phoneAmount != 0 && !seen.contains(category.name) {
                seen.insert(category.name)
                let amounts: [Double] = months.map { (m: ThreeMonth) -> Double in m.spend.amount(of: category.name) }
                items.append(CompareItem(id: category.name, amounts: amounts))
            }
        }
        return items
    }

    @ViewBuilder
    private var threeMonthCards: some View {
        let months: [ThreeMonth] = threeMonths
        let items: [CompareItem] = compareItems(months)
        VStack(alignment: .leading, spacing: 8) {
            cardTitle("每月支出")
            if months.isEmpty {
                Text("尚無資料").foregroundStyle(Theme.text2)
            } else {
                SpendMonthColumns(columns: columns(months)) { (key: String) in
                    selectedMonth = key
                    mode = 0
                }
            }
        }
        .mtCard()

        if !items.isEmpty {
            compareCard(items, months: months)
        }
    }

    private func columns(_ months: [ThreeMonth]) -> [SpendMonthColumn] {
        return months.map { (m: ThreeMonth) -> SpendMonthColumn in
            var note: String? = nil
            if !m.settled, let day = m.spend.cutoffDay, let number = Int(String(m.id.suffix(2))) {
                note = "截至 \(number)/\(day)"
            }
            return SpendMonthColumn(id: m.id, label: shortMonth(m.id), spokenLabel: monthLabel(m.id), amount: m.total, note: note, color: m.color)
        }
    }

    private func compareCard(_ items: [CompareItem], months: [ThreeMonth]) -> some View {
        var peak: Double = 1
        for item in items {
            peak = max(peak, item.amounts.max() ?? 0)
        }
        return VStack(alignment: .leading, spacing: 8) {
            // 標題與月份圖例同一行；放不下圖例換到下一行
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    cardTitle("分類對比").fixedSize()
                    Spacer(minLength: 0)
                    HStack(spacing: 8) { compareLegend(months) }
                        .fixedSize()
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    cardTitle("分類對比")
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { compareLegend(months) }
                        VStack(alignment: .leading, spacing: 4) { compareLegend(months) }
                    }
                    .accessibilityHidden(true)
                }
            }
            VStack(spacing: 0) {
                ForEach(items) { (item: CompareItem) in
                    if item.id != items.first?.id {
                        separator
                    }
                    compareRow(item, months: months, peak: peak)
                }
            }
        }
        .mtCard()
    }

    private func compareLegend(_ months: [ThreeMonth]) -> some View {
        ForEach(months) { (m: ThreeMonth) in
            HStack(spacing: 4) {
                Capsule().fill(m.color).frame(width: 12, height: 4)
                Text(shortMonth(m.id))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
            }
        }
    }

    private func compareRow(_ item: CompareItem, months: [ThreeMonth], peak: Double) -> some View {
        let isExpanded: Bool = expanded.contains(item.id)
        var cells: [SpendCompareCell] = []
        var lackingMonths: [String] = []
        for (index, month) in months.enumerated() where index < item.amounts.count {
            var canOpen: Bool = false
            // 收合時看不到格子，不必逐月翻明細
            if isExpanded {
                let detail: CategoryDetail = CategoryDetail.make(snapshot: snapshot, entries: entries, month: month.id, category: item.id, names: store.merchantNames)
                canOpen = detail.hasAny
                if !detail.hasAny && !detail.monthHasItems { lackingMonths.append(shortMonth(month.id)) }
            }
            cells.append(SpendCompareCell(id: month.id, label: shortMonth(month.id), spokenLabel: monthLabel(month.id), amount: item.amounts[index], color: month.color, canOpen: canOpen))
        }
        return SpendCompareRow(
            name: item.id,
            cells: cells,
            peak: peak,
            isExpanded: isExpanded,
            lackingMonths: lackingMonths,
            toggle: {
                withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { toggleExpanded(item.id) }
            },
            open: { (month: String) in selected = CategorySelection(month: month, category: item.id) }
        )
    }

    private func toggleExpanded(_ name: String) {
        if expanded.contains(name) {
            expanded.remove(name)
        } else {
            expanded.insert(name)
        }
    }

    // MARK: - 月份名稱

    private func monthLabel(_ key: String) -> String {
        guard key.count >= 7, let n = Int(String(key.suffix(2))) else { return key }
        let year: String = String(key.prefix(4))
        let current: String = String((snapshot.currentMonth ?? snapshot.months.last?.month ?? "").prefix(4))
        return year == current ? "\(n) 月" : "\(year) 年 \(n) 月"
    }

    /// 只寫月份：直條、圖例這種窄位置用（相鄰的三個月不會混淆）
    private func shortMonth(_ key: String) -> String {
        guard key.count >= 7, let n = Int(String(key.suffix(2))) else { return key }
        return "\(n) 月"
    }
}
