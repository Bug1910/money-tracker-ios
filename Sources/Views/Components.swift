// 角色：各畫面共用的小零件（色票、空狀態、橫條、金額列、標籤膠囊）。
// 放這裡是為了讓首頁／分類／帳款不要各寫一份同樣的東西。
// 顏色全部來自 Assets.xcassets 的 Color Set（v14 深海極光：App 只做深色，兩組外觀同值），程式只用名字。
// 檔尾是 v14 共用元件：極光、浪線、分段切換、差異／估計標籤、數字字體。
import SwiftUI

/// v14 色票。名字對應 Assets.xcassets/<name>.colorset
enum Theme {
    /// 主文字、大數字
    static let text = Color("mt_text")
    /// 次要標題、帳戶行、日期、備註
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
    /// 主要按鈕上的字（深色字；白字對 accent 對比不足）
    static let onAccent = Color("mt_on_accent")
    /// 頁面底色
    static let bg = Color("mt_bg")
    /// 卡片底色（比頁面高一階）
    static let card = Color("mt_card")

    /// 調淡的字：算式行、NT$、尚差、框內小標
    static let text3 = Color("mt_text3")
    /// 固定扣款「估計」層底色
    static let deep = Color("mt_deep")
    /// 固定扣款「設定｜實扣」框底色
    static let frame = Color("mt_frame")
    /// 只用於今日已花數字、今日記帳圖示與金額
    static let today = Color("mt_today")
    /// 只用於已存、旗子
    static let save = Color("mt_save")
    /// 需要處理的標籤（待核對）淺藍字；標籤請用 `.specTag(.strong)`
    static let tagText = Color("mt_tag_text")
    /// 舊的淡紫色與其深色字（新標籤不用）
    static let diff = Color("mt_diff")
    static let onDiff = Color("mt_on_diff")
    /// 「日期晚 N 日」
    static let date = Color("mt_date")
    /// 首頁次要格按鈕的底與框
    static let side = Color("mt_side")
    static let sideEdge = Color("mt_side_edge")
    /// 底部列底色
    static let dock = Color("mt_dock")
    /// 極光下緣浪線
    static let wave = Color("mt_wave")

    /// 支出色塊底色（金額大到小）；超出的序號一律用最後一色
    static func tile(_ index: Int) -> Color {
        let names: [String] = ["mt_tile1", "mt_tile2", "mt_tile3", "mt_tile4"]
        return Color(names[min(max(index, 0), names.count - 1)])
    }

    /// 大字級支出橫條顏色（金額大到小）
    static func shade(_ index: Int) -> Color {
        let names: [String] = ["mt_accent", "mt_shade2", "mt_shade3", "mt_shade4"]
        return Color(names[min(max(index, 0), names.count - 1)])
    }

    /// 圓餅各段顏色：同一個藍色由深到淺，最後一個灰色給「其他」（不靠顏色分辨，旁邊一定有文字清單）
    static func slice(_ index: Int) -> Color {
        let steps: [Double] = [1.0, 0.78, 0.6, 0.45, 0.32]
        if index < steps.count { return accent.opacity(steps[index]) }
        return stale.opacity(0.6)
    }
}

/// v23 共用規格。字級用法：`Text(...).specFont(.sectionTitle)`（字重、圓體、系統字級放大都包好）。
/// 需要 Font 值時（例如 NumberText）在 View 裡宣告 `@ScaledMetric(relativeTo: .title) private var size: CGFloat = Spec.amountSize`，
/// 再傳 `.mtNumber(size: size)`。
enum Spec {
    /// 頁面大標題（粗）
    static let pageTitleSize: CGFloat = 30
    /// 區塊標題／捲動後標題（中粗）
    static let sectionTitleSize: CGFloat = 17
    /// 首頁餘額（粗，圓體數字）
    static let homeBalanceSize: CGFloat = 38
    /// 主要金額（粗，圓體數字）
    static let amountSize: CGFloat = 32
    /// 列表金額（中粗，圓體數字）
    static let rowAmountSize: CGFloat = 17
    /// 補充文字（一般）
    static let noteSize: CGFloat = 13

    /// 大卡圓角：`RoundedRectangle(cornerRadius: Spec.cardRadius, style: .continuous)`
    static let cardRadius: CGFloat = 20
    /// 小卡圓角
    static let smallCardRadius: CGFloat = 16
    /// 大卡內距：`.padding(Spec.cardPadding)`
    static let cardPadding: CGFloat = 16
    /// 小卡內距
    static let smallCardPadding: CGFloat = 12
    /// 卡片之間的間距：`VStack(spacing: Spec.cardGap)`
    static let cardGap: CGFloat = 12

    /// 標籤字級（用 `.specTag(_:)` 就會套到）
    static let tagSize: CGFloat = 12
    /// 標籤圓角
    static let tagRadius: CGFloat = 10
    /// 分段切換高度（SegmentedPill 已套用）
    static let segmentHeight: CGFloat = 44
    /// 卡片之間不想被看成資料線時的浪線亮度：`AuroraBackground(waveOpacity: Spec.dimmedWaveOpacity)`
    static let dimmedWaveOpacity: Double = 0.2
}

/// 字級層級。用法：`.specFont(.rowAmount)`
enum SpecText {
    case pageTitle, sectionTitle, homeBalance, amount, rowAmount, note

    var size: CGFloat {
        switch self {
        case .pageTitle: return Spec.pageTitleSize
        case .sectionTitle: return Spec.sectionTitleSize
        case .homeBalance: return Spec.homeBalanceSize
        case .amount: return Spec.amountSize
        case .rowAmount: return Spec.rowAmountSize
        case .note: return Spec.noteSize
        }
    }

    var weight: Font.Weight {
        switch self {
        case .pageTitle, .homeBalance, .amount: return .bold
        case .sectionTitle, .rowAmount: return .semibold
        case .note: return .regular
        }
    }

    /// 金額層級用圓體等寬數字
    var isNumber: Bool {
        switch self {
        case .homeBalance, .amount, .rowAmount: return true
        case .pageTitle, .sectionTitle, .note: return false
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .pageTitle, .homeBalance, .amount: return .title
        case .sectionTitle, .rowAmount: return .body
        case .note: return .footnote
        }
    }
}

/// `.specFont(_:)` 的實作：照層級取字級，跟著系統字級放大
struct SpecFont: ViewModifier {
    private let level: SpecText
    @ScaledMetric private var size: CGFloat

    init(_ level: SpecText) {
        self.level = level
        self._size = ScaledMetric(wrappedValue: level.size, relativeTo: level.textStyle)
    }

    func body(content: Content) -> some View {
        let font: Font = level.isNumber
            ? Font.mtNumber(size: size, weight: level.weight)
            : Font.system(size: size, weight: level.weight)
        return content.font(font)
    }
}

/// 標籤深淺：quiet 僅供參考（估計）、normal 一般分類、strong 需要處理（待核對）
enum TagTone {
    case quiet, normal, strong

    var fill: Color {
        switch self {
        case .quiet: return Theme.accent.opacity(0.10)
        case .normal: return Theme.accent.opacity(0.18)
        case .strong: return Theme.accent.opacity(0.30)
        }
    }

    var ink: Color {
        switch self {
        case .quiet: return Theme.text2
        case .normal: return Theme.text
        case .strong: return Theme.tagText
        }
    }
}

/// `.specTag(_:)` 的實作：字 12、圓角 10、只靠底色深淺分狀態，不加框線
struct SpecTag: ViewModifier {
    let tone: TagTone
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = Spec.tagSize

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(tone.ink)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: Spec.tagRadius, style: .continuous))
            .fixedSize()
    }
}

extension View {
    /// 套共用字級層級：`Text("標題").specFont(.sectionTitle)`
    func specFont(_ level: SpecText) -> some View {
        return modifier(SpecFont(level))
    }

    /// 套共用標籤樣式：`Text("估計").specTag(.quiet)`
    func specTag(_ tone: TagTone) -> some View {
        return modifier(SpecTag(tone: tone))
    }

    /// v6 卡片：圓角 20、比底色高一階、細框線，無陰影無漸層
    func mtCard(vertical: CGFloat = 16) -> some View {
        self
            .padding(.horizontal, Spec.cardPadding)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Spec.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Spec.cardRadius, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
    }
}

/// 有導覽列標題的分頁：導覽列固定不透明底色，捲上來的內容不會跟時間、標題疊在一起
struct SolidNavigationBar: ViewModifier {
    /// 大標題是否已經收合（iOS 26 用）
    @State private var isScrolled: Bool = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            // iOS 26 預設的柔化邊緣是半透明的，標題收合後會留一條色帶蓋住內容；改用硬邊緣。
            // 硬邊緣仍會隱約透出捲上去的字，所以捲過大標題後再墊不透明底色；
            // 停在頂端時不可墊：它會蓋住大標題
            content
                .onScrollGeometryChange(for: Bool.self) { (geometry: ScrollGeometry) -> Bool in
                    return geometry.contentOffset.y + geometry.contentInsets.top > 60
                } action: { (_: Bool, scrolled: Bool) in
                    isScrolled = scrolled
                }
                .toolbarBackground(Theme.bg, for: .navigationBar)
                .toolbarBackground(isScrolled ? Visibility.visible : Visibility.automatic, for: .navigationBar)
                .scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content
                .toolbarBackground(Theme.bg, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}

/// 按下去會微縮的彈性按鈕（尊重「減少動態效果」）
struct PressableStyle: ButtonStyle {
    var scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(scale: CGFloat = 0.96) {
        self.scale = scale
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1.0)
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
                    Capsule().fill(Theme.line)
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
            withAnimation(Motion.ringProgress) { shown = ratio }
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
                Text("請確認資料來源與電腦端資料檔")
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
                    Capsule().fill(Theme.line)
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

/// 2～4 字類型標籤。用法：`TagCapsule(text: "年繳")`
struct TagCapsule: View {
    let text: String

    var body: some View {
        Text(text).specTag(.normal)
    }
}

/// 預算狀態標籤，狀態越嚴重底色越深。用法：`StatusCapsule(status: .warn)`
struct StatusCapsule: View {
    let status: BudgetStatus

    var body: some View {
        Text(Palette.label(for: status)).specTag(tone)
    }

    private var tone: TagTone {
        switch status {
        case .ok: return .quiet
        case .warn: return .normal
        case .over: return .strong
        }
    }
}

// MARK: - 手機記帳列

/// 用「・」串起來的副標：放不下只在分隔處換行，詞不會從中間折開（單一段落比整行還寬時才會折）
struct DotSeparatedLines: View {
    let parts: [String]
    let font: Font
    let color: Color

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(parts.joined(separator: "・")).lineLimit(1)
            // 三段以上放不下時，先試只換一次行
            if parts.count > 2 {
                VStack(alignment: .leading, spacing: 2) {
                    line(parts.dropLast().joined(separator: "・")).lineLimit(1)
                    line(parts[parts.count - 1]).lineLimit(1)
                }
            }
            if parts.count > 2 {
                VStack(alignment: .leading, spacing: 2) {
                    line(parts[0]).lineLimit(1)
                    line(parts.dropFirst().joined(separator: "・")).lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(parts.indices, id: \.self) { (index: Int) in
                    // 分類、卡片這類短詞寧可略縮小，也不從中間折開；長的地點照舊換行
                    line(parts[index])
                        .lineLimit(parts[index].count <= 6 ? 1 : nil)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func line(_ text: String) -> Text {
        return Text(text)
            .font(font)
            .foregroundStyle(color)
    }
}

/// 手機記帳的一列（分類明細、記帳紀錄、首頁當日明細共用）：標題＋金額一行，下面最多兩行副標、用整列寬度。
/// 第一行（head）不截短，放不下只在分隔處換行；第二行（tail）維持一行，放不下從最後一段開始截。
struct PhoneEntryLines<Amount: View>: View {
    let title: String
    let head: [String]
    let tail: [String]
    let titleFont: Font
    let detailFont: Font
    let detailColor: Color
    /// 大字級橫排放不下：金額改到標題下面
    let stacked: Bool
    let amount: Amount
    /// 不顯示時間：呼叫端已把時間寫在列外時給 true。只有 head 第一段確定是時間時才可以給 true
    var hidesTime: Bool = false
    /// 第二行最後一段至少要有的寬度（約「・」加兩個字和刪節號），跟著字級放大
    @ScaledMetric(relativeTo: .footnote) private var tailMinWidth: CGFloat = 52

    var body: some View {
        let shownHead: [String] = hidesTime ? Array(head.dropFirst()) : head
        return VStack(alignment: .leading, spacing: 2) {
            if stacked {
                titleText
                amount
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    titleText
                        .frame(maxWidth: .infinity, alignment: .leading)
                    amount
                        .layoutPriority(1)
                }
            }
            if !shownHead.isEmpty { DotSeparatedLines(parts: shownHead, font: detailFont, color: detailColor) }
            if !tail.isEmpty { tailLine }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleText: some View {
        // 中文名稱要看得到全部；英數名稱有空格才給兩行，整串沒空格的維持一行加刪節號（折行會從字中間斷開）
        let isASCII: Bool = title.allSatisfy { (c: Character) -> Bool in c.isASCII }
        let limit: Int? = isASCII ? (title.contains(" ") ? 2 : 1) : nil
        return Text(title)
            .font(titleFont)
            .foregroundStyle(Theme.text)
            .lineLimit(limit)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tailLine: some View {
        ViewThatFits(in: .horizontal) {
            if tail.count > 2 { tailRow(count: 3) }
            if tail.count > 1 { tailRow(count: 2) }
            detail(tail.count > 1 ? tail[0] + "…" : tail[0])
                .lineLimit(1)
                .truncationMode(.tail)
        }
        // 畫面放不下而省略的段落，朗讀時照樣念完整
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tail.joined(separator: "，"))
    }

    /// 前 count 段排一行：前面各段完整，最後一段可截短，但至少要留得下幾個字；
    /// 連這點寬度都沒有就整段不放（才不會剩下孤立的「・」），改在留下的最後一段後面加刪節號
    private func tailRow(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(0..<count, id: \.self) { (index: Int) in
                if index < count - 1 {
                    detail((index == 0 ? "" : "・") + tail[index])
                        .lineLimit(1)
                        .fixedSize()
                } else {
                    detail("・" + tail[index] + (count < tail.count ? "…" : ""))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(idealWidth: tailMinWidth, maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func detail(_ text: String) -> Text {
        return Text(text)
            .font(detailFont)
            .foregroundStyle(detailColor)
    }
}

// MARK: - 首頁零件

/// 全 App 動畫時間只有四種：金額更新 0.18、分段切換 0.2、圖表切換 0.25、進度環 0.35 秒。
/// 用法：`.animation(reduceMotion ? nil : Motion.chartSwitch, value: mode)`
enum Motion {
    /// 金額數字更新
    static let amountUpdate: Animation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.18)
    /// 分段切換、展開收合
    static let segmentSwitch: Animation = Animation.easeInOut(duration: 0.2)
    /// 圖表換資料
    static let chartSwitch: Animation = Animation.easeInOut(duration: 0.25)
    /// 進度環、進度條長出來
    static let ringProgress: Animation = Animation.easeOut(duration: 0.35)

    /// NumberText 的預設曲線（同 amountUpdate）
    static let valueChange: Animation = amountUpdate
    /// 首頁大字切換的逐位滾動（跟著分段切換）
    static let roll: Animation = Animation.timingCurve(0.2, 0.85, 0.25, 1, duration: 0.2)
    /// 雙數字互換（尾端略微回彈；跟著分段切換）
    static let swap: Animation = Animation.timingCurve(0.2, 0.9, 0.25, 1.08, duration: 0.2)
}

/// 金額文字：第一次出現就是最終值；只有值改變時才由舊值過渡到新值。nil 顯示「—」
struct NumberText: View {
    let value: Double?
    let font: Font
    var color: Color = Theme.text
    var animation: Animation = Motion.valueChange
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(Formats.money(value))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .contentTransition(reduceMotion ? ContentTransition.identity : ContentTransition.numericText(value: value ?? 0))
            .animation(reduceMotion ? nil : animation, value: value)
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
                let rise: Animation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.35).delay(delay)
                let fade: Animation = Animation.linear(duration: 0.2)
                withAnimation(reduceMotion ? fade : rise) { shown = true }
            }
    }
}

// MARK: - v14 深海極光共用元件

extension Font {
    /// 金額用：圓體、等寬數字。字級固定，要跟著系統字級走的呼叫端自己用 @ScaledMetric 傳進來
    static func mtNumber(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        return Font.system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

/// 示意圖向量路徑的座標系（375×320，拉伸填滿），換算到實際大小
private struct ViewBoxMap {
    let box: CGRect
    let rect: CGRect

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        return CGPoint(
            x: rect.minX + (x - box.minX) / box.width * rect.width,
            y: rect.minY + (y - box.minY) / box.height * rect.height
        )
    }
}

private let auroraViewBox: CGRect = CGRect(x: 0, y: 0, width: 375, height: 320)

/// 靜態浪線。預設只取浪線所在的那一條帶狀範圍，可單獨當分隔線：
/// `WaveDivider().stroke(Theme.wave, lineWidth: 2.5).frame(height: 16)`
struct WaveDivider: Shape {
    var viewBox: CGRect

    init(viewBox: CGRect = CGRect(x: 0, y: 288, width: 375, height: 30)) {
        self.viewBox = viewBox
    }

    func path(in rect: CGRect) -> Path {
        let map = ViewBoxMap(box: viewBox, rect: rect)
        var path = Path()
        path.move(to: map.point(-40, 312))
        path.addCurve(to: map.point(190, 304), control1: map.point(50, 290), control2: map.point(120, 294))
        path.addCurve(to: map.point(415, 290), control1: map.point(260, 314), control2: map.point(305, 316))
        return path
    }
}

/// 右上的紫色光幕
private struct VioletRibbon: Shape {
    func path(in rect: CGRect) -> Path {
        let map = ViewBoxMap(box: auroraViewBox, rect: rect)
        var path = Path()
        path.move(to: map.point(140, -20))
        path.addLine(to: map.point(420, -20))
        path.addLine(to: map.point(420, 190))
        path.addCurve(to: map.point(286, 178), control1: map.point(372, 150), control2: map.point(340, 214))
        path.addCurve(to: map.point(140, -20), control1: map.point(232, 142), control2: map.point(214, 58))
        path.closeSubpath()
        return path
    }
}

/// 沿下緣的青色光幕
private struct TealRibbon: Shape {
    func path(in rect: CGRect) -> Path {
        let map = ViewBoxMap(box: auroraViewBox, rect: rect)
        var path = Path()
        path.move(to: map.point(-40, 70))
        path.addCurve(to: map.point(180, 180), control1: map.point(40, 130), control2: map.point(108, 92))
        path.addCurve(to: map.point(415, 168), control1: map.point(252, 268), control2: map.point(306, 250))
        path.addLine(to: map.point(415, 290))
        path.addCurve(to: map.point(190, 292), control1: map.point(330, 318), control2: map.point(262, 286))
        path.addCurve(to: map.point(-40, 308), control1: map.point(118, 298), control2: map.point(60, 262))
        path.closeSubpath()
        return path
    }
}

/// 三段直向漸層的上色：iOS 18 用 MeshGradient，iOS 17 用 LinearGradient
private struct AuroraFill<S: Shape>: View {
    let shape: S
    let colors: [Color]
    /// 三個色點在整塊高度上的位置（示意圖是相對於路徑外框，這裡已換算成整塊）
    let stops: [CGFloat]

    var body: some View {
        if #available(iOS 18.0, *) {
            shape.fill(mesh)
        } else {
            shape.fill(
                LinearGradient(
                    stops: [
                        Gradient.Stop(color: colors[0], location: stops[0]),
                        Gradient.Stop(color: colors[1], location: stops[1]),
                        Gradient.Stop(color: colors[2], location: stops[2])
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
    }

    @available(iOS 18.0, *)
    private var mesh: MeshGradient {
        let top: Float = Float(stops[0])
        let middle: Float = Float(stops[1])
        let bottom: Float = Float(stops[2])
        let points: [SIMD2<Float>] = [
            SIMD2<Float>(0, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(0, top), SIMD2<Float>(1, top),
            SIMD2<Float>(0, middle), SIMD2<Float>(1, middle),
            SIMD2<Float>(0, bottom), SIMD2<Float>(1, bottom),
            SIMD2<Float>(0, 1), SIMD2<Float>(1, 1)
        ]
        let meshColors: [Color] = [
            colors[0], colors[0],
            colors[0], colors[0],
            colors[1], colors[1],
            colors[2], colors[2],
            colors[2], colors[2]
        ]
        return MeshGradient(width: 2, height: 5, points: points, colors: meshColors)
    }
}

/// 靜態極光背景（透明底，放在 Theme.bg 之上）。`shift` 改變時兩片光幕橫移一次；減少動態效果時完全不動。
/// `waveOpacity` 是浪線亮度（預設 1）；支出頁用 `AuroraBackground(fadeTop: true, waveOpacity: Spec.dimmedWaveOpacity)`
struct AuroraBackground: View {
    var shift: Bool
    var showsWave: Bool
    /// 固定扣款頁：上緣淡出，不碰到分段切換
    var fadeTop: Bool
    var waveOpacity: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(shift: Bool = false, showsWave: Bool = true, fadeTop: Bool = false, waveOpacity: Double = 1) {
        self.shift = shift
        self.showsWave = showsWave
        self.fadeTop = fadeTop
        self.waveOpacity = waveOpacity
    }

    var body: some View {
        let moved: Bool = shift && !reduceMotion
        return ZStack {
            AuroraFill(
                shape: VioletRibbon(),
                colors: [
                    Color(.sRGB, red: 109.0 / 255, green: 82.0 / 255, blue: 217.0 / 255, opacity: 0.10),
                    Color(.sRGB, red: 122.0 / 255, green: 92.0 / 255, blue: 230.0 / 255, opacity: 0.55),
                    Color(.sRGB, red: 142.0 / 255, green: 108.0 / 255, blue: 240.0 / 255, opacity: 0.10)
                ],
                stops: [0.01, 0.48, 0.67]
            )
            .blur(radius: 9)
            .offset(x: moved ? -26 : 0)

            ZStack {
                AuroraFill(
                    shape: TealRibbon(),
                    colors: [
                        Color(.sRGB, red: 20.0 / 255, green: 154.0 / 255, blue: 142.0 / 255, opacity: 0),
                        Color(.sRGB, red: 20.0 / 255, green: 154.0 / 255, blue: 142.0 / 255, opacity: 0.17),
                        Color(.sRGB, red: 23.0 / 255, green: 168.0 / 255, blue: 152.0 / 255, opacity: 0.46)
                    ],
                    stops: [0.22, 0.67, 0.96]
                )
                .blur(radius: 9)
                if showsWave {
                    WaveDivider(viewBox: auroraViewBox)
                        .stroke(Theme.wave, lineWidth: 2.5)
                        .opacity(waveOpacity)
                }
            }
            .offset(x: moved ? 22 : 0)
        }
        .animation(reduceMotion ? nil : Motion.segmentSwitch, value: shift)
        .clipped()
        .mask(
            LinearGradient(
                stops: [
                    Gradient.Stop(color: fadeTop ? Color.clear : Color.black, location: 0),
                    Gradient.Stop(color: Color.black, location: fadeTop ? 0.55 : 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 兩或三段的分段切換，高 44、選取＝淺藍底。`.glass` 用在首頁極光上（寬度隨內容），`.solid` 撐滿整列。
/// 次要切換（底線式、無底框、寬度隨內容）：`SegmentedPill(titles: ["單日", "單週", "單月"], selection: $tab, style: .underline, label: "範圍")`
struct SegmentedPill: View {
    enum Style {
        case glass
        case solid
        case underline
    }

    let titles: [String]
    @Binding var selection: Int
    let style: Style
    let label: String
    /// 每段文字前的圖示（SF Symbol 名稱）；nil ＝ 只有文字
    let icons: [String]?
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var fontSize: CGFloat = 15

    init(titles: [String], selection: Binding<Int>, style: Style = .glass, label: String = "顯示切換", icons: [String]? = nil) {
        self.titles = titles
        self._selection = selection
        self.style = style
        self.label = label
        self.icons = icons
    }

    private var inset: CGFloat { return style == .glass ? 2 : 4 }

    var body: some View {
        // 大字級橫排放不下，改上下排（底線式的字短，維持橫排）
        let plain: Bool = style == .underline
        let stacked: Bool = dynamicTypeSize.isAccessibilitySize && !plain
        // 橫排時外框不加上下留白，整個控制項才是 44 高、每段可點範圍也是 44
        let edge: CGFloat = stacked ? inset : 0
        let side: CGFloat = plain ? 0 : inset
        let track: Color = plain ? Color.clear : (style == .glass ? Theme.bg.opacity(0.55) : Color("mt_seg_track"))
        let border: Color = plain ? Color.clear : (style == .glass ? Color.white.opacity(0.16) : Color("mt_seg_edge"))
        let layout: AnyLayout = stacked
            ? AnyLayout(VStackLayout(spacing: inset))
            : AnyLayout(HStackLayout(spacing: inset))
        return layout {
            ForEach(titles.indices, id: \.self) { (index: Int) in
                segment(index, fill: style == .solid || stacked)
            }
        }
        // 選中底是單獨一層、墊在所有文字下面，滑動時不會蓋到別段的字
        .background {
            indicator
                .padding(.vertical, stacked || plain ? 0 : inset)
                .id(reduceMotion ? selection : -1)
                .transition(.opacity)
                .matchedGeometryEffect(id: selection, in: space, isSource: false)
        }
        .padding(.horizontal, side)
        .padding(.vertical, edge)
        .background(track, in: RoundedRectangle(cornerRadius: 22 + edge))
        .overlay(
            RoundedRectangle(cornerRadius: 22 + edge)
                .strokeBorder(border, lineWidth: 1)
        )
        .animation(reduceMotion ? nil : Motion.segmentSwitch, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var indicator: some View {
        if style == .underline {
            Capsule()
                .fill(Theme.accent)
                .frame(height: 2)
                .padding(.horizontal, 10)
                .frame(maxHeight: .infinity, alignment: .bottom)
        } else {
            RoundedRectangle(cornerRadius: 22)
                .fill(style == .glass ? Theme.accent.opacity(0.26) : Color("mt_seg_on"))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .strokeBorder(
                            style == .glass ? Theme.accent : Color("mt_seg_on_edge"),
                            lineWidth: style == .glass ? 1.5 : 1
                        )
                )
        }
    }

    private func segment(_ index: Int, fill: Bool) -> some View {
        let selected: Bool = index == selection
        let strong: Font.Weight = style == .solid ? .heavy : .bold
        let ink: Color = selected ? Theme.text : Theme.text2
        let padding: CGFloat = style == .glass ? 16 : (style == .underline ? 10 : 6)
        let minWidth: CGFloat? = style == .underline ? 44 : nil
        return Button(action: { selection = index }) {
            ZStack {
                // 先用粗體佔位，選中變粗時寬度不跳
                segmentLabel(index, weight: strong)
                    .hidden()
                    .accessibilityHidden(true)
                segmentLabel(index, weight: selected ? strong : .semibold)
                    .foregroundStyle(ink)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, padding)
            .frame(minWidth: minWidth, maxWidth: fill ? CGFloat.infinity : nil, minHeight: Spec.segmentHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .matchedGeometryEffect(id: index, in: space)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func segmentLabel(_ index: Int, weight: Font.Weight) -> some View {
        return HStack(spacing: 6) {
            if let icons = icons, index < icons.count {
                Image(systemName: icons[index]).accessibilityHidden(true)
            }
            Text(titles[index])
        }
        .font(.system(size: fontSize, weight: weight))
    }
}

/// 需要處理的標籤。用法：`DiffTag(difference: 30)` 顯示「多扣 30」；`DiffTag(text: "待核對")` 顯示指定的字
struct DiffTag: View {
    let difference: Double
    let text: String?

    init(difference: Double = 0, text: String? = nil) {
        self.difference = difference
        self.text = text
    }

    var body: some View {
        let shown: String = text ?? ((difference < 0 ? "少扣 " : "多扣 ") + Formats.money(abs(difference)))
        return Text(shown)
            .monospacedDigit()
            .specTag(.strong)
    }
}

/// 低調的「估計」標籤。用法：`EstimateTag()`
struct EstimateTag: View {
    init() {}

    var body: some View {
        Text("估計").specTag(.quiet)
    }
}
