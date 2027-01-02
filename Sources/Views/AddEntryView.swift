// 角色：記帳畫面（v23，定案款 D2）。為「自助餐、只收現金、後面有人排隊」設計：打開就是餐飲＋現金，
// 點常用金額（或打數字）再按「儲存」就完成。
// 由上到下：取消｜記帳｜備註・日期、大金額、位置膠囊、快捷分類、常用金額、現金｜刷卡、數字鍵、儲存。
// 備註、日期、必要支出收在右上的面板；位置在背景取街道，拿不到就不記，永遠不擋儲存。
// 大金額、數字鍵、「儲存」固定看得到（EntryLayout 依實際量到的高度分配）；
// 矮螢幕或大字級放不下時只壓緊中段（分類改單列，只放放得下的幾顆＋更多），再不夠中段才捲動。
// 存下去先進手機本機佇列（資料不會丟），再背景補寫雲端資料夾；寫不進去會在這裡說明。
// 存完：成功觸覺回饋＋打勾提示（蓋在金額與選項區，不疊在數字鍵上），自動關閉；首頁立刻反映。
import SwiftUI
import UIKit

struct AddEntryView: View {
    @ObservedObject var store: FolderStore
    @StateObject private var location = LocationProvider()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 數字鍵所在位置目前顯示什麼
    private enum Panel {
        case keys
        case category
    }

    @State private var digits: String = ""
    @State private var panel: Panel = .keys
    @State private var showOptions: Bool = false
    @State private var necessary = false
    /// 自己切過「必要支出」之後，快照晚到也不再覆蓋
    @State private var necessaryTouched = false
    /// 0 現金／1 刷卡。畫面每次打開都是新的，所以一定回到現金
    @State private var methodIndex: Int = 0
    @State private var category: String = QuickPicks.defaultCategory
    @State private var note: String = ""
    @State private var date: Date = Date()
    @State private var savedAmount: Int? = nil
    /// 目前金額是點哪一顆常用金額填的
    @State private var pickedAmount: Int? = nil
    /// 這一筆不記位置
    @State private var skipPlace: Bool = false
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 60
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 18

    private static let maxDigits = 8
    /// 可用高度低於此值視為矮螢幕
    private static let compactHeight: CGFloat = 700
    private static let minKeyHeight: CGFloat = 44
    private static let maxKeyHeight: CGFloat = 64
    private static let rowGap: CGFloat = 8
    private static let categoryHeight: CGFloat = 48
    private static let saveHeight: CGFloat = 54
    /// 分類清單要捲動時，底部淡出區的高度
    private static let panelFade: CGFloat = 24

    private var paysByCard: Bool { return methodIndex == 1 }

    private var amountValue: Int? {
        guard let v = Int(digits), v > 0 else { return nil }
        return v
    }

    /// 分類面板的清單；快照沒有「餐飲」也要選得到
    private var categoryNames: [String] {
        var names: [String] = []
        if let snap = store.snapshot {
            for month in snap.months {
                for item in month.categories where item.name != "(未分類)" && item.name != "未分類" && !names.contains(item.name) {
                    names.append(item.name)
                }
            }
        }
        if !names.contains(QuickPicks.defaultCategory) {
            names.insert(QuickPicks.defaultCategory, at: 0)
        }
        return names
    }

    /// 快捷列的分類：餐飲＋常用 3 個；從「更多」挑了列外的分類時，換掉第三個讓它看得到
    private var quickCategories: [String] {
        var names: [String] = [QuickPicks.defaultCategory]
        names += QuickPicks.categories(store.visibleEntries, snapshot: store.snapshot, limit: 3)
        if !category.isEmpty && !names.contains(category) {
            if names.count >= 4 { names.removeLast() }
            names.append(category)
        }
        return names
    }

    private var necessaryNames: Set<String> {
        var names: Set<String> = []
        if let snap = store.snapshot {
            for month in snap.months {
                for item in month.categories where item.necessary {
                    names.insert(item.name)
                }
            }
        }
        return names
    }

    var body: some View {
        GeometryReader { (proxy: GeometryProxy) in
            screen(height: proxy.size.height)
        }
        // 備註鍵盤開在另一張面板上，這一頁不跟著縮
        .ignoresSafeArea(.keyboard)
        .background(Theme.bg.ignoresSafeArea())
        // 再大的字級會讓數字鍵與選項放不進同一個畫面
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onAppear {
            necessary = necessaryNames.contains(category)
            location.start()
        }
        // 從外面直接開到這一頁時，快照可能還沒讀完
        .onChange(of: store.readAt) { (_: Date?, _: Date?) in
            if !necessaryTouched { necessary = necessaryNames.contains(category) }
        }
        .onChange(of: category) { (_: String, newValue: String) in
            necessary = necessaryNames.contains(newValue)
        }
        .onChange(of: methodIndex) { (_: Int, _: Int) in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        .sheet(isPresented: $showOptions) {
            EntryOptionsSheet(
                date: $date,
                note: $note,
                necessary: Binding<Bool>(
                    get: { necessary },
                    set: { (value: Bool) in
                        necessary = value
                        necessaryTouched = true
                    }
                )
            )
        }
    }

    private func screen(height: CGFloat) -> some View {
        let compact: Bool = height < AddEntryView.compactHeight
        let keyGap: CGFloat = compact ? 6 : AddEntryView.rowGap
        let gaps: CGFloat = keyGap * 3
        return EntryLayout(
            keysMin: AddEntryView.minKeyHeight * 4 + gaps,
            keysMax: AddEntryView.maxKeyHeight * 4 + gaps,
            breathing: compact ? 0 : Spec.cardGap
        ) {
            header
            upperArea(compact: compact, tall: height >= 800)
            keyArea(gap: keyGap)
                .padding(.horizontal, Spec.cardPadding)
                .allowsHitTesting(savedAmount == nil)
                // 「已記錄」之後數字鍵整塊變淡，看得出不能再按
                .opacity(savedAmount == nil ? 1 : 0.35)
            saveButton
                .padding(.horizontal, Spec.cardPadding)
                .padding(.top, compact ? AddEntryView.rowGap : Spec.cardGap)
                .padding(.bottom, compact ? 6 : 10)
        }
    }

    // MARK: - 標題列

    private var header: some View {
        HStack(spacing: 4) {
            Button(action: { dismiss() }) {
                Text("取消")
                    .lineLimit(1)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("記帳")
                .specFont(.sectionTitle)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .fixedSize()
            Button(action: { showOptions = true }) {
                Text("備註・日期")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .disabled(savedAmount != nil)
            .accessibilityValue(optionsSpoken)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var isToday: Bool { return Formats.dayString(date) == Formats.dayString(Date()) }

    private var dateLabel: String {
        return isToday ? "今日" : Formats.shortDate(Formats.dayString(date))
    }

    private var trimmedNote: String { return note.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var optionsSpoken: String {
        let memo: String = trimmedNote.isEmpty ? "備註，未填" : "備註，" + trimmedNote
        return "日期，" + dateLabel + "，" + memo + "，必要支出" + (necessary ? "開啟" : "關閉")
    }

    // MARK: - 金額與中段

    /// 金額固定不捲；中段依序試「一般 → 壓緊 → 壓緊且可捲」，多出來的高度留在金額上面
    private func upperArea(compact: Bool, tall: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            amountDisplay(compact: compact, tall: tall)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { panel = .keys }
            // 下緣的間距是「現金｜刷卡」與數字鍵第一列之間的空隙。
            // 加在每個候選上：量高度時算得到，中段改成可捲動時空隙也還在
            ViewThatFits(in: .vertical) {
                middle(tight: false)
                    .padding(.bottom, AddEntryView.rowGap)
                middle(tight: true)
                    .padding(.bottom, 6)
                ScrollView {
                    middle(tight: true)
                }
                .padding(.bottom, 6)
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, Spec.cardPadding)
        .allowsHitTesting(savedAmount == nil)
        .overlay {
            if let amount = savedAmount {
                successOverlay(amount)
            }
        }
    }

    private func middle(tight: Bool) -> some View {
        VStack(spacing: tight ? 6 : AddEntryView.rowGap) {
            locationPill
                // 跟金額下面那行字隔開：加上膠囊的 4pt 透明邊，一般版 16、壓緊版 8
                .padding(.top, tight ? 4 : 12)
                // 膠囊上下各有 4pt 透明邊，加上這裡到分類剛好 16
                .padding(.bottom, tight ? 0 : 4)
            if tight {
                categoryStrip
            } else {
                categoryRow
            }
            amountRow
            methodSwitch
        }
    }

    // MARK: - 金額與位置

    /// 金額下面那一行：付款說明、改過的日期、打過的備註
    private var summaryText: String {
        var parts: [String] = []
        // 刷卡說明跟「輸入金額」用同一行，不另外佔高度
        if paysByCard {
            parts.append("計入信用卡應繳")
        } else if digits.isEmpty {
            parts.append("輸入金額")
        }
        if !isToday { parts.append("日期 " + dateLabel) }
        if !trimmedNote.isEmpty { parts.append("備註 " + String(trimmedNote.prefix(6))) }
        return parts.joined(separator: "・")
    }

    private func amountDisplay(compact: Bool, tall: Bool) -> some View {
        let base: CGFloat = min(amountSize, 76)
        let size: CGFloat = compact ? base * 0.75 : (tall ? base * 1.15 : base)
        let shown: String = digits.isEmpty ? "0" : Formats.money(Double(digits) ?? 0)
        let summary: String = summaryText
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("NT$")
                    .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text3)
                    // 不可折行或縮短；放不下時縮的是後面的金額
                    .lineLimit(1)
                    .fixedSize()
                Text(shown)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(digits.isEmpty ? Theme.stale : Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(reduceMotion ? ContentTransition.identity : ContentTransition.numericText())
                    .animation(reduceMotion ? nil : Motion.amountUpdate, value: digits)
            }
            // 沒有內容也佔著一行，打第一個數字時版面不跳
            Text(summary.isEmpty ? " " : summary)
                .font(.footnote.weight(paysByCard ? .bold : .regular))
                .foregroundStyle(paysByCard ? Theme.accent : Theme.text2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((digits.isEmpty ? "金額，尚未輸入" : "金額 " + shown + " 元") + (paysByCard ? "，計入信用卡應繳" : ""))
    }

    /// 定位中、未取得（虛線、不可點）、查到、這筆不記；日期不是今天就留白（高度固定，下面的按鈕不跳動）
    private var locationPill: some View {
        Group {
            if !isToday {
                // 補記舊帳不帶現在的位置
                Color.clear
            } else {
                switch location.state {
                case .idle, .locating:
                    statusPill(text: "定位中", icon: "mappin.and.ellipse")
                case .found(let street):
                    pillButton(text: skipPlace ? "不記錄位置" : "地點 " + street)
                case .unavailable:
                    statusPill(text: "未取得位置", icon: "mappin.slash")
                }
            }
        }
        .frame(height: 44)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func statusPill(text: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .specFont(.note)
        .foregroundStyle(Theme.text3)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .overlay(
            Capsule().stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }

    private func pillButton(text: String) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            skipPlace.toggle()
        }) {
            HStack(spacing: 6) {
                Image(systemName: skipPlace ? "mappin.slash" : "mappin.and.ellipse")
                Text(text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !skipPlace {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.text3)
                }
            }
            .specFont(.note)
            .foregroundStyle(skipPlace ? Theme.text3 : Theme.text2)
            .padding(.horizontal, 14)
            .frame(minWidth: 44, minHeight: 36)
            .background(Theme.card, in: Capsule())
            .overlay(
                Capsule().stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: skipPlace ? [4, 3] : []))
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(text)
        .accessibilityHint(skipPlace ? "點一下恢復記錄位置" : "點一下，本筆不記錄位置")
    }

    // MARK: - 快捷分類

    private var categoryRow: some View {
        let names: [String] = quickCategories
        // 名稱長或字級大時五欄擠不下，改三欄兩列
        let roomy: Bool = typeSize >= .xxLarge || names.contains { (name: String) -> Bool in name.count > 4 }
        let columns: Int = roomy ? 3 : 5
        // 空字串代表「更多」那一顆
        let cells: [String] = names + [""]
        let starts: [Int] = Array(stride(from: 0, to: cells.count, by: columns))
        return VStack(spacing: AddEntryView.rowGap) {
            ForEach(starts, id: \.self) { (start: Int) in
                HStack(spacing: AddEntryView.rowGap) {
                    ForEach(0..<columns, id: \.self) { (offset: Int) in
                        if start + offset < cells.count {
                            categoryCell(cells[start + offset], inline: false)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
    }

    /// 空間不夠時的單列版：不橫向捲動，只放放得下的完整幾顆＋「更多」（快捷列最多 4 顆）
    private var categoryStrip: some View {
        let names: [String] = quickCategories
        return ViewThatFits(in: .horizontal) {
            stripRow(stripNames(names, count: 4), rigid: true)
            stripRow(stripNames(names, count: 3), rigid: true)
            stripRow(stripNames(names, count: 2), rigid: true)
            // 保底只放一顆；長名稱加大字級仍放不下時縮小字，不超出畫面
            stripRow(stripNames(names, count: 1), rigid: false)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 單列版要放的前 count 顆；目前選中的分類不在裡面就排到第一顆
    private func stripNames(_ names: [String], count: Int) -> [String] {
        var shown: [String] = Array(names.prefix(count))
        if !category.isEmpty && !shown.contains(category) {
            shown.insert(category, at: 0)
            if shown.count > count { shown.removeLast() }
        }
        return shown
    }

    private func stripRow(_ names: [String], rigid: Bool) -> some View {
        // 不用 HStack：它依序給平均寬，排在後面的長名稱會把整列撐出畫面
        StripLayout(spacing: AddEntryView.rowGap) {
            ForEach(names, id: \.self) { (name: String) in
                categoryCell(name, inline: true, rigid: rigid)
            }
            categoryCell("", inline: true, rigid: true)
        }
    }

    /// name 空字串＝「更多」。inline：圖示在字左邊（單列版）；否則圖示在字上面。
    /// rigid：圖示與字維持原寬，不壓縮（單列版量得出放不放得下）；外框仍可平均分寬
    private func categoryCell(_ name: String, inline: Bool, rigid: Bool = false) -> some View {
        let isMore: Bool = name.isEmpty
        let expanded: Bool = isMore && panel == .category
        // 藍色只給目前選中的分類；「更多」展開時用中性底色與向上箭頭
        let selected: Bool = !isMore && category == name
        let shape = RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous)
        let symbol: String = isMore ? (expanded ? "chevron.up" : "ellipsis") : QuickPicks.icon(name)
        let box: CGFloat = min(iconSize, 26)
        let layout: AnyLayout = inline
            ? AnyLayout(HStackLayout(spacing: 6))
            : AnyLayout(VStackLayout(spacing: 3))
        let fill: Color = selected ? Theme.accent.opacity(0.18) : (expanded ? Theme.line : Theme.card)
        let edge: Color = selected ? Theme.accent : (expanded ? Theme.text3 : Theme.line)
        var traits: AccessibilityTraits = AccessibilityTraits()
        if selected { traits = AccessibilityTraits.isSelected }
        return Button(action: {
            if isMore {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                panel = panel == .category ? .keys : .category
            } else {
                pickCategory(name)
            }
        }) {
            layout {
                // 圖示縮進固定的框裡，大字級也不會超出格子
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: box * 1.3, height: box)
                    .foregroundStyle(selected ? Theme.accent : Theme.text3)
                    .accessibilityHidden(true)
                Text(isMore ? "更多" : name)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .fixedSize(horizontal: rigid, vertical: false)
            .padding(.horizontal, inline ? Spec.smallCardPadding : 2)
            .padding(.vertical, 4)
            .frame(maxWidth: CGFloat.infinity, minHeight: AddEntryView.categoryHeight)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(edge, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(isMore ? "更多分類，目前" + (category.isEmpty ? "未分類" : category) : "分類，" + name)
        .accessibilityAddTraits(traits)
    }

    private func pickCategory(_ name: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        category = name
        panel = .keys
    }

    // MARK: - 常用金額

    /// 有任何一個分類湊得出常用金額（含預設與快捷分類）。
    /// 不看目前選的是哪一類，切換分類時這一排才不會忽有忽無
    private var hasAmountData: Bool {
        let entries: [Entry] = store.visibleEntries
        var names: Set<String> = [QuickPicks.defaultCategory]
        for entry in entries {
            names.insert(entry.category)
        }
        return names.contains { (name: String) -> Bool in
            !QuickPicks.amounts(entries, category: name).isEmpty
        }
    }

    /// 有資料就固定佔一排的高度；目前分類沒有常用金額時，同一位置顯示一行說明
    @ViewBuilder
    private var amountRow: some View {
        if hasAmountData {
            let values: [Int] = QuickPicks.amounts(store.visibleEntries, category: category)
            ZStack {
                // 隱形的同款膠囊撐高度：大字級時兩種內容也一樣高
                amountChip(0)
                    .hidden()
                    .accessibilityHidden(true)
                if values.isEmpty {
                    Text("尚無常用金額")
                        .specFont(.note)
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityLabel("尚無常用金額")
                } else {
                    HStack(spacing: AddEntryView.rowGap) {
                        ForEach(values, id: \.self) { (value: Int) in
                            amountChip(value)
                        }
                    }
                }
            }
        }
    }

    private func amountChip(_ value: Int) -> some View {
        let selected: Bool = pickedAmount == value
        return Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            digits = String(value)
            pickedAmount = value
            panel = .keys
        }) {
            Text(Formats.money(Double(value)))
                .specFont(.rowAmount)
                .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? Theme.accent : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(selected ? Theme.accent : Theme.line, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("常用金額 " + Formats.money(Double(value)) + " 元")
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }

    // MARK: - 付款方式

    private var methodSwitch: some View {
        SegmentedPill(titles: ["現金", "刷卡"], selection: $methodIndex, style: .solid, label: "付款方式", icons: ["banknote", "creditcard"])
            // 字級再大會改成上下兩段，把數字鍵擠出畫面
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // MARK: - 數字鍵盤與分類面板

    private let keyRows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["00", "0", "⌫"]
    ]

    /// 分類面板蓋在數字鍵上面（數字鍵只是藏起來），兩者同高，切換時版面不跳
    private func keyArea(gap: CGFloat) -> some View {
        keypad(gap: gap)
            .opacity(panel == .keys ? 1 : 0)
            .allowsHitTesting(panel == .keys)
            .accessibilityHidden(panel != .keys)
            .overlay {
                if panel == .category {
                    categoryPanel(gap: gap)
                }
            }
    }

    /// 鍵高由 EntryLayout 給的總高度平分，最低 44
    private func keypad(gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            ForEach(keyRows, id: \.self) { (row: [String]) in
                HStack(spacing: gap) {
                    ForEach(row, id: \.self) { (key: String) in
                        Button(action: { press(key) }) {
                            Group {
                                if key == "⌫" {
                                    Image(systemName: "delete.left")
                                } else {
                                    Text(key).lineLimit(1).minimumScaleFactor(0.6)
                                }
                            }
                            .font(.system(.title, design: .rounded).weight(.medium))
                            .foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity, minHeight: AddEntryView.minKeyHeight, maxHeight: .infinity)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(key == "⌫" ? "刪除一位" : key)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func press(_ key: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // 金額是點常用金額填的：再按數字鍵就從頭打，不接在後面
        let fromPick: Bool = pickedAmount != nil
        pickedAmount = nil
        if key == "⌫" {
            if !digits.isEmpty { digits.removeLast() }
            return
        }
        if fromPick { digits = "" }
        // 開頭不放 0；最多 8 位數，避免打爆
        if digits.isEmpty && (key == "0" || key == "00") { return }
        if digits.count + key.count > AddEntryView.maxDigits { return }
        digits += key
    }

    private func categoryPanel(gap: CGFloat) -> some View {
        let count: Int = typeSize.isAccessibilitySize ? 2 : 3
        // 空字串代表未分類。全部分類都列（單列版可能放不下某幾顆快捷分類）；
        // 手機記帳用過、快照沒有的快捷分類補在後面
        let known: [String] = categoryNames
        let extra: [String] = quickCategories.filter { (name: String) -> Bool in !known.contains(name) }
        let options: [String] = [""] + known + extra
        // 放得下就整份靠上、不捲動；放不下才捲，底部淡出表示下面還有
        return ViewThatFits(in: .vertical) {
            categoryGrid(options, columns: count, gap: gap)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            ScrollView {
                // 底部多留淡出區的高度，捲到底時最後一排完整露出
                categoryGrid(options, columns: count, gap: gap)
                    .padding(.bottom, AddEntryView.panelFade)
            }
            .scrollIndicatorsFlash(onAppear: true)
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [Color.black, Color.clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: AddEntryView.panelFade)
                }
            }
        }
    }

    /// 不用 LazyVGrid：ViewThatFits 要量得出整份清單的真實高度
    private func categoryGrid(_ options: [String], columns: Int, gap: CGFloat) -> some View {
        let starts: [Int] = Array(stride(from: 0, to: options.count, by: columns))
        return VStack(spacing: gap) {
            ForEach(starts, id: \.self) { (start: Int) in
                HStack(spacing: gap) {
                    ForEach(0..<columns, id: \.self) { (offset: Int) in
                        if start + offset < options.count {
                            categoryTile(options[start + offset])
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func categoryTile(_ name: String) -> some View {
        let selected: Bool = category == name
        let title: String = name.isEmpty ? "未分類" : name
        return Button(action: { pickCategory(name) }) {
            Text(title)
                .font(.body.weight(selected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }

    // MARK: - 存

    private var saveButton: some View {
        let title: String = amountValue.map { (v: Int) -> String in "儲存 " + Formats.money(Double(v)) } ?? "儲存"
        return Button(action: save) {
            Text(title)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(amountValue == nil ? Theme.text2 : Theme.onAccent)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: AddEntryView.saveHeight)
                // 不能按時：淡卡片底＋次要文字色＋細框，仍看得出是按鈕
                .background(amountValue == nil ? Theme.card.opacity(0.6) : Theme.accent, in: RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Spec.smallCardRadius, style: .continuous)
                        .stroke(Theme.line.opacity(amountValue == nil ? 1 : 0), lineWidth: 1)
                )
        }
        .buttonStyle(PressableStyle())
        .disabled(amountValue == nil || savedAmount != nil)
        .opacity(savedAmount == nil ? 1 : 0.35)
        .accessibilityLabel(title)
        .accessibilityHint(amountValue == nil ? "尚未輸入金額" : "儲存本筆記帳")
    }

    private func save() {
        guard let amount = amountValue, savedAmount == nil else { return }
        panel = .keys
        let method: String = paysByCard ? Entry.methodCard : Entry.methodCash
        // 日期不是今天就不寫（現在的位置不是消費地點）
        let wantsPlace: Bool = !skipPlace && isToday
        let place: String = wantsPlace ? (location.street ?? "") : ""
        let entry: Entry = store.record(amount: amount, necessary: necessary, category: category, note: note, date: date, method: method, place: place)
        // 還在查街道：不讓人等，查到後補進這一筆
        if wantsPlace && location.state == .locating {
            let target: String = entry.id
            let keeper: FolderStore = store
            location.whenResolved { (street: String?) in
                if let street = street { keeper.fillPlace(id: target, place: street) }
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if reduceMotion {
            savedAmount = amount
        } else {
            withAnimation(Motion.segmentSwitch) { savedAmount = amount }
        }
        let wait: Double = (store.notice != nil) ? 2.2 : (reduceMotion ? 0.6 : 0.9)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { dismiss() }
    }

    /// 放得下就置中顯示；提示文字太長或字級很大時改成可捲動，不裁字
    private func successOverlay(_ amount: Int) -> some View {
        ViewThatFits(in: .vertical) {
            successContent(amount)
            ScrollView { successContent(amount) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 底色往下多蓋 2pt：下面那排按鈕的框線有一半畫在按鈕範圍外
        .background { Theme.bg.padding(.bottom, -2) }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已記錄 " + Formats.money(Double(amount)) + " 元")
    }

    private func successContent(_ amount: Int) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundStyle(Theme.accent)
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.scale)
            Text("已記錄").font(.title3.weight(.semibold)).foregroundStyle(Theme.text)
            Text(Formats.money(Double(amount)))
                .font(.title.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let notice = store.notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

/// 依實際量到的高度分配四塊：標題列、金額與中段、數字鍵、儲存。
/// 標題列與儲存照自己的高度；數字鍵拿剩下的（夾在最低與最高之間）；中段拿其餘，不夠時自己壓緊
private struct EntryLayout: Layout {
    let keysMin: CGFloat
    let keysMax: CGFloat
    /// 空間夠時金額上方至少留的高度
    let breathing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        return proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let width: CGFloat = bounds.width
        let loose = ProposedViewSize(width: width, height: nil)
        let headerHeight: CGFloat = subviews[0].sizeThatFits(loose).height
        let upperIdeal: CGFloat = subviews[1].sizeThatFits(loose).height
        let saveHeight: CGFloat = subviews[3].sizeThatFits(loose).height
        let rest: CGFloat = max(0, bounds.height - headerHeight - saveHeight)
        let wanted: CGFloat = rest - upperIdeal - breathing
        let keys: CGFloat = min(max(wanted, keysMin), keysMax)
        let upper: CGFloat = max(0, rest - keys)
        let heights: [CGFloat] = [headerHeight, upper, keys, saveHeight]
        var y: CGFloat = bounds.minY
        for index in 0..<heights.count {
            let size = ProposedViewSize(width: width, height: heights[index])
            subviews[index].place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: size)
            y += heights[index]
        }
    }
}

/// 單列分類：寬度夠就平均分；某顆比平均寬就先給它原寬，其餘平分剩下的。
/// 最後一顆（更多）在放不下時仍保留原寬，由前面的分類縮小
private struct StripLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideals: [CGFloat] = idealWidths(subviews)
        var width: CGFloat = ideals.reduce(CGFloat(0), +) + spacing * CGFloat(max(0, subviews.count - 1))
        if let offered = proposal.width, offered.isFinite { width = offered }
        let shares: [CGFloat] = widths(ideals: ideals, available: width)
        var height: CGFloat = 0
        for (index, share) in zip(subviews.indices, shares) {
            let size = ProposedViewSize(width: share, height: proposal.height)
            height = max(height, subviews[index].sizeThatFits(size).height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let shares: [CGFloat] = widths(ideals: idealWidths(subviews), available: bounds.width)
        var x: CGFloat = bounds.minX
        for (index, share) in zip(subviews.indices, shares) {
            let size = ProposedViewSize(width: share, height: bounds.height)
            subviews[index].place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: size)
            x += share + spacing
        }
    }

    private func idealWidths(_ subviews: Subviews) -> [CGFloat] {
        return subviews.map { (subview: LayoutSubview) -> CGFloat in subview.sizeThatFits(.unspecified).width }
    }

    private func widths(ideals: [CGFloat], available: CGFloat) -> [CGFloat] {
        guard let last = ideals.last else { return [] }
        var remaining: CGFloat = max(0, available - spacing * CGFloat(ideals.count - 1))
        if ideals.count > 1 && ideals.reduce(CGFloat(0), +) > remaining {
            let kept: CGFloat = min(last, remaining)
            let share: CGFloat = (remaining - kept) / CGFloat(ideals.count - 1)
            var result: [CGFloat] = Array(repeating: share, count: ideals.count - 1)
            result.append(kept)
            return result
        }
        var result: [CGFloat] = ideals
        var left: Int = ideals.count
        // 由寬到窄分配，長名稱先拿到自己要的寬度
        let order: [Int] = ideals.indices.sorted { (a: Int, b: Int) -> Bool in ideals[a] > ideals[b] }
        for index in order {
            result[index] = max(ideals[index], remaining / CGFloat(left))
            remaining -= result[index]
            left -= 1
        }
        return result
    }
}

/// 右上「備註・日期」開的面板：日期、備註、必要支出
private struct EntryOptionsSheet: View {
    @Binding var date: Date
    @Binding var note: String
    @Binding var necessary: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("日期", selection: $date, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .frame(minHeight: 44)
                    TextField("備註（選填）", text: $note)
                        .submitLabel(.done)
                        .frame(minHeight: 44)
                }
                .listRowBackground(Theme.card)
                Section {
                    Toggle("必要支出", isOn: $necessary)
                        .frame(minHeight: 44)
                } footer: {
                    Text("必要支出僅供標記，金額照常計入")
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("備註・日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.bg)
    }
}
