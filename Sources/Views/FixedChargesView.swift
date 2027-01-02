// 角色：固定扣款清單（支出頁第三個切換，定案款 D3）。
// 上面一張合計卡：每月預計扣款、發薪日前待扣、已扣／待扣進度條、待核對的入口；
// 下面依「待扣／已扣／年繳」分三張卡。單列長什麼樣寫在 FixedChargeRows.swift。
// 只回傳內容本身，捲動容器由支出頁提供。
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

    /// 尚未扣的月繳項目，下次扣款日由近到遠；沒有日期的排最後
    private var pending: [Snapshot.FixedCharge] {
        let open: [Snapshot.FixedCharge] = charges.filter { (c: Snapshot.FixedCharge) -> Bool in !c.isYearly && !c.paid }
        return ordered(open, newestFirst: false) { (c: Snapshot.FixedCharge) -> String in c.nextDate ?? "9999-99-99" }
    }

    /// 已扣的月繳項目，實扣日由近到遠（最近扣的在最上面）；沒有日期的排最後
    private var done: [Snapshot.FixedCharge] {
        let paid: [Snapshot.FixedCharge] = charges.filter { (c: Snapshot.FixedCharge) -> Bool in !c.isYearly && c.paid }
        return ordered(paid, newestFirst: true) { (c: Snapshot.FixedCharge) -> String in c.lastDate ?? "" }
    }

    /// 年繳，下次扣款日由近到遠；沒有日期的排最後
    private var yearly: [Snapshot.FixedCharge] {
        let all: [Snapshot.FixedCharge] = charges.filter { (c: Snapshot.FixedCharge) -> Bool in c.isYearly }
        return ordered(all, newestFirst: false) { (c: Snapshot.FixedCharge) -> String in c.nextDate ?? "9999-99-99" }
    }

    /// 依日期字串排序。同一天的維持電腦端給的順序（sorted 不保證穩定，所以把原序號也拿來比）
    private func ordered(_ items: [Snapshot.FixedCharge], newestFirst: Bool, by key: (Snapshot.FixedCharge) -> String) -> [Snapshot.FixedCharge] {
        let numbered: [(offset: Int, date: String, charge: Snapshot.FixedCharge)] = items.enumerated().map { (pair: (offset: Int, element: Snapshot.FixedCharge)) -> (offset: Int, date: String, charge: Snapshot.FixedCharge) in
            (offset: pair.offset, date: key(pair.element), charge: pair.element)
        }
        let sorted = numbered.sorted { (a: (offset: Int, date: String, charge: Snapshot.FixedCharge), b: (offset: Int, date: String, charge: Snapshot.FixedCharge)) -> Bool in
            if a.date != b.date { return newestFirst ? a.date > b.date : a.date < b.date }
            return a.offset < b.offset
        }
        return sorted.map { (item: (offset: Int, date: String, charge: Snapshot.FixedCharge)) -> Snapshot.FixedCharge in item.charge }
    }

    /// 與列上標籤、事項頁入口列同一個判斷（reviewLabel），項數才會一致。順序照畫面由上到下
    private var mismatched: [Snapshot.FixedCharge] {
        let shown: [Snapshot.FixedCharge] = pending + done + yearly
        return shown.filter { (c: Snapshot.FixedCharge) -> Bool in c.reviewLabel != nil }
    }

    /// 只加有「多扣／少扣」的金額差，合計才等於各列明細相加
    private var differenceTotal: Double {
        var sum: Double = 0
        for charge in mismatched {
            sum += charge.amountDifference ?? 0
        }
        return sum
    }

    /// 進度條的已扣占比：月繳的設定金額裡已扣掉的部分（與上面的每月預計扣款同一種數字）。沒有金額是 nil
    private var paidShare: Double? {
        var paidSum: Double = 0
        for charge in done {
            paidSum += charge.amount ?? 0
        }
        var openSum: Double = 0
        for charge in pending {
            openSum += charge.amount ?? 0
        }
        let total: Double = paidSum + openSum
        guard total > 0 else { return nil }
        return paidSum / total
    }

    /// 今天到下次發薪日之間還沒扣的項目名稱（依扣款日）
    private var dueTitles: [String] {
        guard let payday: String = snapshot.liquid?.nextPayday,
              let limit: Int = Formats.daysFromToday(payday) else { return [] }
        var titles: [String] = []
        for charge in pending {
            guard let next: String = charge.nextDate,
                  let days: Int = Formats.daysFromToday(next) else { continue }
            if days >= 0 && days <= limit { titles.append(charge.title) }
        }
        return titles
    }

    var body: some View {
        if charges.isEmpty {
            Text("尚無固定扣款資料")
                .foregroundStyle(Theme.text2)
                .mtCard()
                .padding(.horizontal, 16)
                .padding(.top, Spec.cardGap)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                summaryBlock
                VStack(alignment: .leading, spacing: Spec.cardGap) {
                    group("待扣", pending)
                    group("已扣", done)
                    group("年繳", yearly)
                    checkedNote
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - 合計

    private var summaryBlock: some View {
        VStack(alignment: .leading, spacing: Spec.cardGap) {
            VStack(alignment: .leading, spacing: 2) {
                monthlyHeading
                Text(Formats.money(monthlyTotal))
                    .specFont(.amount)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .accessibilityElement(children: .combine)

            // 金額用電腦端算好的數字，App 不自己推算發薪期
            if let due: Double = snapshot.liquid?.fixedOutflowsTotal {
                dueBlock(due)
            }
            if let share: Double = paidShare {
                progressBlock(share)
            }
            if !mismatched.isEmpty {
                mismatchEntry
            }
        }
        .mtCard()
        .padding(.horizontal, 16)
        .padding(.top, Spec.cardGap)
        .padding(.bottom, Spec.cardGap)
        .background {
            AuroraBackground(fadeTop: true, waveOpacity: Spec.dimmedWaveOpacity)
        }
    }

    /// 標題與說明同一行，放不下才上下排
    private var monthlyHeading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                label("每月預計扣款", .sectionTitle)
                    .lineLimit(1)
                Spacer(minLength: 0)
                label("含估計・不含年繳", .note, color: Theme.text3)
                    .lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                label("每月預計扣款", .sectionTitle)
                label("含估計・不含年繳", .note, color: Theme.text3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func dueBlock(_ due: Double) -> some View {
        let titles: [String] = dueTitles
        return VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    label("發薪日前待扣", .sectionTitle)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    dueNumber(due)
                }
                VStack(alignment: .leading, spacing: 2) {
                    label("發薪日前待扣", .sectionTitle)
                    dueNumber(due)
                }
            }
            if !titles.isEmpty {
                dueNames(titles)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func dueNumber(_ due: Double) -> some View {
        Text(Formats.money(due))
            .specFont(.rowAmount)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    /// 放不下時在頓號後面換行，名稱不從中間折開
    private func dueNames(_ titles: [String]) -> some View {
        let shown: [String] = Array(titles.prefix(2))
        let tail: String = titles.count > 2 ? " 等 \(titles.count) 項" : ""
        let whole: String = shown.joined(separator: "、") + tail
        return ViewThatFits(in: .horizontal) {
            label(whole, .note, color: Theme.text3)
                .lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown.indices, id: \.self) { (index: Int) in
                    label(shown[index] + (index == shown.count - 1 ? tail : "、"), .note, color: Theme.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 已扣（藍）／待扣（底軌），圖例帶項數（跟下面兩組標題同一個來源）；朗讀由各組標題負責
    private func progressBlock(_ share: Double) -> some View {
        let paidText: String = "已扣 \(done.count) 項"
        let openText: String = "待扣 \(pending.count) 項"
        return VStack(alignment: .leading, spacing: 6) {
            AnimatedBar(ratio: share)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    legend(paidText, Theme.accent)
                    legend(openText, Theme.line)
                }
                VStack(alignment: .leading, spacing: 2) {
                    legend(paidText, Theme.accent)
                    legend(openText, Theme.line)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule()
                .fill(color)
                .frame(width: 14, height: 3)
            label(text, .note, color: Theme.text3)
                .lineLimit(1)
        }
    }

    // MARK: - 分組

    @ViewBuilder
    private func group(_ title: String, _ items: [Snapshot.FixedCharge]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    label(title, .sectionTitle)
                    Spacer(minLength: 0)
                    label("\(items.count) 項", .note, color: Theme.text3)
                }
                .padding(.bottom, 2)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                ForEach(items) { (charge: Snapshot.FixedCharge) in
                    VStack(alignment: .leading, spacing: 0) {
                        if charge.id != items.first?.id {
                            separator
                        }
                        FixedChargeRow(charge: charge, isOpen: expanded.contains(charge.id)) {
                            toggle(charge.id)
                        }
                    }
                    .id(charge.id)
                }
            }
            .mtCard()
        }
    }

    // MARK: - 待核對入口（在合計卡裡）

    private var mismatchEntry: some View {
        let title: String = "待核對 \(mismatched.count) 項"
        let total: Double = differenceTotal
        var totalText: String = ""
        if total != 0 {
            totalText = (total < 0 ? "合計少扣 " : "合計多扣 ") + Formats.money(abs(total))
        }
        let shape = RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous)
        return Button {
            showFirstMismatch()
        } label: {
            HStack(spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        label(title, .note)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if !totalText.isEmpty {
                            label(totalText, .note, color: Theme.tagText)
                                .lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        label(title, .note)
                        if !totalText.isEmpty {
                            label(totalText, .note, color: Theme.tagText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.tagText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spec.smallCardPadding)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Theme.frame, in: shape)
            .overlay(shape.strokeBorder(Theme.line, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.98))
        .accessibilityHint("展開首筆待核對項目")
    }

    @ViewBuilder
    private var checkedNote: some View {
        if !snapshot.fixedChargesCheckedAt.isEmpty {
            label("核對日期 " + Formats.shortDate(snapshot.fixedChargesCheckedAt), .note, color: Theme.text3)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    // MARK: - 共用零件

    private var separator: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func label(_ text: String, _ level: SpecText, color: Color = Theme.text) -> some View {
        Text(text)
            .monospacedDigit()
            .specFont(level)
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
    }

    // MARK: - 展開與捲動

    private var expandAnimation: Animation? {
        return reduceMotion ? nil : Motion.segmentSwitch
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
            withAnimation(reduceMotion ? nil : Motion.chartSwitch) { proxy.scrollTo(id, anchor: anchor) }
        }
    }
}
