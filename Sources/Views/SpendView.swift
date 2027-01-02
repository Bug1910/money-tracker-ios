// 角色：支出頁（v6）。舊的「分類」「分析」兩頁合在這裡。
// 上面一個切換：「本月」看各分類由大到小的長條（可選月份，有明細的分類整列可點進分類明細）；「近三個月」看各分類並排（快照有 recent3 就用，沒有就看三個月合計）；「固定扣款」整頁是固定扣款清單（FixedChargesView）。
import SwiftUI
import Charts

struct SpendView: View {
    let snapshot: Snapshot
    /// 手機上的記帳，只用來標示「支出合計」沒算進去的部分
    let entries: [Entry]
    /// 只交給分類明細頁：它要跟著記帳與重讀即時更新
    let store: FolderStore

    /// 0 本月／1 近三個月／2 固定扣款。由外層保管，事項頁才能直接帶到固定扣款
    @Binding var mode: Int
    /// 事項頁每帶過來一次就加一；變了就捲回最上面（只看 mode 不夠：原本就停在固定扣款時不會變）
    let jump: Int
    @State private var selectedMonth: String = ""
    /// 正在看哪個分類的明細；nil ＝ 沒有
    @State private var selected: CategorySelection? = nil

    private var monthKeys: [String] {
        snapshot.months.map { (m: Snapshot.MonthBlock) -> String in m.month }.reversed()
    }

    private var activeMonth: Snapshot.MonthBlock? {
        if let found = snapshot.months.first(where: { (m: Snapshot.MonthBlock) -> Bool in m.month == selectedMonth }) {
            return found
        }
        return snapshot.thisMonth
    }

    private var sortedCategories: [Snapshot.CategoryAmount] {
        guard let month = activeMonth else { return [] }
        return month.categories
            .filter { (c: Snapshot.CategoryAmount) -> Bool in c.amount > 0 }
            .sorted { (a: Snapshot.CategoryAmount, b: Snapshot.CategoryAmount) -> Bool in a.amount > b.amount }
    }

    var body: some View {
        ScrollViewReader { (proxy: ScrollViewProxy) in
            // 固定扣款要滿版分層，用自己的捲動頁；另外兩個模式維持原本的清單
            ZStack {
                if mode == 2 {
                    fixedPage(proxy: proxy)
                } else {
                    list
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .modifier(SolidNavigationBar())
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
        guard let key = activeMonth?.month, let current = snapshot.thisMonth?.month, key != current,
              key.count >= 7, let number = Int(String(key.suffix(2))) else { return "本月" }
        // 去年同一個月號只寫「1 月」會被當成這個月，帶上年份
        if key.suffix(2) == current.suffix(2) { return String(key.prefix(4)) + "/" + String(key.suffix(2)) }
        return "\(number) 月"
    }

    private var list: some View {
        List {
            Section {
                modePill
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    .id(SpendView.topID)
            }

            if snapshot.reconcileFailed {
                reconcileNotice
            } else if mode == 0 {
                monthSections
            } else {
                threeMonthSections
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func fixedPage(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                modePill
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                    .id(SpendView.topID)
                FixedChargesView(snapshot: snapshot, proxy: proxy)
            }
        }
    }

    private static let topID: String = "spendTop"

    /// 對帳未通過：跟首頁一致，不顯示任何支出金額
    private var reconcileNotice: some View {
        Section {
            Text("對帳未通過・金額暫不顯示")
                .foregroundStyle(Theme.text2)
                .frame(minHeight: 44)
        }
        .listRowBackground(Theme.card)
    }

    // MARK: - 本月

    @ViewBuilder
    private var monthSections: some View {
        Section {
            Picker("月份", selection: $selectedMonth) {
                ForEach(monthKeys, id: \.self) { (key: String) in
                    Text(monthLabel(key)).tag(key)
                }
            }
            .pickerStyle(.menu)
            .frame(minHeight: 44)
            if let month = activeMonth {
                VStack(alignment: .leading, spacing: 4) {
                    // 一行放不下（320 寬配大字級）就改兩行，金額才不會從數字中間斷開
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("支出合計").foregroundStyle(Theme.text).fixedSize()
                            Spacer()
                            spendingTotal(month.spending).fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("支出合計").foregroundStyle(Theme.text)
                            HStack {
                                Spacer(minLength: 0)
                                spendingTotal(month.spending)
                            }
                        }
                    }
                    if month.month == snapshot.thisMonth?.month,
                       let note = UnsyncedEntries.excludedNote(snapshot: snapshot, entries: entries, month: month.month) {
                        // 一行放不下時金額整段換到下一行，字詞才不會從中間折開
                        ViewThatFits(in: .horizontal) {
                            Text(note).lineLimit(1)
                            Text(note.replacingOccurrences(of: "（", with: "\n（"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.text2)
                    }
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
        }
        .listRowBackground(Theme.card)

        Section {
            if sortedCategories.isEmpty {
                Text("尚無支出紀錄").foregroundStyle(Theme.text2)
            } else {
                let total: Double = activeMonth?.spending ?? 0
                ForEach(sortedCategories) { (item: Snapshot.CategoryAmount) in
                    categoryEntry(item, total: total)
                }
            }
        } header: {
            Text("各項支出")
        } footer: {
            if let month = activeMonth, !sortedCategories.isEmpty,
               month.daily.allSatisfy({ (day: Snapshot.DaySpending) -> Bool in day.items.isEmpty }) {
                Text("僅提供近三個月明細")
            }
        }
        .listRowBackground(Theme.card)
    }

    /// 有明細（或手機記帳）的分類整列是按鈕；沒有的只是一列資料
    @ViewBuilder
    private func categoryEntry(_ item: Snapshot.CategoryAmount, total: Double) -> some View {
        let monthKey: String = activeMonth?.month ?? ""
        let detail: CategoryDetail = CategoryDetail.make(snapshot: snapshot, entries: entries, month: monthKey, category: item.name, names: store.merchantNames)
        if detail.hasAny {
            Button(action: { selected = CategorySelection(month: monthKey, category: Formats.category(item.name)) }) {
                categoryRow(item, total: total, detail: detail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityHint("開啟明細")
        } else {
            categoryRow(item, total: total, detail: nil)
                .accessibilityElement(children: .combine)
        }
    }

    private func categoryRow(_ item: Snapshot.CategoryAmount, total: Double, detail: CategoryDetail?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // 大字級配七位數金額時一行放不下，改成兩行，金額才不會從數字中間斷開
            ViewThatFits(in: .horizontal) {
                HStack {
                    categoryName(item)
                    Spacer()
                    // 不固定寬度的話，短金額也會被縮小
                    categoryFigures(item).fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    categoryName(item)
                    HStack {
                        Spacer(minLength: 0)
                        categoryFigures(item)
                    }
                }
            }
            AnimatedBar(ratio: share(item, total: total), color: Theme.accent.opacity(item.necessary ? 0.55 : 1))
            if let detail = detail {
                HStack(spacing: 8) {
                    // 吃掉「明細」以外的整個寬度，整句放得下就不換行
                    DotSeparatedLines(parts: detail.countParts, font: .footnote.weight(.semibold).monospacedDigit(), color: Theme.text2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 4) {
                        Text("明細")
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .fixedSize()
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func spendingTotal(_ value: Double) -> some View {
        Text(Formats.money(value))
            .font(.title3.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func categoryName(_ item: Snapshot.CategoryAmount) -> some View {
        HStack {
            Text(Formats.category(item.name)).foregroundStyle(Theme.text)
            if item.necessary {
                Text("必要").font(.caption2.weight(.semibold)).foregroundStyle(Theme.text2)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            }
        }
        .lineLimit(1)
    }

    private func categoryFigures(_ item: Snapshot.CategoryAmount) -> some View {
        HStack {
            Text(Formats.money(item.amount)).monospacedDigit().foregroundStyle(Theme.text)
                .minimumScaleFactor(0.6)
            if let pct = item.pct {
                Text(Formats.percent(pct, amount: item.amount))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text2)
                    .frame(minWidth: 40, alignment: .trailing)
            }
        }
        .lineLimit(1)
    }

    /// 長條寬度＝該類占比；快照沒給占比就用 金額÷支出合計
    private func share(_ item: Snapshot.CategoryAmount, total: Double) -> Double {
        if let pct = item.pct { return max(pct / 100, 0.001) }
        return total > 0 ? item.amount / total : 0
    }

    // MARK: - 近三個月

    struct BarPoint: Identifiable {
        let id: String
        let name: String
        let month: String
        let amount: Double
    }

    private func monthLabel(_ key: String) -> String {
        guard key.count >= 7, let n = Int(String(key.suffix(2))) else { return key }
        let year: String = String(key.prefix(4))
        let current: String = String((snapshot.currentMonth ?? snapshot.months.last?.month ?? "").prefix(4))
        return year == current ? "\(n) 月" : "\(year) 年 \(n) 月"
    }

    @ViewBuilder
    private var threeMonthSections: some View {
        if let r3 = snapshot.recent3, !r3.rows.isEmpty, !r3.months.isEmpty {
            let labels: [String] = r3.months.map { (m: Snapshot.Recent3Month) -> String in monthLabel(m.month) }
            let rows: [Snapshot.Recent3Row] = Array(r3.rows.prefix(6))
            let points: [BarPoint] = barPoints(rows: rows, labels: labels)
            Section("每月支出") {
                ForEach(r3.months) { (m: Snapshot.Recent3Month) in
                    HStack {
                        Text(monthLabel(m.month)).foregroundStyle(Theme.text)
                        if !m.settled {
                            Text("統計中").font(.footnote).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Text(Formats.money(m.spending)).monospacedDigit().foregroundStyle(Theme.text)
                    }
                    .frame(minHeight: 36)
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowBackground(Theme.card)

            Section("主要分類") {
                Chart(points) { (p: BarPoint) in
                    BarMark(
                        x: .value("金額", p.amount),
                        y: .value("分類", p.name)
                    )
                    .position(by: .value("月份", p.month))
                    .foregroundStyle(by: .value("月份", p.month))
                    .cornerRadius(3)
                }
                .chartForegroundStyleScale(domain: labels, range: threeMonthColors(count: labels.count))
                .chartLegend(position: .top, alignment: .leading)
                .frame(height: CGFloat(rows.count) * 64 + 40)
                .padding(.vertical, 6)
                .accessibilityHidden(true)

                ForEach(rows) { (row: Snapshot.Recent3Row) in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Formats.category(row.name)).foregroundStyle(Theme.text)
                        Text(zip(labels, row.amounts).map { (pair: (String, Double)) -> String in
                            pair.0 + " " + Formats.money(pair.1)
                        }.joined(separator: "　"))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.text2)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowBackground(Theme.card)
        } else {
            let recent: [Snapshot.MonthBlock] = Array(snapshot.months.suffix(3))
            Section("每月支出") {
                if recent.isEmpty {
                    Text("尚無資料").foregroundStyle(Theme.text2)
                } else {
                    Chart(recent) { (m: Snapshot.MonthBlock) in
                        BarMark(
                            x: .value("月份", monthLabel(m.month)),
                            y: .value("支出", m.spending)
                        )
                        .foregroundStyle(Theme.accent)
                        .cornerRadius(4)
                    }
                    .frame(height: 180)
                    .padding(.vertical, 6)
                    .accessibilityHidden(true)
                    ForEach(recent.reversed()) { (m: Snapshot.MonthBlock) in
                        HStack {
                            Text(monthLabel(m.month)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(Formats.money(m.spending)).monospacedDigit().foregroundStyle(Theme.text)
                        }
                        .frame(minHeight: 36)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
    }

    private func barPoints(rows: [Snapshot.Recent3Row], labels: [String]) -> [BarPoint] {
        var list: [BarPoint] = []
        for row in rows {
            for (i, label) in labels.enumerated() {
                let amount: Double = i < row.amounts.count ? max(row.amounts[i], 0) : 0
                list.append(BarPoint(id: row.name + "|" + label, name: Formats.category(row.name), month: label, amount: amount))
            }
        }
        return list
    }

    /// 三階藍色：越新的月份對比越高
    private func threeMonthColors(count: Int) -> [Color] {
        let all: [Color] = [Theme.bar1, Theme.bar2, Theme.bar3]
        return Array(all.suffix(max(count, 1)))
    }
}
