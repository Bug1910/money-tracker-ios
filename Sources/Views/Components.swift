// 角色：各畫面共用的小零件（色票、空狀態、橫條、金額列、標籤膠囊）。
// 放這裡是為了讓首頁／分類／帳款不要各寫一份同樣的東西。
// 顏色全部來自 Assets.xcassets 的 Color Set（淺色／深色各一組，DESIGN_v2 第 8 節 WCAG 實算），程式只用名字。
import SwiftUI

/// DESIGN_v2 色票。名字對應 Assets.xcassets/<name>.colorset
enum Theme {
    /// 主文字、大數字
    static let text = Color("mt_text")
    /// 日期、備註
    static let text2 = Color("mt_text2")
    /// 分隔線、膠囊框
    static let line = Color("mt_line")
    /// 狀態：正常
    static let ok = Color("mt_ok")
    /// 狀態：接近上限
    static let warn = Color("mt_warn")
    /// 狀態：已超支／不足／對帳未通過
    static let over = Color("mt_over")
    /// 資料過期、帳戶未更新（中性灰）
    static let stale = Color("mt_stale")
    /// 可點的文字、箭頭、主要按鈕底
    static let accent = Color("mt_accent")
    /// 近三個月長條圖的三階藍（不透明）：序號越大對比越高，給越新的月份
    static let bar1 = Color("mt_bar1")
    static let bar2 = Color("mt_bar2")
    static let bar3 = Color("mt_bar3")
    /// 主要按鈕上的字（深色模式是深色，白字對 accent 不合格）
    static let onAccent = Color("mt_on_accent")
    /// v6：頁面底色（深色近黑、淺色淡灰）
    static let bg = Color("mt_bg")
    /// v6：卡片底色（比頁面高一階）
    static let card = Color("mt_card")

    /// 圓餅各段顏色：同一個藍色由深到淺，最後一個灰色給「其他」（不靠顏色分辨，旁邊一定有文字清單）
    static func slice(_ index: Int) -> Color {
        let steps: [Double] = [1.0, 0.78, 0.6, 0.45, 0.32]
        if index < steps.count { return accent.opacity(steps[index]) }
        return stale.opacity(0.6)
    }
}

extension View {
    /// v6 卡片：圓角 20、比底色高一階、細框線，無陰影無漸層
    func mtCard(vertical: CGFloat = 16) -> some View {
        self
            .padding(.horizontal, 16)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.line.opacity(0.18), lineWidth: 1)
            )
    }
}

/// 按下去會微縮的彈性按鈕（尊重「減少動態效果」）
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 長條進場動畫：第一次出現時從 0 長到 ratio；ratio 變了也會順著動。有值時至少寬 8，金額很小也看得到
struct AnimatedBar: View {
    let ratio: Double
    var color: Color = Theme.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) -> AnyView in
            let width: CGFloat = shown > 0 ? max(8, proxy.size.width * CGFloat(min(shown, 1))) : 0
            return AnyView(
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line.opacity(0.18))
                    Capsule().fill(color).frame(width: width)
                }
            )
        }
        .frame(height: 8)
        .accessibilityHidden(true)
        .onAppear { update() }
        .onChange(of: ratio) { (_: Double, _: Double) in update() }
    }

    private func update() {
        if reduceMotion {
            shown = ratio
        } else {
            withAnimation(.easeOut(duration: 0.7)) { shown = ratio }
        }
    }
}

enum Palette {
    static func color(for status: BudgetStatus) -> Color {
        switch status {
        case .ok: return Theme.ok
        case .warn: return Theme.warn
        case .over: return Theme.over
        }
    }

    static func label(for status: BudgetStatus) -> String {
        switch status {
        case .ok: return "正常"
        case .warn: return "接近上限"
        case .over: return "已超出"
        }
    }
}

enum EmptyKind {
    case noFolder
    case loading
    case notFound
}

/// 還沒讀到快照時各分頁顯示的畫面：未選資料來源／讀取中／找不到資料檔三種
struct EmptyStateView: View {
    let kind: EmptyKind
    let openSettings: () -> Void
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            switch kind {
            case .noFolder:
                Image(systemName: "folder.badge.questionmark").font(.largeTitle)
                Text("尚未選擇資料來源").font(.headline)
                Button("選擇資料來源", action: openSettings)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .foregroundStyle(Theme.onAccent)
            case .loading:
                ProgressView()
                Text("讀取中").font(.headline)
            case .notFound:
                Image(systemName: "doc.questionmark").font(.largeTitle)
                Text("找不到資料檔").font(.headline)
                Text("請確認資料來源正確，且電腦端已產生資料檔")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                HStack {
                    Button("重新讀取", action: retry)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .foregroundStyle(Theme.onAccent)
                    Button("設定", action: openSettings)
                        .buttonStyle(.bordered)
                        .tint(Theme.accent)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

/// 一條水平比例條：ratio 0～1
struct RatioBar: View {
    let ratio: Double
    let color: Color

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) -> AnyView in
            let clamped: Double = min(max(ratio, 0), 1)
            let width: CGFloat = proxy.size.width * CGFloat(clamped)
            return AnyView(
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.15))
                    Capsule().fill(color).frame(width: width)
                }
            )
        }
        .frame(height: 8)
    }
}

/// 金額＋標題的一行
struct AmountRow: View {
    let title: String
    let amount: Double?
    var emphasize: Bool = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(Formats.money(amount))
                .font(emphasize ? .headline.monospacedDigit() : .body.monospacedDigit())
        }
    }
}

/// 2～4 字類型標籤膠囊：1pt line 色框、無底色（DESIGN_v2 第 7 節）
struct TagCapsule: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(
                Capsule().stroke(Theme.line, lineWidth: 1)
            )
    }
}

/// 狀態標籤：底色＝狀態色 15%，字＝狀態色
struct StatusCapsule: View {
    let status: BudgetStatus

    var body: some View {
        Text(Palette.label(for: status))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.color(for: status))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Palette.color(for: status).opacity(0.15))
            .clipShape(Capsule())
    }
}

// MARK: - 首頁零件

/// 數值改變時的共同曲線（0.6 秒）
enum Motion {
    static let valueChange: Animation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.6)

    static func ringEntrance(delay: Double) -> Animation {
        return Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.9).delay(delay)
    }
}

/// 金額文字：第一次出現就是最終值；只有值改變時才由舊值過渡到新值。nil 顯示「—」
struct NumberText: View {
    let value: Double?
    let font: Font
    var color: Color = Theme.text
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(Formats.money(value))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .contentTransition(reduceMotion ? ContentTransition.identity : ContentTransition.numericText(value: value ?? 0))
            .animation(reduceMotion ? nil : Motion.valueChange, value: value)
    }
}

/// 卡片進場：由下 12pt 上移並淡入，只做一次；減少動態效果時只淡入
struct RiseIn: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 12)
            .onAppear {
                let rise: Animation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.45).delay(delay)
                let fade: Animation = Animation.linear(duration: 0.2)
                withAnimation(reduceMotion ? fade : rise) { shown = true }
            }
    }
}

/// 半圓弧（左端起、經上方到右端）；以 272×152 的設計稿換算
private struct HalfArc: Shape {
    func path(in rect: CGRect) -> Path {
        let inset: CGFloat = rect.width * 10.0 / 272.0
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.maxY - inset),
            radius: rect.width / 2 - inset,
            startAngle: Angle.degrees(180),
            endAngle: Angle.degrees(360),
            clockwise: false
        )
        return path
    }
}

/// 今日預算的半圓儀表：灰色底軌＋藍色弧（fraction 0～1）。寬度跟著可用空間走，最寬 272
struct BudgetGauge: View {
    let fraction: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: Double = 0

    private var target: Double {
        return min(max(fraction, 0), 1)
    }

    var body: some View {
        let style = StrokeStyle(lineWidth: 16, lineCap: .round)
        return ZStack {
            HalfArc().stroke(Theme.line.opacity(0.28), style: style)
            HalfArc()
                .trim(from: 0, to: CGFloat(drawn))
                .stroke(Theme.accent, style: style)
                .opacity(drawn > 0 ? 1 : 0)
        }
        .aspectRatio(272.0 / 152.0, contentMode: .fit)
        .frame(maxWidth: 272)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion {
                drawn = target
            } else {
                withAnimation(Motion.ringEntrance(delay: 0.25)) { drawn = target }
            }
        }
        .onChange(of: fraction) { (_: Double, newValue: Double) in
            let next: Double = min(max(newValue, 0), 1)
            if reduceMotion {
                drawn = next
            } else {
                withAnimation(Motion.valueChange) { drawn = next }
            }
        }
    }
}
