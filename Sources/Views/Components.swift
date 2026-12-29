// 角色：各畫面共用的小零件（色票、空狀態、橫條、金額列、待繳列、標籤膠囊）。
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
    /// 主要按鈕上的字（深色模式是深色，白字對 accent 不合格）
    static let onAccent = Color("mt_on_accent")
    /// v6：頁面底色（深色近黑、淺色淡灰）
    static let bg = Color("mt_bg")
    /// v6：卡片底色（比頁面高一階）
    static let card = Color("mt_card")
    /// v8：今日預算圓弧的漸層兩端與端點光暈（深淺色共用）
    static let ringLight = Color(red: 156.0 / 255.0, green: 194.0 / 255.0, blue: 1.0)
    static let ringDeep = Color(red: 63.0 / 255.0, green: 116.0 / 255.0, blue: 214.0 / 255.0)
    static let ringHalo = Color(red: 191.0 / 255.0, green: 215.0 / 255.0, blue: 1.0)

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

/// 長條進場動畫：第一次出現時從 0 長到 ratio；ratio 變了也會順著動
struct AnimatedBar: View {
    let ratio: Double
    var color: Color = Theme.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) -> AnyView in
            return AnyView(
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line.opacity(0.18))
                    Capsule().fill(color).frame(width: proxy.size.width * CGFloat(min(max(shown, 0), 1)))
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

/// 一筆待繳帳款：標題、到期日（幾天後）、金額；疑似已繳的變淡（帳款頁用）
struct DueRow: View {
    let item: Snapshot.DueItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text("\(Formats.shortDate(item.date))・\(Formats.relativeDays(item.date))")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formats.money(item.amount)).monospacedDigit()
                if item.paidGuess {
                    Text("疑似已繳").font(.footnote).foregroundStyle(Theme.text2)
                }
            }
        }
        .frame(minHeight: 44)
        .opacity(item.paidGuess ? 0.6 : 1.0)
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

// MARK: - v8 首頁零件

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

/// 圓環上的角度換算：0 度在正上方，順時針
private func ringPoint(center: CGPoint, radius: Double, degrees: Double) -> CGPoint {
    let radians: Double = degrees * Double.pi / 180.0
    let x: Double = Double(center.x) + radius * sin(radians)
    let y: Double = Double(center.y) - radius * cos(radians)
    return CGPoint(x: CGFloat(x), y: CGFloat(y))
}

private func ringArc(center: CGPoint, radius: Double, from: Double, to: Double) -> Path {
    var path = Path()
    path.addArc(
        center: center,
        radius: CGFloat(radius),
        startAngle: Angle.degrees(from - 90.0),
        endAngle: Angle.degrees(to - 90.0),
        clockwise: false
    )
    return path
}

/// 存錢目標圓環：進場時亮格由 0 長到目前進度；進度改變時移到新位置
struct GoalRing: View {
    let target: Double
    let paused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: Double = 0

    var body: some View {
        GoalTicks(progress: drawn, paused: paused || reduceMotion, still: reduceMotion)
            .onAppear {
                if reduceMotion {
                    drawn = target
                } else {
                    withAnimation(Motion.ringEntrance(delay: 0.15)) { drawn = target }
                }
            }
            .onChange(of: target) { (_: Double, newValue: Double) in
                if reduceMotion {
                    drawn = newValue
                } else {
                    withAnimation(Motion.valueChange) { drawn = newValue }
                }
            }
    }
}

/// 100 格刻度，一格＝目標的 1%。持續動態（亮波）只作用在已亮的格子上
private struct GoalTicks: View, Animatable {
    var progress: Double
    let paused: Bool
    let still: Bool
    @Environment(\.colorScheme) private var colorScheme
    @State private var start = Date()

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        // 淺色模式卡片是白底，白色亮波會像進度消失，改用深藍
        let isDark: Bool = colorScheme == .dark
        let waveColor: Color = isDark ? Color.white : Theme.ringDeep
        let waveStrength: Double = isDark ? 0.92 : 0.6
        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
            let time: Double = still ? 0 : timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                draw(context, size: size, time: time, wave: waveColor, strength: waveStrength)
            }
        }
    }

    private func draw(_ context: GraphicsContext, size: CGSize, time: Double, wave: Color, strength: Double) {
        // 尺寸以 240 見方的設計稿換算
        let scale: Double = Double(min(size.width, size.height)) / 240.0
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let units: Double = min(max(progress, 0), 1) * 100.0
        let full: Int = Int(units.rounded(.down))
        let part: Double = units - Double(full)
        let count: Int = full + (part > 0.02 ? 1 : 0)

        // 亮波：進場後 1.3 秒開始，週期 3.6 秒（走 1.4 秒、停 2.2 秒）
        var head: Double = -99
        if !still && time > 1.3 && count > 0 {
            let cycle: Double = (time - 1.3).truncatingRemainder(dividingBy: 3.6)
            if cycle < 1.4 {
                head = -1.4 + (Double(count) + 1.8) * (cycle / 1.4)
            }
        }

        let baseStyle = StrokeStyle(lineWidth: CGFloat(3.4 * scale), lineCap: .round)
        let litStyle = StrokeStyle(lineWidth: CGFloat(4.4 * scale), lineCap: .round)

        for index in 0..<100 {
            let degrees: Double = (Double(index) + 0.5) * 3.6
            var base = Path()
            base.move(to: ringPoint(center: center, radius: 101.0 * scale, degrees: degrees))
            base.addLine(to: ringPoint(center: center, radius: 117.0 * scale, degrees: degrees))
            context.stroke(base, with: .color(Theme.line.opacity(0.34)), style: baseStyle)

            var filled: Double = 0
            if index < full {
                filled = 1
            } else if index == full {
                filled = part
            }
            if filled <= 0.02 { continue }
            let glow: Double = max(0, 1.0 - abs(head - Double(index)) / 1.5)
            let outer: Double = 100.0 + 19.0 * filled + 6.0 * glow
            var tick = Path()
            tick.move(to: ringPoint(center: center, radius: 100.0 * scale, degrees: degrees))
            tick.addLine(to: ringPoint(center: center, radius: outer * scale, degrees: degrees))
            context.stroke(tick, with: .color(Theme.accent), style: litStyle)
            if glow > 0 {
                context.stroke(tick, with: .color(wave.opacity(strength * glow)), style: litStyle)
            }
        }
    }
}

/// 今日預算圓環：弧長＝已用比例。isIdle（本週已用完）時整圈中性色緩慢明暗；今日尚無支出只畫淡藍底環
struct TodayArcRing: View {
    let target: Double
    let isIdle: Bool
    let paused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: Double = 0

    var body: some View {
        TodayArc(progress: drawn, isIdle: isIdle, paused: paused || reduceMotion, still: reduceMotion)
            .onAppear {
                if reduceMotion {
                    drawn = target
                } else {
                    withAnimation(Motion.ringEntrance(delay: 0.25)) { drawn = target }
                }
            }
            .onChange(of: target) { (_: Double, newValue: Double) in
                if reduceMotion {
                    drawn = newValue
                } else {
                    withAnimation(Motion.valueChange) { drawn = newValue }
                }
            }
    }
}

private struct TodayArc: View, Animatable {
    var progress: Double
    let isIdle: Bool
    let paused: Bool
    let still: Bool
    @State private var start = Date()

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: paused)) { timeline in
            let time: Double = still ? 0 : timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                draw(context, size: size, time: time)
            }
        }
    }

    private func draw(_ context: GraphicsContext, size: CGSize, time: Double) {
        // 尺寸以 200 見方的設計稿換算
        let scale: Double = Double(min(size.width, size.height)) / 200.0
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius: Double = 90.0 * scale
        let width: Double = 15.0 * scale
        let circle: Path = ringArc(center: center, radius: radius, from: 0, to: 360)
        let ringStyle = StrokeStyle(lineWidth: CGFloat(width))

        if isIdle {
            let breathing: Double = 0.48 - 0.12 * cos(time * 2.0 * Double.pi / 4.8)
            let opacity: Double = still ? 0.45 : breathing
            context.stroke(circle, with: .color(Theme.line.opacity(opacity)), style: ringStyle)
            return
        }
        context.stroke(circle, with: .color(Theme.accent.opacity(0.15)), style: ringStyle)

        let span: Double = min(max(progress, 0), 1) * 360.0
        if span <= 0 { return }
        // 圓頭本身佔一小段角度，先扣掉，弧長才不會多出一截
        let cap: Double = (7.5 / 90.0) * 180.0 / Double.pi
        let first: Double = cap
        let last: Double = max(cap + 0.1, span - cap)
        let arc: Path = ringArc(center: center, radius: radius, from: first, to: last)
        let half: CGFloat = CGFloat(100.0 * scale)
        context.stroke(
            arc,
            with: .linearGradient(
                Gradient(colors: [Theme.ringLight, Theme.ringDeep]),
                startPoint: CGPoint(x: center.x - half, y: center.y - half),
                endPoint: CGPoint(x: center.x + half, y: center.y + half)
            ),
            style: StrokeStyle(lineWidth: CGFloat(width), lineCap: .round)
        )

        var soft = context
        soft.addFilter(.blur(radius: CGFloat(2.4 * scale)))

        // 弧內微光：由起點走到端點
        let cycle: Double = (time + 0.6).truncatingRemainder(dividingBy: 3.6)
        if !still && time > 1.3 && cycle < 1.4 {
            drawShine(soft, center: center, radius: radius, lineWidth: 9.0 * scale, first: first, last: last, phase: cycle / 1.4)
        }

        // 端點：白點固定，外圈光暈慢慢明暗
        let tip: CGPoint = ringPoint(center: center, radius: radius, degrees: last)
        let wave: Double = cos(time * 2.0 * Double.pi / 3.6)
        let level: Double = 0.5 - 0.5 * wave
        let pulse: Double = 0.12 + 0.55 * level
        let haloOpacity: Double = still ? 0.3 : pulse
        soft.fill(dot(at: tip, radius: 9.0 * scale), with: .color(Theme.ringHalo.opacity(haloOpacity)))
        context.fill(dot(at: tip, radius: 3.4 * scale), with: .color(Color.white.opacity(0.95)))
    }

    private func drawShine(_ context: GraphicsContext, center: CGPoint, radius: Double, lineWidth: Double, first: Double, last: Double, phase: Double) {
        let rest: Double = 2.0 - 2.0 * phase
        let eased: Double = phase < 0.5 ? 2.0 * phase * phase : 1.0 - rest * rest / 2.0
        let head: Double = eased * (last - first + 28.0)
        for index in 0..<7 {
            let offset: Double = first + head - 28.0 + Double(index) * 4.0
            let from: Double = min(max(offset, first), last)
            let to: Double = min(max(offset + 4.2, first), last)
            if to - from <= 0.1 { continue }
            let opacity: Double = 0.6 * sin((Double(index) + 0.5) / 7.0 * Double.pi)
            context.stroke(
                ringArc(center: center, radius: radius, from: from, to: to),
                with: .color(Color.white.opacity(opacity)),
                style: StrokeStyle(lineWidth: CGFloat(lineWidth))
            )
        }
    }

    private func dot(at point: CGPoint, radius: Double) -> Path {
        let r: CGFloat = CGFloat(radius)
        return Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
    }
}
