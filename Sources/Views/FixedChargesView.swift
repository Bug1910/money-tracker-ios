// 角色：固定扣款清單（支出頁第三個切換）。上面是每月合計，下面逐筆列出；需核對的項目可點開看原因。
// 回傳的是數個 Section，要放在 List 裡用。順序照電腦端給的，這裡不重排。
import SwiftUI

struct FixedChargesView: View {
    let snapshot: Snapshot
    /// 由外層的 ScrollViewReader 給，用來把展開的列捲到看得見的位置
    let proxy: ScrollViewProxy

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded: Set<String> = []
    /// 箭頭欄寬跟著字級放大；每列同寬，金額右緣才會對齊
    @ScaledMetric(relativeTo: .footnote) private var arrowWidth: CGFloat = 16

    private var charges: [Snapshot.FixedCharge] {
        return snapshot.fixedCharges
    }

    private var monthlyCharges: [Snapshot.FixedCharge] {
        return charges.filter { (c: Snapshot.FixedCharge) -> Bool in c.period == "月" }
    }

    /// 年繳不攤進每月，只加月繳的設定金額
    private var monthlyTotal: Double {
        var sum: Double = 0
        for charge in monthlyCharges {
            sum += charge.amount ?? 0
        }
        return sum
    }

    /// 只算列上看得到不符標籤的，數字才對得起來
    private var mismatched: [Snapshot.FixedCharge] {
        return charges.filter { (c: Snapshot.FixedCharge) -> Bool in mismatchText(c) != nil }
    }

    /// 今天到下次發薪日之間還沒扣的項目名稱；沒有就是空字串
    private var dueNames: String {
        guard let payday: String = snapshot.liquid?.nextPayday,
              let limit: Int = Formats.daysFromToday(payday) else { return "" }
        var titles: [String] = []
        for charge in charges {
            if charge.paid || charge.isYearly { continue }
            guard let next: String = charge.nextDate,
                  let days: Int = Formats.daysFromToday(next) else { continue }
            if days >= 0 && days <= limit { titles.append(charge.title) }
        }
        let head: String = titles.prefix(2).joined(separator: "、")
        if titles.count > 2 { return head + " 等 \(titles.count) 項" }
        return head
    }

    var body: some View {
        if charges.isEmpty {
            Section {
                Text("尚無固定扣款資料")
                    .foregroundStyle(Theme.text2)
                    .frame(minHeight: 44)
            }
            .listRowBackground(Theme.card)
        } else {
            summarySection
            listSection
        }
    }

    // MARK: - 合計

    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    pairRow(title: "每月固定合計", value: Formats.money(monthlyTotal), valueFont: Font.title3.weight(.semibold))
                    note("含估計值，不含年繳")
                }
                .accessibilityElement(children: .combine)

                // 金額用電腦端算好的數字，App 不自己推算發薪期
                if let due = snapshot.liquid?.fixedOutflowsTotal {
                    VStack(alignment: .leading, spacing: 2) {
                        pairRow(title: "發薪日前待扣", value: Formats.money(due), valueFont: Font.body)
                        if !dueNames.isEmpty {
                            note(dueNames)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

            if !mismatched.isEmpty {
                mismatchButton
            }
        }
        .listRowBackground(Theme.card)
    }

    private var mismatchButton: some View {
        Button {
            showFirstMismatch()
        } label: {
            HStack(spacing: 8) {
                Text("\(mismatched.count) 項與扣款紀錄不符")
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: arrowWidth)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.text2)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 左標題右金額；放不下或輔助字級時改上下排
    @ViewBuilder
    private func pairRow(title: String, value: String, valueFont: Font) -> some View {
        let label = Text(title).foregroundStyle(Theme.text)
        let number = Text(value)
            .font(valueFont)
            .monospacedDigit()
            .foregroundStyle(Theme.text)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                label.fixedSize(horizontal: false, vertical: true)
                number
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    label.fixedSize()
                    Spacer(minLength: 0)
                    number.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    label.fixedSize(horizontal: false, vertical: true)
                    number
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 清單

    private var listSection: some View {
        Section {
            ForEach(charges) { (charge: Snapshot.FixedCharge) in
                row(charge)
            }
        } header: {
            Text("固定扣款")
        } footer: {
            if !snapshot.fixedChargesCheckedAt.isEmpty {
                Text("更新於 " + dayText(snapshot.fixedChargesCheckedAt))
            }
        }
        .listRowBackground(Theme.card)
    }

    /// 只有電腦端給了差異句子的列才能點開；其他列放透明箭頭佔位
    @ViewBuilder
    private func row(_ charge: Snapshot.FixedCharge) -> some View {
        if charge.diffs.isEmpty {
            HStack(spacing: 8) {
                summary(charge)
                arrow("chevron.down").hidden()
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        } else {
            let isOpen: Bool = expanded.contains(charge.id)
            Button {
                toggle(charge.id)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        summary(charge)
                        arrow(isOpen ? "chevron.up" : "chevron.down")
                    }
                    .frame(minHeight: 44)

                    if isOpen {
                        detail(charge)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityValue(isOpen ? "已展開" : "已收合")
        }
    }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: arrowWidth)
            .accessibilityHidden(true)
    }

    private func toggle(_ id: String) {
        // 先算好再指定：讓動畫閉包只有一個指定式，避免型別推斷把 if 兩邊當成不同回傳值
        var next: Set<String> = expanded
        let opening: Bool = !next.contains(id)
        if opening {
            next.insert(id)
        } else {
            next.remove(id)
        }
        withAnimation(reduceMotion ? nil : .default) { expanded = next }
        if opening { reveal(id) }
    }

    private func showFirstMismatch() {
        guard let first: Snapshot.FixedCharge = mismatched.first else { return }
        if !first.diffs.isEmpty {
            var next: Set<String> = expanded
            next.insert(first.id)
            withAnimation(reduceMotion ? nil : .default) { expanded = next }
        }
        reveal(first.id)
    }

    /// 等展開後的列高定下來再捲，否則只會用收合時的高度計算，下緣仍被記帳鈕蓋住
    private func reveal(_ id: String) {
        // 輔助字級時一列可能比畫面高，要從列首看起
        let anchor: UnitPoint? = typeSize.isAccessibilitySize ? UnitPoint.top : nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: anchor) }
        }
    }

    @ViewBuilder
    private func summary(_ charge: Snapshot.FixedCharge) -> some View {
        if typeSize.isAccessibilitySize {
            stacked(charge)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        titleText(charge).fixedSize()
                        if !scheduleText(charge).isEmpty {
                            note(scheduleText(charge)).fixedSize()
                        }
                        mismatchTag(charge).fixedSize()
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        amountText(charge).fixedSize()
                        estimateTag(charge)
                        if !statusText(charge).isEmpty {
                            note(statusText(charge)).fixedSize()
                        }
                    }
                }
                stacked(charge)
            }
        }
    }

    private func stacked(_ charge: Snapshot.FixedCharge) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            titleText(charge).fixedSize(horizontal: false, vertical: true)
            if !scheduleText(charge).isEmpty {
                note(scheduleText(charge))
            }
            // 直排時金額仍靠右，跟其他列對齊同一條線
            amountText(charge)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, alignment: .trailing)
            estimateTag(charge)
            if !statusText(charge).isEmpty {
                note(statusText(charge))
            }
            // 直排時寬度有限（大字級），文字要能換行
            mismatchTag(charge).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func titleText(_ charge: Snapshot.FixedCharge) -> some View {
        Text(charge.title)
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.leading)
    }

    private func amountText(_ charge: Snapshot.FixedCharge) -> some View {
        Text(Formats.money(shownAmount(charge)))
            .monospacedDigit()
            .foregroundStyle(Theme.text)
    }

    @ViewBuilder
    private func estimateTag(_ charge: Snapshot.FixedCharge) -> some View {
        if charge.estimate {
            TagCapsule(text: "估計").fixedSize()
        }
    }

    /// 不用膠囊外框：外框會跟「估計」分不出來，也像按鈕
    @ViewBuilder
    private func mismatchTag(_ charge: Snapshot.FixedCharge) -> some View {
        if let text: String = mismatchText(charge) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "exclamationmark.circle")
                    .accessibilityHidden(true)
                Text(text)
            }
            .font(.footnote)
            .foregroundStyle(Theme.text2)
        }
    }

    private func detail(_ charge: Snapshot.FixedCharge) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(charge.diffs.enumerated()), id: \.offset) { (pair: (offset: Int, element: String)) in
                note(pair.element)
            }
            if let date = charge.lastDate, let amount = charge.lastAmount {
                note("最近扣款 " + dayText(date) + "　" + Formats.money(amount))
            }
            if !charge.estimate && !charge.isYearly && charge.check == "不同" {
                note("合計採設定金額；設定由電腦端調整")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    // MARK: - 文字

    private func shownAmount(_ charge: Snapshot.FixedCharge) -> Double? {
        // 估計項目也顯示設定的估計值：合計加的是這個數字，各列相加才會等於合計；近 3 個月平均放副標
        if charge.estimate { return charge.amount ?? charge.averageAmount }
        return charge.amount
    }

    private func scheduleText(_ charge: Snapshot.FixedCharge) -> String {
        // 估計項目沒有固定扣款日，副標改交代近 3 個月的實際平均，讓人對照估計值
        if charge.estimate {
            guard let average: Double = charge.averageAmount else { return "" }
            return "近 3 個月平均 " + Formats.money(average)
        }
        var parts: [String] = []
        if !charge.account.isEmpty { parts.append(charge.account) }
        // 快照沒有月份欄位，年繳只寫週期；扣款日期由狀態字的下次日期交代
        if charge.isYearly {
            parts.append("年繳")
        } else if charge.day > 0 {
            parts.append("每月 \(charge.day) 日")
        }
        return parts.joined(separator: "・")
    }

    private func statusText(_ charge: Snapshot.FixedCharge) -> String {
        if charge.paid { return "本期已扣" }
        if let next = charge.nextDate, !next.isEmpty { return "下次 " + dayText(next, yearIfFar: true) }
        return ""
    }

    /// "yyyy-MM-dd" 變不補零的 "M/D"；yearIfFar 時超過 180 天帶年份，年繳才不會被看成已過期。格式不對原樣回傳
    private func dayText(_ iso: String, yearIfFar: Bool = false) -> String {
        let day10: String = String(iso.prefix(10))
        let parts: [Substring] = day10.split(separator: "-")
        guard parts.count == 3,
              let year: Int = Int(parts[0]),
              let month: Int = Int(parts[1]),
              let day: Int = Int(parts[2]) else { return iso }
        let short: String = "\(month)/\(day)"
        if yearIfFar, let away: Int = Formats.daysFromToday(day10), away > 180 {
            return "\(year)/" + short
        }
        return short
    }

    /// 估計項目本來就會跟實扣不同，不標
    private func mismatchText(_ charge: Snapshot.FixedCharge) -> String? {
        if charge.estimate { return nil }
        switch charge.check {
        case "不同":
            let amount: Bool = charge.diffs.contains { (line: String) -> Bool in line.hasPrefix("金額") }
            let date: Bool = charge.diffs.contains { (line: String) -> Bool in line.hasPrefix("日期") }
            if amount && date { return "金額、日期不符" }
            if amount { return "金額不符" }
            if date { return "日期不符" }
            return "與紀錄不符"
        case "未設定": return "未設定扣款"
        case "無紀錄": return "尚無扣款紀錄"
        default: return nil
        }
    }
}
