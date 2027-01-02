// 角色：支出頁「本月」「近三個月」用的圖：累計走勢、分類占比條、三根月份直條、分類對比列。
// 這裡只排版與畫圖；數字由支出頁算好（MonthSpend）傳進來。
import SwiftUI
import Charts

/// 分類固定配色：看名稱決定，不看金額排名，同一類每個月都同色。
/// 每個色塊旁邊一定有分類名稱，不靠顏色分辨
enum SpendPalette {
    static func category(_ name: String) -> Color {
        switch name {
        case "房租": return rgb(0x8A6FE0)
        case "餐飲": return rgb(0x199E70)
        case "交通": return rgb(0x3987E5)
        case "日用": return rgb(0x2FA3A8)
        case "訂閱": return rgb(0xC565C7)
        case "其他", "未分類": return rgb(0x66739C)
        default:
            // 沒指定的分類落在藍色系；hashValue 每次開 App 都不同，所以自己加總字碼
            let blues: [UInt32] = [0xC7DEFF, 0x7AB2FF, 0x6894D6, 0x5678B0]
            var seed: Int = 0
            for scalar in name.unicodeScalars { seed += Int(scalar.value) }
            return rgb(blues[seed % blues.count])
        }
    }

    private static func rgb(_ hex: UInt32) -> Color {
        return Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - 累計走勢

/// 選定月份是實線加面積，前一個月是虛線
struct SpendCumulativeChart: View {
    let current: [SpendCumulativePoint]
    /// 前一個月沒有逐日資料就是空陣列
    let previous: [SpendCumulativePoint]
    /// 橫軸右端是幾號
    let lastDay: Int
    let currentName: String
    let previousName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            chart
                .frame(height: 112)
                // 軸上的小字放太大會互相蓋住；完整數字在卡片上方與朗讀裡
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
            legend
                .accessibilityHidden(true)
        }
    }

    private var chart: some View {
        Chart {
            ForEach(previous) { (p: SpendCumulativePoint) in
                LineMark(x: .value("日", p.day), y: .value("累計", p.total), series: .value("月份", "previous"))
                    // 0.9 是對卡片底仍有 3:1 的最暗值附近（實算 3.19:1）
                    .foregroundStyle(Theme.stale.opacity(0.9))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
            ForEach(current) { (p: SpendCumulativePoint) in
                AreaMark(x: .value("日", p.day), y: .value("累計", p.total))
                    .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.34), Theme.accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("日", p.day), y: .value("累計", p.total), series: .value("月份", "current"))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 3.5, lineJoin: .round))
            }
            if let end = current.last {
                PointMark(x: .value("日", end.day), y: .value("累計", end.total))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(90)
            }
        }
        .chartLegend(.hidden)
        .chartXScale(domain: 1...max(lastDay, 2))
        .chartXAxis {
            AxisMarks(values: [1, 10, 20, max(lastDay, 2)]) { (value: AxisValue) in
                // 頭尾的字往圖內靠，才不會被切掉
                AxisValueLabel(anchor: anchor(for: value.as(Int.self) ?? 1)) {
                    Text("\(value.as(Int.self) ?? 1) 日")
                        .font(.caption2)
                        .foregroundStyle(Theme.text3)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { (value: AxisValue) in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    Text(axisAmount(value.as(Double.self) ?? 0))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func anchor(for day: Int) -> UnitPoint {
        if day <= 1 { return .topLeading }
        if day >= max(lastDay, 2) { return .topTrailing }
        return .top
    }

    /// "5,000"、"1 萬"、"1.5 萬"
    private func axisAmount(_ value: Double) -> String {
        if abs(value) < 10000 { return Formats.signed(value) }
        let units: Double = value / 10000
        if units == units.rounded() { return "\(Int(units)) 萬" }
        return String(format: "%.1f 萬", units)
    }

    private var spoken: String {
        var text: String = currentName + "累計支出走勢"
        if let end = current.last { text += "，至 \(end.day) 日 " + Formats.money(end.total) + " 元" }
        if !previous.isEmpty { text += "，對照" + previousName }
        return text
    }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                legendItem(currentName, dashed: false)
                if !previous.isEmpty { legendItem(previousName, dashed: true) }
            }
            VStack(alignment: .leading, spacing: 4) {
                legendItem(currentName, dashed: false)
                if !previous.isEmpty { legendItem(previousName, dashed: true) }
            }
        }
    }

    private func legendItem(_ name: String, dashed: Bool) -> some View {
        HStack(spacing: 6) {
            Path { (path: inout Path) in
                path.move(to: CGPoint(x: 0, y: 2))
                path.addLine(to: CGPoint(x: 18, y: 2))
            }
            .stroke(dashed ? Theme.stale.opacity(0.9) : Theme.accent, style: StrokeStyle(lineWidth: dashed ? 1.5 : 3.5, dash: dashed ? [5, 3] : []))
            .frame(width: 18, height: 4)
            Text(name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
    }
}

// MARK: - 分類占比條

struct SpendShareBar: View {
    /// 金額大到小；只放正數
    let items: [MonthCategorySpend]

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            HStack(spacing: 2) {
                ForEach(items) { (item: MonthCategorySpend) in
                    Rectangle()
                        .fill(SpendPalette.category(item.name))
                        .frame(width: width(item, in: proxy.size.width))
                }
            }
        }
        .frame(height: 14)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func width(_ item: MonthCategorySpend, in full: CGFloat) -> CGFloat {
        let sum: Double = items.reduce(0) { (total: Double, c: MonthCategorySpend) -> Double in total + c.amount }
        if sum <= 0 { return 0 }
        let usable: CGFloat = max(0, full - CGFloat(items.count - 1) * 2)
        // 很小的分類至少看得到一點
        return max(3, usable * CGFloat(item.amount / sum))
    }
}

// MARK: - 三根月份直條

struct SpendMonthColumn: Identifiable {
    /// "yyyy-MM"
    let id: String
    /// "12 月"
    let label: String
    /// 朗讀用的完整月份
    let spokenLabel: String
    let amount: Double
    /// "截至 1/2"；過完的月份是 nil
    let note: String?
    let color: Color
}

/// 點一根就去看那個月
struct SpendMonthColumns: View {
    let columns: [SpendMonthColumn]
    let onSelect: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    /// 直條上方金額那一行的高度
    @ScaledMetric(relativeTo: .body) private var amountHeight: CGFloat = 24

    /// 最高那根直條的高度
    private static let barMax: CGFloat = 96

    private var peak: Double {
        return max(columns.map { (c: SpendMonthColumn) -> Double in c.amount }.max() ?? 0, 1)
    }

    var body: some View {
        // 大字級三欄放不下，改成一月一列的橫條
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) {
                ForEach(columns) { (column: SpendMonthColumn) in
                    button(column) { row(column) }
                }
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                ForEach(columns) { (column: SpendMonthColumn) in
                    button(column) { tall(column) }
                }
            }
        }
    }

    private func button<Label: View>(_ column: SpendMonthColumn, @ViewBuilder label: () -> Label) -> some View {
        var spoken: String = column.spokenLabel + "，支出 " + Formats.money(column.amount) + " 元"
        if let note = column.note { spoken += "，" + note }
        let content: Label = label()
        return Button(action: { onSelect(column.id) }) {
            content
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(scale: 0.97))
        .accessibilityLabel(spoken)
        .accessibilityHint("開啟該月支出")
    }

    private func tall(_ column: SpendMonthColumn) -> some View {
        VStack(spacing: 4) {
            // 金額與直條固定總高、靠下：下面的月份換不換行，三根直條的底都對齊
            VStack(spacing: 4) {
                amountText(column.amount)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(column.color)
                    .frame(maxWidth: 48)
                    .frame(height: max(2, SpendMonthColumns.barMax * CGFloat(max(column.amount, 0) / peak)))
            }
            .frame(height: SpendMonthColumns.barMax + 4 + amountHeight, alignment: .bottom)
            monthLine(column)
        }
    }

    /// 月份與「截至」同一行；欄寬放不下才分兩行
    private func monthLine(_ column: SpendMonthColumn) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                monthName(column.label)
                if let note = column.note { monthNote(note) }
            }
            .fixedSize()
            VStack(spacing: 0) {
                monthName(column.label)
                if let note = column.note { monthNote(note) }
            }
        }
    }

    private func monthName(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func monthNote(_ text: String) -> some View {
        Text(text)
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.text3)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func row(_ column: SpendMonthColumn) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(column.label)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.text2)
            amountText(column.amount)
            SpendRatioLine(ratio: column.amount / peak, color: column.color, height: 10)
            if let note = column.note {
                Text(note)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.text3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func amountText(_ value: Double) -> some View {
        Text(Formats.signed(value))
            .specFont(.rowAmount)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// 一條沒有底軌的橫條；金額不是正數就不畫
struct SpendRatioLine: View {
    let ratio: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            Capsule()
                .fill(color)
                .frame(width: ratio > 0 ? max(3, proxy.size.width * CGFloat(min(ratio, 1))) : 0)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - 分類對比

/// 分類對比裡的一個月
struct SpendCompareCell: Identifiable {
    /// "yyyy-MM"
    let id: String
    let label: String
    let spokenLabel: String
    let amount: Double
    let color: Color
    /// 有逐筆明細或手機記帳才點得進去
    let canOpen: Bool
}

struct SpendCompareRow: View {
    let name: String
    /// 舊到新
    let cells: [SpendCompareCell]
    /// 全部分類共用的比例尺
    let peak: Double
    let isExpanded: Bool
    /// 只有合計、沒有逐筆明細的月份名
    let lackingMonths: [String]
    let toggle: () -> Void
    let open: (String) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 58
    /// 右側金額欄寬度
    @ScaledMetric(relativeTo: .body) private var latestWidth: CGFloat = 64
    @ScaledMetric(relativeTo: .body) private var latestSize: CGFloat = Spec.rowAmountSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                header
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.98))
            .accessibilityLabel(spoken)
            .accessibilityValue(isExpanded ? "已展開" : "已收合")
            .accessibilityHint(isExpanded ? "收合各月金額" : "展開各月金額")

            if isExpanded {
                detail
                    .transition(.opacity)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var header: some View {
        if typeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    nameText
                    Spacer(minLength: 0)
                    chevron
                }
                latest(alignment: .leading)
                bars
            }
        } else {
            HStack(spacing: 10) {
                nameText
                    .frame(width: min(nameWidth, 84), alignment: .leading)
                bars
                    .frame(maxWidth: .infinity)
                latest(alignment: .trailing)
                    .frame(width: min(latestWidth, 84), alignment: .trailing)
                chevron
            }
        }
    }

    private var nameText: some View {
        Text(name)
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private var chevron: some View {
        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.accent)
    }

    private var bars: some View {
        VStack(spacing: 3) {
            ForEach(cells) { (cell: SpendCompareCell) in
                SpendRatioLine(ratio: cell.amount / peak, color: cell.color, height: 4)
            }
        }
    }

    /// 最新一個月的金額，上方小字寫是哪個月
    private func latest(alignment: HorizontalAlignment) -> some View {
        let value: Double = cells.last?.amount ?? 0
        // 當月還是 0 時放輕，才不會像資料不見
        let isZero: Bool = value.rounded() == 0
        let ink: Color = isZero ? Theme.text3 : Theme.text
        let weight: Font.Weight = isZero ? .regular : .semibold
        return VStack(alignment: alignment, spacing: 0) {
            Text(cells.last?.label ?? "")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
            Text(Formats.signed(value))
                .font(.mtNumber(size: latestSize, weight: weight))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var spoken: String {
        let parts: [String] = cells.map { (cell: SpendCompareCell) -> String in
            cell.spokenLabel + " " + Formats.money(cell.amount) + " 元"
        }
        return name + "，" + parts.joined(separator: "，")
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 橫排要三格的字與箭頭都完整放得下，否則改直排
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { cellList }
                VStack(spacing: 8) { cellList }
            }
            if !lackingMonths.isEmpty {
                lackingNote
            }
        }
    }

    private var cellList: some View {
        ForEach(cells) { (cell: SpendCompareCell) in
            cellView(cell)
        }
    }

    private var lackingNote: some View {
        let names: String = lackingMonths.joined(separator: "、")
        return ViewThatFits(in: .horizontal) {
            Text(names + "無逐筆明細").lineLimit(1)
            VStack(alignment: .leading, spacing: 0) {
                Text(names)
                Text("無逐筆明細")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Theme.text3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names + "無逐筆明細")
    }

    @ViewBuilder
    private func cellView(_ cell: SpendCompareCell) -> some View {
        let spokenCell: String = cell.spokenLabel + " " + Formats.money(cell.amount) + " 元"
        if cell.canOpen {
            Button(action: { open(cell.id) }) {
                cellBody(cell)
            }
            .buttonStyle(PressableStyle(scale: 0.97))
            .accessibilityLabel(spokenCell)
            .accessibilityHint("開啟明細")
        } else {
            cellBody(cell)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenCell)
        }
    }

    private func cellBody(_ cell: SpendCompareCell) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(cell.color)
                    .frame(width: 8, height: 8)
                Text(cell.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
                    .fixedSize()
                // 點得進去的格子多一個箭頭
                if cell.canOpen {
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.accent)
                }
            }
            Text(Formats.signed(cell.amount))
                .specFont(.rowAmount)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(Theme.frame, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .contentShape(Rectangle())
    }
}
