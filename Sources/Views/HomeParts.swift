// 角色：首頁中段的零件（定案款 H2）：走勢細線、「今日花費｜發薪前可使用」兩張小卡、今日記帳列、儲蓄目標。
// 版面原則：預設字級左右並排；數字太長或字級太大就改上下排，不擠、不裁、詞不從中間折開。
import SwiftUI
import UIKit

// MARK: - 走勢細線

/// 融在極光裡的近 30 日走勢線。曲線用單調三次插值：看起來圓滑，但不會畫超過實際數值
struct HomeSparkline: View {
    let spark: HomeSpark

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            plot(in: proxy.size)
        }
        .frame(height: 36)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let first: String = Formats.money(spark.values.first)
        let last: String = Formats.money(spark.values.last)
        return "近 \(spark.values.count) 日" + spark.name + "走勢，由 " + first + " 元至 " + last + " 元"
    }

    private func points(in size: CGSize) -> [CGPoint] {
        let axis: (bottom: Double, span: Double) = HomeAxis.range(values: spark.values, current: spark.values.last ?? 0, padding: 0)
        let top: CGFloat = 6
        let bottom: CGFloat = size.height - 5
        // 右端留 14 給末端圓點與光暈
        let width: CGFloat = max(size.width - 14, 1)
        let last: Int = max(spark.values.count - 1, 1)
        var list: [CGPoint] = []
        for (index, value) in spark.values.enumerated() {
            let ratio: CGFloat = CGFloat((value - axis.bottom) / axis.span)
            list.append(CGPoint(x: width * CGFloat(index) / CGFloat(last), y: bottom - ratio * (bottom - top)))
        }
        return list
    }

    private func curve(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard p.count >= 2 else { return path }
        var slopes: [CGFloat] = []
        for i in 0..<(p.count - 1) {
            slopes.append((p[i + 1].y - p[i].y) / max(p[i + 1].x - p[i].x, 0.001))
        }
        var tangents: [CGFloat] = [slopes[0]]
        for i in 1..<max(p.count - 1, 1) {
            tangents.append(slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2)
        }
        tangents.append(slopes[slopes.count - 1])
        for i in 0..<slopes.count {
            if slopes[i] == 0 {
                tangents[i] = 0
                tangents[i + 1] = 0
                continue
            }
            let a: CGFloat = tangents[i] / slopes[i]
            let b: CGFloat = tangents[i + 1] / slopes[i]
            let sum: CGFloat = a * a + b * b
            if sum > 9 {
                let t: CGFloat = 3 / sum.squareRoot()
                tangents[i] = t * a * slopes[i]
                tangents[i + 1] = t * b * slopes[i]
            }
        }
        path.move(to: p[0])
        for i in 0..<slopes.count {
            let h: CGFloat = (p[i + 1].x - p[i].x) / 3
            path.addCurve(
                to: p[i + 1],
                control1: CGPoint(x: p[i].x + h, y: p[i].y + tangents[i] * h),
                control2: CGPoint(x: p[i + 1].x - h, y: p[i + 1].y - tangents[i + 1] * h)
            )
        }
        return path
    }

    private func plot(in size: CGSize) -> some View {
        let list: [CGPoint] = points(in: size)
        let line: Path = curve(list)
        let end: CGPoint = list.last ?? CGPoint.zero
        var area: Path = line
        area.addLine(to: CGPoint(x: end.x, y: size.height))
        area.addLine(to: CGPoint(x: 0, y: size.height))
        area.closeSubpath()
        return ZStack {
            area.fill(LinearGradient(colors: [Theme.wave.opacity(0.30), Theme.wave.opacity(0)], startPoint: .top, endPoint: .bottom))
            line.stroke(Theme.wave, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            Circle()
                .fill(Theme.today.opacity(0.22))
                .frame(width: 17, height: 17)
                .position(end)
            Circle()
                .fill(Theme.today)
                .frame(width: 9, height: 9)
                .position(end)
        }
    }
}

// MARK: - 今日花費｜發薪前可使用

/// 兩張小卡其中一張的內容
private struct HomeCardSlot: Identifiable {
    /// 互換動畫靠它認「同一張卡」
    let id: String
    let label: String
    let amount: Double?
    /// 有值時取代數字（例如「尚無資料」）
    let message: String?
    let detail: String?
    let color: Color
    let spoken: String
}

struct HomePairCards: View {
    /// nil ＝ 沒有今日已花可顯示（舊快照沒有本週資料）
    let spentToday: Double?
    let isSnapshotToday: Bool
    /// 今天金額待補、沒算進今日花費的手機記帳筆數
    let missingToday: Int
    /// 快照日期 "MM/DD"
    let dataDate: String?
    /// 發薪日前可動用（已扣手機未同步記帳）
    let available: Double?
    let days: Int?
    /// 可動用裡已扣掉的固定扣款合計與儲蓄缺口，只用來組說明文字
    let fixedTotal: Double?
    let savingsGap: Double?
    /// 兩張卡整列可用的寬度
    let width: CGFloat
    let narrow: Bool

    /// 左邊那張放哪一個：false＝今日花費（發薪前可使用在右）
    @AppStorage("homeMainShowsPayday") private var showsPayday: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var titleSize: CGFloat = Spec.noteSize
    @ScaledMetric(relativeTo: .title) private var numberSize: CGFloat = 28
    /// 並排時數字最小縮到這個大小，再放不下就改上下排
    @ScaledMetric(relativeTo: .title) private var numberFloor: CGFloat = 23
    @ScaledMetric(relativeTo: .footnote) private var noteSize: CGFloat = Spec.noteSize

    private var gap: CGFloat { return 10 }
    private var inner: CGFloat { return Spec.smallCardPadding }

    var body: some View {
        let slots: [HomeCardSlot] = showsPayday ? [paydaySlot, todaySlot] : [todaySlot, paydaySlot]
        let tooLong: Bool = !fits(spentToday) || !fits(available.map { abs($0) })
        let stacked: Bool = dynamicTypeSize.isAccessibilitySize || (narrow && dynamicTypeSize >= .xxLarge) || tooLong
        let layout: AnyLayout = stacked
            ? AnyLayout(VStackLayout(spacing: gap))
            : AnyLayout(HStackLayout(alignment: .top, spacing: gap))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                ForEach(slots) { (slot: HomeCardSlot) in
                    card(slot, isRight: slot.id == slots[1].id)
                }
            }
            // 兩張卡同高：以內容多的那張為準
            .fixedSize(horizontal: false, vertical: true)
            // 朗讀內容已含在發薪那一張
            if let note = paydayNote {
                Text(note)
                    .font(.system(size: noteSize, weight: .medium))
                    .foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? nil : Motion.swap, value: showsPayday)
    }

    /// 並排時這個金額放得進半寬的卡嗎
    private func fits(_ value: Double?) -> Bool {
        guard let value = value else { return true }
        let font: UIFont = UIFont.monospacedDigitSystemFont(ofSize: numberFloor, weight: .bold)
        let text: NSString = Formats.money(value) as NSString
        // 畫面用圓體，比量測用的系統字略寬
        let needed: CGFloat = text.size(withAttributes: [.font: font]).width * 1.08
        return needed <= (width - gap) / 2 - inner * 2
    }

    private func card(_ slot: HomeCardSlot, isRight: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous)
        let fill = LinearGradient(
            colors: isRight
                ? [Theme.accent.opacity(0.20), Theme.accent.opacity(0.07)]
                : [Color.white.opacity(0.085), Color.white.opacity(0.03)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(slot.label)
                    .font(.system(size: titleSize, weight: .bold))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                // 左卡也放一個看不見的圖示：兩張卡第一行同高，三行才對得齊
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: titleSize, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .opacity(isRight ? 1 : 0)
            }
            if let message = slot.message {
                // 墊一個看不見的數字：這一行跟有金額的那張同高
                ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                    Text("0")
                        .font(.mtNumber(size: numberSize))
                        .hidden()
                    Text(message)
                        .font(.system(size: numberSize * 0.75, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            } else {
                NumberText(value: slot.amount, font: .mtNumber(size: numberSize), color: slot.color)
            }
            if let detail = slot.detail {
                Text(detail)
                    .font(.system(size: noteSize, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(inner)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(fill, in: shape)
        .overlay(shape.strokeBorder(isRight ? Theme.accent.opacity(0.55) : Color.white.opacity(0.08), lineWidth: isRight ? 1.5 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(slot.spoken)
        .accessibilityHidden(isRight)
        // 右卡整張可點：按鈕蓋在上面，左右兩張的畫面結構相同，互換時才會滑過去
        .overlay {
            if isRight {
                Button(action: { showsPayday.toggle() }) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("切換今日花費與發薪前可使用")
                .accessibilityValue(slot.spoken)
            }
        }
    }

    /// 發薪前金額是負數時的說明：只列實際有扣的項目，兩項都沒扣就不顯示
    private var paydayNote: String? {
        guard let value = available, value < 0 else { return nil }
        var items: [String] = []
        if (fixedTotal ?? 0) > 0 { items.append("固定扣款") }
        if (savingsGap ?? 0) > 0 { items.append("儲蓄") }
        if items.isEmpty { return nil }
        return "發薪前金額已扣除" + items.joined(separator: "與")
    }

    private var paydaySlot: HomeCardSlot {
        var label: String = "發薪前可使用"
        var amount: Double? = nil
        var spoken: String = "發薪前可使用尚無資料"
        if let value = available {
            if value < 0 { label = "發薪前不足" }
            amount = abs(value)
            spoken = label + " " + Formats.money(abs(value)) + " 元"
        }
        var detail: String? = nil
        if let n = days {
            detail = "距發薪日 \(n) 天"
            spoken += "，距發薪日 \(n) 天"
        }
        if let note = paydayNote { spoken += "，" + note }
        let message: String? = amount == nil ? "尚無資料" : nil
        return HomeCardSlot(id: "payday", label: label, amount: amount, message: message, detail: detail, color: Theme.text, spoken: spoken)
    }

    private var todaySlot: HomeCardSlot {
        let label: String = "今日花費"
        var spoken: String = label + "尚無資料"
        if let value = spentToday { spoken = label + " " + Formats.money(value) + " 元" }
        // 快照不是今天時，數字只有手機記帳，要交代銀行資料到哪天
        var lines: [String] = []
        if !isSnapshotToday {
            var text: String = "資料日期不明"
            if let date = dataDate { text = "資料日期 " + date }
            lines.append(text)
            spoken += "，" + text
        }
        if missingToday > 0 && spentToday != nil {
            lines.append("金額待補 \(missingToday) 筆")
            spoken += "，金額待補 \(missingToday) 筆，未計入合計"
        }
        let detail: String? = lines.isEmpty ? nil : lines.joined(separator: "\n")
        let message: String? = spentToday == nil ? "尚無資料" : nil
        return HomeCardSlot(id: "today", label: label, amount: spentToday, message: message, detail: detail, color: Theme.today, spoken: spoken)
    }
}

// MARK: - 今日記帳

/// 只列筆數。金額不放在這一列：會跟上面的「今日花費」看成同一個數字；朗讀仍念合計
struct HomeTodayRow: View {
    /// 今日的記帳，新的在前
    let todayEntries: [Entry]
    let action: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 15

    private var countText: String {
        return "今日記帳 \(todayEntries.count) 筆"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Theme.today)
                Text(countText)
                    .font(.system(size: textSize, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.line).frame(height: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("開啟記帳紀錄")
        .accessibilityAction { action() }
    }

    private var spoken: String {
        guard let latest = todayEntries.first else { return countText }
        var text: String = countText
        if todayEntries.count > 1 { text += "，合計 " + Formats.signed(RecentEntries.total(todayEntries)) + " 元" }
        text += "，最新"
        if let time = RecentEntries.clock(latest.createdAt) { text += " " + time }
        if latest.title != "手機記帳" { text += " " + latest.title }
        if latest.isAmountMissing {
            text += "，金額待補"
        } else {
            text += "，" + Formats.money(latest.amount) + " 元"
        }
        return text
    }
}

// MARK: - 儲蓄目標

/// 左進度環、右三行；點開換成完整五項。收合時只有階段的「尚差」，點開後只有目標的「目標尚差」
struct HomeSavingsCard: View {
    let goal: HomeGoalState
    let side: CGFloat

    @State private var expanded: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var titleSize: CGFloat = 14.5
    @ScaledMetric(relativeTo: .footnote) private var noteSize: CGFloat = 13.5
    @ScaledMetric(relativeTo: .body) private var savedSize: CGFloat = Spec.rowAmountSize
    @ScaledMetric(relativeTo: .footnote) private var ringSize: CGFloat = 46

    var body: some View {
        switch goal {
        case .hidden:
            EmptyView()
        case .allReached:
            VStack(alignment: .leading, spacing: 4) {
                Text("儲蓄目標")
                    .font(.system(size: titleSize, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text("目標已全數達成")
                    .font(.system(size: noteSize, weight: .medium))
                    .foregroundStyle(Theme.text2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, side)
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
        case .next(let next):
            Button(action: toggle) {
                content(next)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, side)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(next))
            .accessibilityValue(expanded ? "已展開" : "已收合")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle() }
        }
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { expanded.toggle() }
    }

    private func content(_ next: Snapshot.NextGoal) -> some View {
        let layout: AnyLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        let head: Text = Text("儲蓄目標 ").font(.system(size: titleSize, weight: .bold))
        let name: Text = Text(title(next)).font(.system(size: titleSize, weight: .regular))
        return layout {
            if let pct = next.pct { ring(pct, saved: next.actual ?? 0) }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    (head + name)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                if expanded {
                    fullRows(next)
                } else if let actual = next.actual {
                    savedLine(actual, banks: next.banks)
                    if let step = HomeCalc.milestone(saved: actual, target: next.target) {
                        stageLine(step, saved: actual)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ring(_ pct: Double, saved: Double) -> some View {
        let ratio: Double = min(max(pct / 100, 0), 1)
        // 還沒到 100 就不能四捨五入印成 100%
        let text: String = pct >= 99.5 && pct < 100 ? "99%" : Formats.percent(pct, amount: saved)
        return ZStack {
            Circle().stroke(Theme.line, lineWidth: 5)
            Circle()
                // 很小的進度也要看得到一點
                .trim(from: 0, to: CGFloat(ratio > 0 ? max(ratio, 0.02) : 0))
                .stroke(Theme.save, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(text)
                .font(.mtNumber(size: ringSize * 0.25))
                .foregroundStyle(Theme.save)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 7)
        }
        .padding(3)
        .frame(width: ringSize, height: ringSize)
    }

    private func savedLine(_ actual: Double, banks: [String]) -> some View {
        let amount = HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("累計儲蓄")
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(Theme.save)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            NumberText(value: actual, font: .mtNumber(size: savedSize), color: Theme.save)
        }
        let place: String = banks.joined(separator: "、")
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                amount
                if !place.isEmpty { noteText("・存於" + place).lineLimit(1) }
            }
            VStack(alignment: .leading, spacing: 2) {
                amount
                if !place.isEmpty { noteText("存於" + place).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private func noteText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: noteSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.text2)
            .multilineTextAlignment(.leading)
    }

    /// 已存 0 時「尚差」與下一階段是同一個數字，只寫下一階段。放不下一行時只在「，」後換行
    @ViewBuilder
    private func stageLine(_ step: HomeMilestone, saved: Double) -> some View {
        let reach: String = "下一階段 " + Formats.money(step.goal)
        if saved == 0 {
            noteText(reach)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        } else {
            let need: String = "尚差 " + Formats.money(step.need)
            ViewThatFits(in: .horizontal) {
                noteText(reach + "，" + need).lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    noteText(reach + "，").lineLimit(1).minimumScaleFactor(0.6)
                    noteText(need).lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
    }

    @ViewBuilder
    private func fullRows(_ next: Snapshot.NextGoal) -> some View {
        if let target = next.target { fullRow("目標金額", Formats.money(target)) }
        if let remaining = next.remaining { fullRow("目標尚差", Formats.money(remaining)) }
        if let actual = next.actual {
            fullRow("累計儲蓄", Formats.money(actual))
        }
        if !next.banks.isEmpty { fullRow("存放銀行", next.banks.joined(separator: "、")) }
        if let actual = next.actual, let step = HomeCalc.milestone(saved: actual, target: next.target) {
            fullRow("下一階段", Formats.money(step.goal))
        }
    }

    private func fullRow(_ label: String, _ value: String) -> some View {
        let name: Text = Text(label)
            .font(.system(size: noteSize, weight: .medium))
            .foregroundStyle(Theme.text3)
        let amount: Text = Text(value)
            .font(.system(size: titleSize, weight: .semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                name.lineLimit(1)
                Spacer(minLength: 0)
                amount.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 1) {
                name.lineLimit(1)
                amount
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private func title(_ next: Snapshot.NextGoal) -> String {
        if let label = next.label, !label.isEmpty { return label }
        if let target = next.target {
            // 整千的大數用「萬」
            if target >= 10000 && target.truncatingRemainder(dividingBy: 1000) == 0 {
                return String(format: "%g 萬", target / 10000)
            }
            return Formats.money(target)
        }
        return ""
    }

    /// 收合與展開都念完整內容
    private func spoken(_ next: Snapshot.NextGoal) -> String {
        var text: String = "儲蓄目標 " + title(next)
        // 目標名稱缺的時候 title 是金額，要補單位
        if (next.label ?? "").isEmpty && next.target != nil { text += " 元" }
        var parts: [String] = [text]
        if let actual = next.actual {
            parts.append("累計儲蓄 " + Formats.money(actual) + " 元")
            if !next.banks.isEmpty { parts.append("存於" + next.banks.joined(separator: "、")) }
            if let step = HomeCalc.milestone(saved: actual, target: next.target) {
                if actual == 0 {
                    parts.append("下一階段 " + Formats.money(step.goal) + " 元")
                } else {
                    parts.append("下一階段 " + Formats.money(step.goal) + " 元，尚差 " + Formats.money(step.need) + " 元")
                }
            }
        }
        if let target = next.target { parts.append("目標金額 " + Formats.money(target) + " 元") }
        if let remaining = next.remaining { parts.append("目標尚差 " + Formats.money(remaining) + " 元") }
        if let pct = next.pct { parts.append("進度 " + String(format: "%.1f%%", pct)) }
        return parts.joined(separator: "，")
    }
}
