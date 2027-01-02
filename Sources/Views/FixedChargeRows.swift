// 角色：固定扣款清單裡的「一列」。收合時只有名稱、扣款日、一個金額，需要時加一個標記（待核對／估計）；
// 整列可點，展開後在原地用「項目｜值」列出細節。清單怎麼分組寫在 FixedChargesView.swift。
import SwiftUI

struct FixedChargeRow: View {
    let charge: Snapshot.FixedCharge
    let isOpen: Bool
    let toggle: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                header
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            // 畫面上收掉的資訊（帳戶、每月幾日、差異…）朗讀時照樣念完整
            .accessibilityLabel(spoken)
            .accessibilityValue(isOpen ? "已展開" : "已收合")

            if isOpen {
                detail
                    .padding(.bottom, Spec.cardGap)
                    .transition(AnyTransition.opacity.animation(Motion.segmentSwitch))
            }
        }
    }

    // MARK: - 收合時的一列

    /// 標記跟著名稱，金額靠右，各列的金額對齊在同一條右緣
    @ViewBuilder
    private var header: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                nameBlock
                HStack(spacing: 10) {
                    amountText
                    Spacer(minLength: 0)
                    chevron
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    // 這一排只有理想寬度放得下才會用到；固定寬度避免名稱區被分到太窄而提早換行
                    nameBlock
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    amountText
                    chevron
                }
                // 待核對的列放不下：標記移到日期那一行，金額與箭頭維持在右欄
                if charge.reviewLabel != nil {
                    HStack(spacing: 10) {
                        markOnDateBlock
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        amountText
                        chevron
                    }
                }
                // 一行放不下：名稱用整列寬，金額換到下一行
                VStack(alignment: .leading, spacing: 4) {
                    nameBlock
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 10) {
                        Spacer(minLength: 0)
                        amountText
                        chevron
                    }
                }
            }
        }
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            // 標記放名稱旁；放不下時整個換到名稱下面
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    titleText
                        .lineLimit(1)
                    mark
                }
                VStack(alignment: .leading, spacing: 4) {
                    titleText
                        .fixedSize(horizontal: false, vertical: true)
                    mark
                }
            }
            if let date: String = dateLine {
                dateText(date)
            }
        }
    }

    /// 名稱一行；下面日期在前、標記接在後
    private var markOnDateBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            titleText
                .lineLimit(1)
            HStack(spacing: 8) {
                if let date: String = dateLine {
                    dateText(date)
                }
                mark
            }
        }
    }

    private func dateText(_ date: String) -> some View {
        Text(date)
            .monospacedDigit()
            .specFont(.note)
            .foregroundStyle(Theme.text3)
    }

    private var titleText: some View {
        Text(charge.title)
            .specFont(.sectionTitle)
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.leading)
    }

    private var amountText: some View {
        Text(shownAmount)
            .specFont(.rowAmount)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    /// 還沒扣的月繳項目，金額或日期不符指的是上一期那次實扣
    private var mismatchTag: String {
        let lastPeriod: Bool = !charge.isYearly && !charge.paid && charge.check == "不同"
        return lastPeriod ? "上期待核對" : "待核對"
    }

    /// 待核對優先；估計項目的 reviewLabel 一定是 nil
    @ViewBuilder
    private var mark: some View {
        if charge.reviewLabel != nil {
            DiffTag(text: mismatchTag)
        } else if charge.estimate {
            EstimateTag()
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            // 減少動態效果時箭頭直接換向
            .animation(reduceMotion ? nil : Motion.segmentSwitch, value: isOpen)
            .accessibilityHidden(true)
    }

    /// 已扣顯示實扣；待扣、年繳顯示設定金額。已扣但沒有實扣紀錄（例如估計型）退回設定金額
    private var shownAmount: String {
        var value: Double? = charge.amount
        if !charge.isYearly && charge.paid {
            value = charge.lastAmount ?? charge.amount
        }
        guard let amount: Double = value else { return "—" }
        return Formats.signed(amount)
    }

    /// 名稱下方那行日期：已扣＝實際扣款日，待扣＝下次扣款日，年繳帶年份
    private var dateLine: String? {
        if charge.isYearly {
            return charge.nextDate.map { (iso: String) -> String in fullDay(iso) }
        }
        if charge.paid {
            return charge.lastDate.map { (iso: String) -> String in Formats.shortDate(iso) }
        }
        if let next: String = charge.nextDate { return Formats.shortDate(next) }
        return charge.day > 0 ? "每月 \(charge.day) 日" : nil
    }

    // MARK: - 展開的細節

    private var detail: some View {
        // 只用稍深的底色分層，不加框線
        let shape = RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            line("扣款帳戶", [charge.account.isEmpty ? "—" : charge.account])
            if charge.isYearly {
                line("設定金額", [Formats.money(charge.amount)])
                line("上次實扣", lastActual)
                line("下次扣款日", [charge.nextDate.map { (iso: String) -> String in fullDay(iso) } ?? "—"])
            } else if charge.estimate {
                if charge.day > 0 {
                    line("扣款日", ["每月 \(charge.day) 日"])
                }
                line("設定估計值", [Formats.money(charge.amount)])
                // 電腦端不給估計型實扣紀錄，有值才列
                if charge.lastDate != nil || charge.lastAmount != nil {
                    line("上次實扣", lastActual)
                }
                line("近 3 個月平均", [Formats.money(charge.averageAmount)])
            } else {
                line("扣款日", [charge.day > 0 ? "每月 \(charge.day) 日" : "—"])
                line("設定金額", [Formats.money(charge.amount)])
                line("上次實扣", lastActual)
            }
            if !differences.isEmpty {
                line("差異", differences)
            }
        }
        .padding(.horizontal, Spec.smallCardPadding)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.frame, in: shape)
    }

    private var lastActual: [String] {
        var parts: [String] = []
        if let date: String = charge.lastDate {
            parts.append(charge.isYearly ? fullDay(date) : Formats.shortDate(date))
        }
        if let amount: Double = charge.lastAmount {
            parts.append(Formats.signed(amount))
        }
        return parts.isEmpty ? ["—"] : parts
    }

    /// 金額與日期只寫「多扣 N／延後 N 日」；其他種類的不符（帳戶、分類、停扣…）沒有短寫法，照電腦端原句
    private var differences: [String] {
        guard let summary: String = charge.mismatchLabel else { return [] }
        var parts: [String] = []
        if let difference: Double = charge.amountDifference {
            parts.append((difference < 0 ? "少扣 " : "多扣 ") + Formats.money(abs(difference)))
        } else if charge.check == "不同" && charge.diffs.contains(where: { (d: String) -> Bool in d.hasPrefix("金額") }) {
            parts.append("金額不符")
        }
        if charge.hasDateDifference {
            let offset: String = offsetText
            parts.append(offset.isEmpty ? "日期不符" : offset)
        }
        if charge.check == "不同" {
            for diff in charge.diffs where !diff.hasPrefix("金額") && !diff.hasPrefix("日期") {
                parts.append(contentsOf: diff.components(separatedBy: "／"))
            }
        }
        // 未設定扣款、尚無扣款紀錄這類沒有數字可寫
        return parts.isEmpty ? [summary] : parts
    }

    /// 一行放得下就左右排；放不下改上下排，再放不下一段一行
    private func line(_ title: String, _ values: [String]) -> some View {
        let joined: String = values.joined(separator: "・")
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                detailTitle(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
                detailValue(joined)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                detailTitle(title)
                detailValue(joined)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                detailTitle(title)
                ForEach(values.indices, id: \.self) { (index: Int) in
                    detailValue(values[index])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private func detailTitle(_ text: String) -> some View {
        Text(text)
            .modifier(FixedChargeFont(size: Spec.noteSize, weight: .regular))
            .foregroundStyle(Theme.text3)
    }

    private func detailValue(_ text: String) -> some View {
        Text(text)
            .modifier(FixedChargeFont(size: Spec.noteSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.leading)
    }

    // MARK: - 朗讀

    private var spoken: String {
        var parts: [String] = [charge.title]
        if charge.isYearly {
            parts.append("年繳")
        } else {
            parts.append(charge.paid ? "已扣" : "待扣")
        }
        if let summary: String = charge.reviewLabel {
            parts.append(mismatchTag)
            parts.append(summary)
        } else if charge.estimate {
            parts.append("估計")
        } else if charge.check == "一致" {
            parts.append("一致")
        }
        parts.append(shownAmount)
        if let date: String = dateLine {
            parts.append((charge.isYearly ? "下次扣款日 " : "扣款日 ") + date)
        }
        if !charge.account.isEmpty { parts.append(charge.account) }
        if !charge.isYearly && charge.day > 0 { parts.append("每月 \(charge.day) 日") }
        parts.append(contentsOf: differences)
        if charge.estimate {
            parts.append("設定估計值 " + Formats.money(charge.amount))
            parts.append("近 3 個月平均 " + Formats.money(charge.averageAmount))
        } else {
            parts.append("設定 " + Formats.money(charge.amount))
            parts.append("上次實扣 " + lastActual.joined(separator: " "))
        }
        return parts.joined(separator: "，")
    }

    // MARK: - 日期

    /// 實扣日相對最接近的設定扣款日差幾天。月底設定、次月初才扣的情形，要跟上個月的設定日比
    private var dayOffset: Int? {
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
        var best: Int? = nil
        for shift in [0, -1, 1] {
            guard let start = calendar.date(byAdding: .month, value: shift, to: first),
                  let range = calendar.range(of: .day, in: .month, for: start),
                  let candidate = calendar.date(byAdding: .day, value: min(charge.day, range.count) - 1, to: start),
                  let offset = calendar.dateComponents([.day], from: candidate, to: actual).day else { continue }
            if let current = best, abs(current) <= abs(offset) { continue }
            best = offset
        }
        return best
    }

    /// 電腦端判定日期不符才寫；算不出來就是空字串
    private var offsetText: String {
        guard charge.hasDateDifference, let offset: Int = dayOffset, offset != 0 else { return "" }
        return offset > 0 ? "延後 \(offset) 日" : "提前 \(-offset) 日"
    }

    /// "yyyy-MM-dd" 變 "yyyy/MM/dd"
    private func fullDay(_ iso: String) -> String {
        return String(iso.prefix(10)).replacingOccurrences(of: "-", with: "/")
    }
}

/// 展開明細用：同一個字級、左右只差字重，跟著系統字級放大
struct FixedChargeFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight

    init(size: CGFloat, weight: Font.Weight) {
        self._size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(Font.system(size: size, weight: weight))
    }
}
