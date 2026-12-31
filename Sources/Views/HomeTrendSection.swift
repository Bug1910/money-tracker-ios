// 角色：首頁「資產走勢」。當月月初至今的一條折線，下面三個數字（月初、目前、本月變化）。
// 資料由 BudgetCalc.swift 的 HomeCalc.assetTrend 整理好。折線用直線段相連，不會畫超出實際數值。
import SwiftUI

struct HomeTrendSection: View {
    let trend: AssetTrend
    /// 對帳未通過：只留標題
    let hidesAmounts: Bool
    let side: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 18
    @ScaledMetric(relativeTo: .footnote) private var noteSize: CGFloat = 13
    @ScaledMetric(relativeTo: .caption) private var axisSize: CGFloat = 12
    @ScaledMetric(relativeTo: .title3) private var numberSize: CGFloat = 21

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if hidesAmounts {
                Text("金額暫不顯示")
                    .font(.system(size: noteSize, weight: .medium))
                    .foregroundStyle(Theme.text3)
            } else {
                chart
                axis
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                    .padding(.top, 6)
                figures
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, side)
        .padding(.vertical, 16)
        .background(Theme.card)
    }

    private var header: some View {
        let title: Text = Text("資產走勢")
            .font(.system(size: titleSize, weight: .bold))
            .foregroundStyle(Theme.text)
        let name: Text = Text(trend.name)
            .font(.system(size: noteSize, weight: .medium))
            .foregroundStyle(Theme.text3)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                title.lineLimit(1)
                Spacer(minLength: 12)
                name.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 2) {
                title.fixedSize(horizontal: false, vertical: true)
                name.fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - 折線

    private var chart: some View {
        GeometryReader { (proxy: GeometryProxy) in
            plot(in: proxy.size)
        }
        .frame(height: 132)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("月初至" + trend.lastLabel + trend.name + "走勢，由 " + Formats.money(trend.first) + " 元至 " + Formats.money(trend.current) + " 元")
    }

    /// 每一天的座標；只有一天時畫在右端
    private func coordinates(in size: CGSize) -> [CGPoint] {
        let values: [Double] = trend.points.map { $0.value }
        let low: Double = values.min() ?? 0
        let high: Double = values.max() ?? 0
        let pad: Double = max((high - low) * 0.15, 1)
        let bottom: Double = low - pad
        let span: Double = high + pad - bottom
        // 左右各留 5，端點圓點才不會被切
        let width: CGFloat = max(size.width - 10, 0)
        var list: [CGPoint] = []
        for (index, value) in values.enumerated() {
            let ratio: CGFloat = values.count > 1 ? CGFloat(index) / CGFloat(values.count - 1) : 1
            let y: CGFloat = size.height * CGFloat(1 - (value - bottom) / span)
            list.append(CGPoint(x: 5 + ratio * width, y: y))
        }
        return list
    }

    private func plot(in size: CGSize) -> some View {
        let points: [CGPoint] = coordinates(in: size)
        var line = Path()
        var area = Path()
        if let first = points.first, let last = points.last {
            line.move(to: first)
            for point in points.dropFirst() { line.addLine(to: point) }
            area.addPath(line)
            area.addLine(to: CGPoint(x: last.x, y: size.height))
            area.addLine(to: CGPoint(x: first.x, y: size.height))
            area.closeSubpath()
        }
        let end: CGPoint = points.last ?? CGPoint.zero
        return ZStack {
            area.fill(Theme.today.opacity(0.08))
            line.stroke(Theme.today, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            Circle()
                .fill(Theme.today)
                .frame(width: 10, height: 10)
                .position(end)
        }
    }

    private var axis: some View {
        HStack {
            if trend.points.count > 1 { Text("月初") }
            Spacer(minLength: 4)
            Text(trend.lastLabel)
        }
        .overlay {
            GeometryReader { (proxy: GeometryProxy) in
                middleLabel(in: proxy.size)
            }
        }
        .font(.system(size: axisSize, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(Theme.text3)
        .lineLimit(1)
        .accessibilityHidden(true)
    }

    /// 「月中」只標在 15 日那一點的正下方；資料還沒到 15 日，或會碰到兩端的字就不標
    @ViewBuilder
    private func middleLabel(in size: CGSize) -> some View {
        if let index = trend.points.firstIndex(where: { (p: AssetPoint) -> Bool in p.key.hasSuffix("-15") }), trend.points.count > 1 {
            // x 與 coordinates(in:) 同一個算法
            let ratio: CGFloat = CGFloat(index) / CGFloat(trend.points.count - 1)
            let x: CGFloat = 5 + ratio * max(size.width - 10, 0)
            // 字寬用「字數 × 字級」高估
            let half: CGFloat = axisSize
            let leftEdge: CGFloat = axisSize * 2 + 8
            let rightEdge: CGFloat = size.width - axisSize * CGFloat(trend.lastLabel.count) - 8
            if x - half >= leftEdge && x + half <= rightEdge {
                Text("月中")
                    .fixedSize()
                    .position(x: x, y: size.height / 2)
            }
        }
    }

    // MARK: - 三個數字

    private var changeText: String {
        let value: Double = trend.change.rounded()
        if value > 0 { return "+" + Formats.money(value) }
        if value < 0 { return "−" + Formats.money(-value) }
        return "0"
    }

    private var figures: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stackedFigures
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        figure("月初", Formats.money(trend.first), color: Theme.text, alignment: .leading)
                        Spacer(minLength: 8)
                        figure("目前", Formats.money(trend.current), color: Theme.text, alignment: .center)
                        Spacer(minLength: 8)
                        figure(trend.changeLabel, changeText, color: Theme.today, alignment: .trailing)
                    }
                    stackedFigures
                }
            }
        }
    }

    private var stackedFigures: some View {
        VStack(alignment: .leading, spacing: 8) {
            figure("月初", Formats.money(trend.first), color: Theme.text, alignment: .leading)
            figure("目前", Formats.money(trend.current), color: Theme.text, alignment: .leading)
            figure(trend.changeLabel, changeText, color: Theme.today, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figure(_ label: String, _ value: String, color: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label)
                .font(.system(size: noteSize, weight: .semibold))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
            Text(value)
                .font(.mtNumber(size: numberSize))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
    }
}
