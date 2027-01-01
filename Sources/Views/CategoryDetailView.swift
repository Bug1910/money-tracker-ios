// 角色：分類明細頁（支出頁「本月」點某一類進來）。上面是月份、分類金額與筆數；
// 有手機記帳就先列（剛記的那筆一進來就看得到，但不加進上方金額），下面是依日期新到舊的帳本明細。
import SwiftUI

struct CategoryDetailView: View {
    /// 直接看資料來源：停在這頁時重新讀取或記帳，內容會跟著更新
    @ObservedObject var store: FolderStore
    let selection: CategorySelection

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var dateBoxSize: CGFloat = 46

    var body: some View {
        ScrollView {
            if let snapshot = store.snapshot {
                if snapshot.reconcileFailed {
                    Text("對帳未通過・金額暫不顯示")
                        .foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, minHeight: 88)
                        .padding(.horizontal, 16)
                } else {
                    content(CategoryDetail.make(snapshot: snapshot, entries: store.visibleEntries, month: selection.month, category: selection.category))
                }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(selection.category)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(SolidNavigationBar())
        // App 用自畫的底部列，推進來的頁也要把系統分頁列藏起來
        .toolbar(.hidden, for: .tabBar)
    }

    private func content(_ detail: CategoryDetail) -> some View {
        VStack(spacing: 14) {
            header(detail)
            if !detail.phone.isEmpty {
                phoneSection(detail.phone)
            }
            if !detail.rows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    // 上面有手機記帳時才需要分得出哪一區是帳本
                    if !detail.phone.isEmpty {
                        sectionTitle("已對帳明細")
                    }
                    card(detail.rows) { (row: CategoryDetailRow) in
                        bankRow(row)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }

    private func header(_ detail: CategoryDetail) -> some View {
        VStack(spacing: 2) {
            Text(monthLabel)
                .font(.subheadline)
                .foregroundStyle(Theme.text2)
            Text(Formats.money(detail.categoryAmount))
                .font(.mtNumber(size: totalSize, weight: .heavy))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            // 沒有明細時不寫「0 筆」，看起來會像資料不見
            if !detail.rows.isEmpty {
                Text("\(detail.rows.count) 筆")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.text)
            }
            if detail.awaitingCount > 0 {
                Text("另有 \(detail.awaitingCount) 筆待對帳")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
            }
            if detail.isPartial {
                Text(detail.monthHasItems ? "部分明細未提供" : "僅提供近三個月明細")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.text2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// "2026-12" 變「2026 年 12 月」
    private var monthLabel: String {
        let key: String = selection.month
        guard key.count >= 7, let number = Int(String(key.suffix(2))) else { return key }
        return String(key.prefix(4)) + " 年 \(number) 月"
    }

    // MARK: - 手機記帳

    private func phoneSection(_ list: [Entry]) -> some View {
        let hasPending: Bool = list.contains { (e: Entry) -> Bool in store.isPending(e) }
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                sectionTitle("手機記帳")
                Text("待對帳，未列入上方金額")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            card(list) { (entry: Entry) in
                phoneRow(entry)
            }
            if hasPending {
                Text("待同步：暫存於本機，將自動同步")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func phoneRow(_ entry: Entry) -> some View {
        var title: String = entry.merchant
        if title.isEmpty { title = entry.note }
        if title.isEmpty { title = "記帳" }
        var parts: [String] = []
        if let method = entry.methodLabel { parts.append(method) }
        // 地點、卡片、金額待補、退款
        if let text = entry.detailLine { parts.append(text) }
        if store.isPending(entry) { parts.append("待同步") }
        return row(date: entry.date, title: title, detail: parts.joined(separator: "・"), amount: entry.amount)
    }

    // MARK: - 帳本明細

    private func bankRow(_ item: CategoryDetailRow) -> some View {
        var parts: [String] = []
        // 時間放在副標開頭，沒有時間的列就不會空出一欄
        if let time = item.time { parts.append(time) }
        if let account = item.account { parts.append(account) }
        if let place = item.place { parts.append(place) }
        if item.isFixed { parts.append("固定支出") }
        if item.amount < 0 { parts.append("退款") }
        return row(date: item.date, title: item.title, detail: parts.joined(separator: "・"), amount: item.amount)
    }

    // MARK: - 共用

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }

    /// 一張卡裝整串列，列與列之間一條細線
    private func card<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { (item: Item) in
                if item.id != items.first?.id {
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                row(item)
                    .padding(.vertical, 8)
            }
        }
        .mtCard(vertical: 4)
    }

    private func row(date: String, title: String, detail: String, amount: Double) -> some View {
        Group {
            if typeSize >= .xxLarge {
                // 大字級橫排放不下：金額改到文字下面
                HStack(alignment: .top, spacing: 12) {
                    dateBox(date)
                    VStack(alignment: .leading, spacing: 4) {
                        labels(title: title, detail: detail)
                        amountText(amount)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(spacing: 12) {
                    dateBox(date)
                    labels(title: title, detail: detail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    amountText(amount)
                        .layoutPriority(1)
                }
            }
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(date: date, title: title, detail: detail, amount: amount))
    }

    private func labels(title: String, detail: String) -> some View {
        // 輔助使用字級的中文名稱可以換一行；英文維持一行，才不會從字中間斷開
        let wraps: Bool = typeSize.isAccessibilitySize && !title.allSatisfy { (c: Character) -> Bool in c.isASCII }
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(wraps ? 2 : 1)
                .minimumScaleFactor(0.8)
                .truncationMode(.tail)
            if !detail.isEmpty {
                Text(detail)
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func amountText(_ value: Double) -> some View {
        Text(Formats.money(value))
            .font(.body.weight(.bold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    /// 左側日期方塊：上面幾號、下面週幾
    private func dateBox(_ key: String) -> some View {
        var day: String = "—"
        var weekday: String = ""
        if let value = SpendDates.date(key) {
            let names: [String] = ["週日", "週一", "週二", "週三", "週四", "週五", "週六"]
            let parts: DateComponents = Calendar(identifier: .gregorian).dateComponents([.day, .weekday], from: value)
            day = String(parts.day ?? 0)
            weekday = names[min(max((parts.weekday ?? 1) - 1, 0), 6)]
        }
        return VStack(spacing: 0) {
            Text(day)
                .font(.body.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.text)
            if !weekday.isEmpty {
                Text(weekday)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.text)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        // 大字級時方塊跟著放大，但設上限，才留得住店名的寬度
        .frame(width: min(dateBoxSize, 64))
        .frame(minHeight: 44)
        .padding(.vertical, 2)
        .background(Theme.side, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func spoken(date: String, title: String, detail: String, amount: Double) -> String {
        var text: String = SpendDates.date(date).map { (d: Date) -> String in SpendDates.long(d) } ?? date
        text += "，" + title
        if !detail.isEmpty { text += "，" + detail }
        return text + "，" + Formats.money(amount) + " 元"
    }
}
