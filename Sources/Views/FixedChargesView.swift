// 角色：固定扣款清單（支出頁第三個切換）。上面是每月預計扣款，下面分「有差異／估計／一致」三層。
// 只回傳內容本身，捲動容器由支出頁提供。各層裡的順序照電腦端給的，這裡不重排。
import SwiftUI

struct FixedChargesView: View {
    let snapshot: Snapshot
    /// 由外層的 ScrollViewReader 給，用來把展開的列捲到看得見的位置
    let proxy: ScrollViewProxy

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded: Set<String> = []

    private var charges: [Snapshot.FixedCharge] {
        return snapshot.fixedCharges
    }

    /// 年繳不攤進每月，只加月繳的設定金額
    private var monthlyTotal: Double {
        var sum: Double = 0
        for charge in charges where charge.period == "月" {
            sum += charge.amount ?? 0
        }
        return sum
    }

    /// 與事項頁入口列同一個判斷（mismatchLabel），兩邊項數才會一致
    private var mismatched: [Snapshot.FixedCharge] {
        return charges.filter { (c: Snapshot.FixedCharge) -> Bool in c.mismatchLabel != nil }
    }

    private var estimated: [Snapshot.FixedCharge] {
        return charges.filter { (c: Snapshot.FixedCharge) -> Bool in c.estimate }
    }

    private var matched: [Snapshot.FixedCharge] {
        return charges.filter { (c: Snapshot.FixedCharge) -> Bool in !c.estimate && c.mismatchLabel == nil }
    }

    /// 只加列上有「多扣／少扣」標籤的金額差，合計才等於各標籤相加
    private var differenceTotal: Double {
        var sum: Double = 0
        for charge in mismatched {
            sum += charge.amountDifference ?? 0
        }
        return sum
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
            Text("尚無固定扣款資料")
                .foregroundStyle(Theme.text2)
                .mtCard()
                .padding(.horizontal, 16)
                .padding(.top, 12)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                summaryBlock
                if !mismatched.isEmpty {
                    differenceLayer
                        .padding(.top, 8)
                }
                if !estimated.isEmpty {
                    estimateLayer
                }
                if !matched.isEmpty {
                    matchedLayer
                }
                checkedNote
            }
        }
    }

    // MARK: - 合計

    private var summaryBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 0) {
                label("每月預計扣款", size: 16, weight: .bold)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        totalNumber
                        Spacer(minLength: 0)
                        label("含估計、不含年繳", size: 15, weight: .semibold)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        totalNumber.minimumScaleFactor(0.5)
                        label("含估計、不含年繳", size: 15, weight: .semibold)
                    }
                }
            }
            .accessibilityElement(children: .combine)

            // 金額用電腦端算好的數字，App 不自己推算發薪期
            if let due = snapshot.liquid?.fixedOutflowsTotal {
                let names: String = dueNames.isEmpty ? "" : "（" + dueNames + "）"
                label("發薪日前待扣 " + Formats.money(due) + names, size: 13, weight: .medium, color: Theme.text2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            AuroraBackground(fadeTop: true)
        }
    }

    private var totalNumber: some View {
        number(Formats.money(monthlyTotal), size: 42)
    }

    // MARK: - 有差異

    private var differenceLayer: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 整列標題可點：展開第一筆並捲過去
            Button {
                showFirstMismatch()
            } label: {
                differenceHeader
                    .frame(minHeight: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityHint("展開第一筆有差異的項目")

            ForEach(mismatched) { (charge: Snapshot.FixedCharge) in
                VStack(alignment: .leading, spacing: 0) {
                    if charge.id != mismatched.first?.id {
                        separator
                    }
                    differenceRow(charge)
                }
                .id(charge.id)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
    }

    private var differenceHeader: some View {
        let title: String = "有差異 \(mismatched.count) 項"
        let total: Double = differenceTotal
        let totalText: String = (total < 0 ? "合計少扣 " : "合計多扣 ") + Formats.money(abs(total))
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                label(title, size: 16, weight: .bold)
                Spacer(minLength: 0)
                if total != 0 {
                    label(totalText, size: 14, weight: .semibold, color: Theme.text2)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                label(title, size: 16, weight: .bold)
                if total != 0 {
                    label(totalText, size: 14, weight: .semibold, color: Theme.text2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func differenceRow(_ charge: Snapshot.FixedCharge) -> some View {
        let isOpen: Bool = expanded.contains(charge.id)
        return Button {
            toggle(charge.id)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                titleLine(charge.title) {
                    differenceTag(charge)
                }
                metaLine(charge)
                    .padding(.top, 2)
                figureBox(
                    leftTitle: "設定",
                    leftValue: Formats.money(charge.amount),
                    rightTitle: actualTitle(charge),
                    rightValue: Formats.money(charge.lastAmount),
                    isOpen: isOpen
                )
                .padding(.top, 8)

                if isOpen {
                    detail(charge)
                        .transition(AnyTransition.opacity.animation(.linear(duration: 0.2)))
                }
            }
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .accessibilityValue(isOpen ? "已展開" : "已收合")
    }

    @ViewBuilder
    private func differenceTag(_ charge: Snapshot.FixedCharge) -> some View {
        if let difference: Double = charge.amountDifference {
            DiffTag(difference: difference)
        } else {
            // 沒有金額差：只有日期不同，或是未設定／尚無紀錄
            let text: String = charge.hasDateDifference ? "日期不同" : (charge.mismatchLabel ?? "")
            Text(text)
                .modifier(MetricFont(size: 15, weight: .heavy))
                .foregroundStyle(Theme.onDiff)
                .lineLimit(1)
                .padding(.horizontal, 11)
                .padding(.vertical, 2)
                .background(Theme.diff, in: Capsule())
                .fixedSize()
        }
    }

    private func metaLine(_ charge: Snapshot.FixedCharge) -> some View {
        var parts: [String] = []
        if !charge.account.isEmpty { parts.append(charge.account) }
        if charge.isYearly {
            parts.append("年繳")
        } else if charge.day > 0 {
            parts.append("每月 \(charge.day) 日")
        }
        let main: String = parts.joined(separator: "・")
        let late: String = offsetText(charge)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                label(main, size: 15, weight: .semibold, color: Theme.text2)
                if !late.isEmpty {
                    label(late, size: 13, weight: .semibold, color: Theme.date)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                label(main, size: 15, weight: .semibold, color: Theme.text2)
                if !late.isEmpty {
                    label(late, size: 13, weight: .semibold, color: Theme.date)
                }
            }
        }
    }

    private func detail(_ charge: Snapshot.FixedCharge) -> some View {
        let account: String = charge.account.isEmpty ? "—" : charge.account
        let actual: String = charge.lastDate.map { (iso: String) -> String in dayText(iso) } ?? "—"
        return VStack(alignment: .leading, spacing: 0) {
            detailLine("扣款帳戶", [account])
            detailLine("設定扣款日", [settingDayText(charge)])
            detailLine("實際扣款日", [actual])
            if !charge.diffs.isEmpty {
                detailLine("差異說明", charge.diffs)
            }
            // 年繳不在每月合計裡，不能寫這一句
            if !charge.isYearly {
                label("每月預計扣款以設定金額計算", size: 13, weight: .medium, color: Theme.text3)
                    .padding(.top, 6)
            }
        }
        .padding(.top, 10)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailLine(_ title: String, _ values: [String]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                label(title, size: 15, weight: .medium, color: Theme.text3)
                Spacer(minLength: 0)
                detailValues(values, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 2) {
                label(title, size: 15, weight: .medium, color: Theme.text3)
                detailValues(values, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
    }

    private func detailValues(_ values: [String], alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            ForEach(Array(values.enumerated()), id: \.offset) { (pair: (offset: Int, element: String)) in
                label(pair.element, size: 15, weight: .bold)
            }
        }
    }

    // MARK: - 估計

    private var estimateLayer: some View {
        VStack(alignment: .leading, spacing: 0) {
            label("估計 \(estimated.count) 項", size: 16, weight: .bold)
            ForEach(estimated) { (charge: Snapshot.FixedCharge) in
                VStack(alignment: .leading, spacing: 0) {
                    if charge.id != estimated.first?.id {
                        separator
                    }
                    estimateRow(charge)
                }
                .id(charge.id)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.deep)
    }

    private func estimateRow(_ charge: Snapshot.FixedCharge) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            titleLine(charge.title) {
                EstimateTag()
            }
            if !charge.account.isEmpty {
                label(charge.account, size: 15, weight: .semibold, color: Theme.text2)
                    .padding(.top, 2)
            }
            figureBox(
                leftTitle: "設定估計值",
                leftValue: Formats.money(charge.amount),
                rightTitle: "近 3 個月平均",
                rightValue: Formats.money(charge.averageAmount),
                isOpen: nil
            )
            .padding(.top, 8)
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 一致

    private var matchedLayer: some View {
        VStack(alignment: .leading, spacing: 0) {
            label("一致 \(matched.count) 項", size: 16, weight: .bold)
            ForEach(matched) { (charge: Snapshot.FixedCharge) in
                VStack(alignment: .leading, spacing: 0) {
                    if charge.id != matched.first?.id {
                        separator
                    }
                    matchedRow(charge)
                }
                .id(charge.id)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func matchedRow(_ charge: Snapshot.FixedCharge) -> some View {
        var parts: [String] = []
        if charge.isYearly { parts.append("年繳") }
        if !charge.account.isEmpty { parts.append(charge.account) }
        if let date: String = charge.lastDate {
            // 年繳的日期帶年份，才分得出是哪一年扣的
            parts.append(charge.isYearly ? fullDayText(date) : dayText(date))
        }
        let info: String = parts.joined(separator: "・")
        let checked: Bool = charge.check == "一致"

        return HStack(spacing: 8) {
            // 沒有核對結果的項目不打勾，位置照留讓名稱對齊
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.text2)
                .frame(width: 16)
                .opacity(checked ? 1 : 0)
                .accessibilityLabel("一致")
                .accessibilityHidden(!checked)
            matchedContent(charge, info: info)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func matchedContent(_ charge: Snapshot.FixedCharge, info: String) -> some View {
        let amount: String = Formats.money(charge.amount)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                label(charge.title, size: 16, weight: .semibold)
                label(info, size: 14, weight: .semibold, color: Theme.text2)
                number(amount, size: 18)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if charge.isYearly {
            twoLineContent(charge.title, info: info, amount: amount)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    label(charge.title, size: 16, weight: .semibold)
                    Spacer(minLength: 0)
                    label(info, size: 14, weight: .semibold, color: Theme.text2)
                    number(amount, size: 18)
                        .frame(minWidth: 46, alignment: .trailing)
                }
                twoLineContent(charge.title, info: info, amount: amount)
            }
        }
    }

    private func twoLineContent(_ title: String, info: String, amount: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                label(title, size: 16, weight: .semibold)
                label(info, size: 14, weight: .semibold, color: Theme.text2)
            }
            Spacer(minLength: 0)
            number(amount, size: 18)
                .fixedSize()
                .frame(minWidth: 46, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var checkedNote: some View {
        if !snapshot.fixedChargesCheckedAt.isEmpty {
            label("更新於 " + dayText(snapshot.fixedChargesCheckedAt), size: 13, weight: .medium, color: Theme.text3)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 16)
        } else {
            Color.clear.frame(height: 16)
        }
    }

    // MARK: - 共用零件

    private var separator: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func label(_ text: String, size: CGFloat, weight: Font.Weight, color: Color = Theme.text) -> some View {
        Text(text)
            .modifier(MetricFont(size: size, weight: weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
    }

    private func number(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .modifier(MetricFont(size: size, weight: .heavy, rounded: true))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
    }

    /// 名稱在左、標籤在右；放不下或大字級改上下排
    @ViewBuilder
    private func titleLine<Tag: View>(_ title: String, @ViewBuilder tag: () -> Tag) -> some View {
        let badge: Tag = tag()
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                label(title, size: 17, weight: .bold)
                badge
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    label(title, size: 17, weight: .bold)
                    Spacer(minLength: 0)
                    badge
                }
                VStack(alignment: .leading, spacing: 4) {
                    label(title, size: 17, weight: .bold)
                    badge
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// 兩個數字並排的框。isOpen 有值時右側多一欄展開箭頭
    private func figureBox(leftTitle: String, leftValue: String, rightTitle: String, rightValue: String, isOpen: Bool?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Group {
            if typeSize.isAccessibilitySize {
                stackedFigures(leftTitle: leftTitle, leftValue: leftValue, rightTitle: rightTitle, rightValue: rightValue, isOpen: isOpen)
            } else {
                // 窄螢幕先縮欄內距，再放不下才改上下排
                ViewThatFits(in: .horizontal) {
                    sideFigures(leftTitle: leftTitle, leftValue: leftValue, rightTitle: rightTitle, rightValue: rightValue, isOpen: isOpen, inset: 14)
                    sideFigures(leftTitle: leftTitle, leftValue: leftValue, rightTitle: rightTitle, rightValue: rightValue, isOpen: isOpen, inset: 10)
                    stackedFigures(leftTitle: leftTitle, leftValue: leftValue, rightTitle: rightTitle, rightValue: rightValue, isOpen: isOpen)
                }
            }
        }
        .background(Theme.frame, in: shape)
        .overlay(shape.strokeBorder(Theme.line, lineWidth: 1))
    }

    private func sideFigures(leftTitle: String, leftValue: String, rightTitle: String, rightValue: String, isOpen: Bool?, inset: CGFloat) -> some View {
        HStack(spacing: 0) {
            figure(leftTitle, leftValue, inset: inset, keepsWidth: true)
            figure(rightTitle, rightValue, inset: inset, keepsWidth: true)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Theme.line).frame(width: 1)
                }
            if let open = isOpen {
                chevron(open)
                    .padding(.horizontal, inset - 2)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Theme.line).frame(width: 1)
                    }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stackedFigures(leftTitle: String, leftValue: String, rightTitle: String, rightValue: String, isOpen: Bool?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            figure(leftTitle, leftValue, inset: 14, keepsWidth: false)
            separator
            figure(rightTitle, rightValue, inset: 14, keepsWidth: false)
            if let open = isOpen {
                separator
                chevron(open)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
        }
    }

    /// keepsWidth：並排時不准壓縮數字，放不下才會讓外層換下一種排法
    private func figure(_ title: String, _ value: String, inset: CGFloat, keepsWidth: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            label(title, size: 14, weight: .semibold, color: Theme.text3)
            number(value, size: 23)
                .minimumScaleFactor(0.5)
        }
        .fixedSize(horizontal: keepsWidth, vertical: false)
        .padding(.horizontal, inset)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chevron(_ isOpen: Bool) -> some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            // 減少動態效果時箭頭直接換向
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isOpen)
            .accessibilityHidden(true)
    }

    // MARK: - 展開與捲動

    private var expandAnimation: Animation? {
        return reduceMotion ? nil : Animation.easeInOut(duration: 0.25)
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
        withAnimation(expandAnimation) { expanded = next }
        if opening { reveal(id) }
    }

    private func showFirstMismatch() {
        guard let first: Snapshot.FixedCharge = mismatched.first else { return }
        var next: Set<String> = expanded
        next.insert(first.id)
        withAnimation(expandAnimation) { expanded = next }
        reveal(first.id)
    }

    /// 等展開後的列高定下來再捲，否則只會用收合時的高度計算
    private func reveal(_ id: String) {
        // 輔助字級時一列可能比畫面高，要從列首看起
        let anchor: UnitPoint? = typeSize.isAccessibilitySize ? UnitPoint.top : nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: anchor) }
        }
    }

    // MARK: - 文字

    private func actualTitle(_ charge: Snapshot.FixedCharge) -> String {
        guard let date: String = charge.lastDate else { return "實扣" }
        return dayText(date) + " 實扣"
    }

    /// 實扣日相對最接近的設定扣款日差幾天。月底設定、次月初才扣的情形，要跟上個月的設定日比
    private func schedule(_ charge: Snapshot.FixedCharge) -> (month: Int, day: Int, offset: Int)? {
        if charge.isYearly || charge.day <= 0 { return nil }
        guard let iso: String = charge.lastDate else { return nil }
        let parts: [Int] = String(iso.prefix(10))
            .split(separator: "-")
            .compactMap { (piece: Substring) -> Int? in Int(piece) }
        guard parts.count == 3 else { return nil }
        // 快照日期是西元；不能跟著手機的曆法設定（例如民國曆）
        let calendar = Calendar(identifier: .gregorian)
        guard let actual = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)),
              let first = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1, hour: 12)) else { return nil }
        var best: (month: Int, day: Int, offset: Int)? = nil
        for shift in [0, -1, 1] {
            guard let start = calendar.date(byAdding: .month, value: shift, to: first),
                  let range = calendar.range(of: .day, in: .month, for: start),
                  let candidate = calendar.date(byAdding: .day, value: min(charge.day, range.count) - 1, to: start),
                  let offset = calendar.dateComponents([.day], from: candidate, to: actual).day else { continue }
            if let current = best, abs(current.offset) <= abs(offset) { continue }
            best = (month: calendar.component(.month, from: candidate), day: calendar.component(.day, from: candidate), offset: offset)
        }
        return best
    }

    /// 電腦端判定日期不符才寫；算不出來就是空字串
    private func offsetText(_ charge: Snapshot.FixedCharge) -> String {
        guard charge.hasDateDifference, let found = schedule(charge), found.offset != 0 else { return "" }
        return found.offset > 0 ? "日期晚 \(found.offset) 日" : "日期早 \(-found.offset) 日"
    }

    private func settingDayText(_ charge: Snapshot.FixedCharge) -> String {
        if let found = schedule(charge) { return "\(found.month)/\(found.day)" }
        if !charge.isYearly && charge.day > 0 { return "每月 \(charge.day) 日" }
        return "—"
    }

    /// "yyyy-MM-dd" 變不補零的 "M/D"。格式不對原樣回傳
    private func dayText(_ iso: String) -> String {
        let parts: [Substring] = String(iso.prefix(10)).split(separator: "-")
        guard parts.count == 3,
              let month: Int = Int(parts[1]),
              let day: Int = Int(parts[2]) else { return iso }
        return "\(month)/\(day)"
    }

    /// "yyyy-MM-dd" 變 "yyyy/MM/dd"
    private func fullDayText(_ iso: String) -> String {
        return String(iso.prefix(10)).replacingOccurrences(of: "-", with: "/")
    }
}

/// 照定稿的字級，同時跟著系統字級放大
private struct MetricFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let rounded: Bool

    init(size: CGFloat, weight: Font.Weight, rounded: Bool = false) {
        self._size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
        self.rounded = rounded
    }

    func body(content: Content) -> some View {
        content.font(rounded ? Font.mtNumber(size: size, weight: weight) : Font.system(size: size, weight: weight))
    }
}
