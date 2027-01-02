// 角色：分類明細頁（支出頁「本月」點某一類進來）。上面是月份、分類金額與筆數；
// 有手機記帳就先列（剛記的那筆一進來就看得到，金額也算進上方合計），下面是依日期新到舊的帳本明細。
import SwiftUI

struct CategoryDetailView: View {
    /// 直接看資料來源：停在這頁時重新讀取或記帳，內容會跟著更新
    @ObservedObject var store: FolderStore
    let selection: CategorySelection

    /// 正在命名的那一家
    @State private var naming: MerchantNameTarget? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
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
                    content(CategoryDetail.make(snapshot: snapshot, entries: store.visibleEntries, month: selection.month, category: selection.category, names: store.merchantNames))
                }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(selection.category)
        .navigationBarTitleDisplayMode(.inline)
        // 支出頁自己畫標題、藏了導覽列；這頁要有返回鍵
        .toolbar(.visible, for: .navigationBar)
        .modifier(SolidNavigationBar())
        // App 用自畫的底部列，推進來的頁也要把系統分頁列藏起來
        .toolbar(.hidden, for: .tabBar)
        .onReceive(LaunchRouter.shared.closePanels) { (_: Void) in naming = nil }
        .sheet(item: $naming) { (target: MerchantNameTarget) in
            MerchantNameSheet(store: store, target: target, sameCount: store.snapshot?.itemCount(raw: target.raw) ?? 0)
        }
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
            Text(detail.totalAmount.map { (value: Double) -> String in Formats.signed(value) } ?? "—")
                .specFont(.amount)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            // 沒有明細時不寫「0 筆」，看起來會像資料不見
            if !detail.rows.isEmpty {
                // 下面還有待對帳那一行時，要講清楚這個筆數是哪一種
                Text(detail.awaitingCount > 0 ? "已對帳 \(detail.rows.count) 筆" : "\(detail.rows.count) 筆")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.text)
            }
            if detail.awaitingCount > 0 {
                Text("待對帳 \(detail.awaitingCount) 筆")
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
        let missing: Int = list.filter { (e: Entry) -> Bool in e.isAmountMissing }.count
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                sectionTitle("手機記帳")
                if missing < list.count {
                    sectionNote("已計入上方合計")
                }
                if missing > 0 {
                    sectionNote("金額待補 \(missing) 筆，未計入合計")
                }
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
        let title: String = entry.title
        // 這一區只列還沒對帳的筆
        let head: [String] = entry.headParts(when: RecentEntries.clock(entry.createdAt), isMatched: false, isPending: store.isPending(entry), showsSaved: false)
        let tail: [String] = entry.tailParts
        let spokenDetail: String = (head + tail).joined(separator: "・")
        // 對齊方式跟帳本明細的列一樣：大字級靠上
        return HStack(alignment: typeSize >= .xxLarge ? .top : .center, spacing: 12) {
            dateBox(entry.date)
            PhoneEntryLines(
                title: title,
                head: head,
                tail: tail,
                titleFont: .body.weight(.semibold),
                detailFont: .footnote.weight(.semibold).monospacedDigit(),
                detailColor: Theme.text2,
                stacked: typeSize >= .xxLarge,
                amount: amountText(entry.amount, missing: entry.isAmountMissing)
            )
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(date: entry.date, title: title, detail: spokenDetail, amount: entry.amount, missing: entry.isAmountMissing))
    }

    // MARK: - 帳本明細

    /// 副標的各段（拆出來是因為 ViewBuilder 裡不能寫一般敘述）
    private func bankDetail(_ item: CategoryDetailRow) -> [String] {
        var parts: [String] = []
        // 時間放在副標開頭，沒有時間的列就不會空出一欄
        if let time = item.time { parts.append(time) }
        if let account = item.account { parts.append(account) }
        if let place = item.place { parts.append(place) }
        if item.isFixed { parts.append("固定支出") }
        if item.amount < 0 { parts.append("退款") }
        return parts
    }

    @ViewBuilder
    private func bankRow(_ item: CategoryDetailRow) -> some View {
        let parts: [String] = bankDetail(item)
        let detail: String = parts.joined(separator: "・")
        if item.canName, let raw = item.titleRaw {
            Button(action: { naming = MerchantNameTarget(raw: raw) }) {
                row(date: item.date, title: item.title, parts: parts, amount: item.amount, mark: item.isNamed ? .named : .unnamed)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityLabel(spoken(date: item.date, title: item.title, detail: detail, amount: item.amount) + (item.isNamed ? "，已命名" : "，可命名"))
            .accessibilityHint("編輯店名")
        } else {
            row(date: item.date, title: item.title, parts: parts, amount: item.amount)
        }
    }

    // MARK: - 共用

    /// 列的命名狀態；plain 的列跟一般列完全一樣
    private enum NameMark {
        case plain
        case unnamed
        case named
    }

    private func sectionNote(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.text2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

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

    private func row(date: String, title: String, parts: [String], amount: Double, mark: NameMark = .plain) -> some View {
        let detail: String = parts.joined(separator: "・")
        return Group {
            if typeSize >= .xxLarge {
                // 大字級橫排放不下：金額改到文字下面
                HStack(alignment: .top, spacing: 12) {
                    dateBox(date)
                    VStack(alignment: .leading, spacing: 4) {
                        labels(title: title, parts: parts, mark: mark)
                        amountText(amount)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(spacing: 12) {
                    dateBox(date)
                    labels(title: title, parts: parts, mark: mark)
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

    private func labels(title: String, parts: [String], mark: NameMark) -> some View {
        let detail: String = parts.joined(separator: "・")
        let isASCII: Bool = title.allSatisfy { (c: Character) -> Bool in c.isASCII }
        // 自己打的店名、中文名稱都要看得到全部（窄畫面或大字級限兩行會被截掉）
        let unlimited: Bool = mark == .named || !isASCII
        // 字級一律跟其他列相同（不自動縮小）：全英數名稱裡，還沒命名的、整串沒有空格的（折行會從字中間斷開）一行，其餘最多兩行
        let limit: Int? = unlimited ? nil : (mark == .unnamed || !title.contains(" ") ? 1 : 2)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    // 英文帳單原文太長就一行加刪節號，點開看全部
                    .lineLimit(limit)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if mark == .named { NamedMark() }
            }
            if mark == .unnamed {
                // 放不下一行時膠囊換到下一行
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if !detail.isEmpty { detailText(detail).lineLimit(1) }
                        NamePill()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !parts.isEmpty { detailLines(parts) }
                        NamePill()
                    }
                }
            } else if !parts.isEmpty {
                detailLines(parts)
            }
        }
    }

    private func detailText(_ detail: String) -> some View {
        Text(detail)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func detailLines(_ parts: [String]) -> some View {
        DotSeparatedLines(parts: parts, font: .footnote.weight(.semibold).monospacedDigit(), color: Theme.text2)
    }

    private func amountText(_ value: Double, missing: Bool = false) -> some View {
        Text(missing ? "—" : Formats.signed(value))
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

    private func spoken(date: String, title: String, detail: String, amount: Double, missing: Bool = false) -> String {
        var text: String = SpendDates.date(date).map { (d: Date) -> String in SpendDates.long(d) } ?? date
        text += "，" + title
        if !detail.isEmpty { text += "，" + detail }
        // 金額待補的筆副標已經寫了，不再唸「0 元」
        if missing { return text }
        return text + "，" + Formats.money(amount) + " 元"
    }
}
