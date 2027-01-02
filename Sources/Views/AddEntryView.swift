// 角色：記帳畫面（v11「常駐按鈕」）。打開就是大數字鍵盤，打金額、按「儲存」就完成，其他都不用管。
// 分類、日期、備註、必要支出是數字鍵上方的四顆常駐按鈕；日期預設今天、分類交給電腦猜。
// 按鈕上方是「現金｜刷卡」切換（v20），每次打開都回到現金；刷卡的筆算進信用卡應繳，不扣存款。
// 點「分類」或「日期」時，數字鍵的位置換成分類按鈕或日期滾輪；點「備註」時換成輸入列，貼在系統鍵盤上緣。
// 存下去先進手機本機佇列（資料不會丟），再背景補寫雲端資料夾；寫不進去會在這裡說明。
// 存完：成功觸覺回饋＋打勾提示（蓋在金額與按鈕區，不疊在數字鍵上），自動關閉；首頁立刻反映。
import SwiftUI
import UIKit

struct AddEntryView: View {
    @ObservedObject var store: FolderStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 數字鍵所在位置目前顯示什麼
    private enum Panel {
        case keys
        case category
        case date
    }

    @State private var digits: String = ""
    @State private var panel: Panel = .keys
    @State private var noteMode: Bool = false
    @State private var necessary = false
    /// 0 現金／1 刷卡。畫面每次打開都是新的，所以一定回到現金
    @State private var methodIndex: Int = 0
    @State private var category: String = ""
    @State private var note: String = ""
    @State private var date: Date = Date()
    @State private var savedAmount: Int? = nil
    @FocusState private var noteFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 64

    private static let maxDigits = 8
    /// 可用高度低於此值視為矮螢幕（例如 375×667、320×693），改用窄按鈕與矮數字鍵
    private static let compactHeight: CGFloat = 680
    /// XXL 以上的按鈕比較高，加上付款切換後，要更早改用矮版面
    private static let largeTypeCompactHeight: CGFloat = 760

    private var paysByCard: Bool { return methodIndex == 1 }

    private var amountValue: Int? {
        guard let v = Int(digits), v > 0 else { return nil }
        return v
    }

    private var categoryNames: [String] {
        var names: [String] = []
        if let snap = store.snapshot {
            for month in snap.months {
                for item in month.categories where item.name != "(未分類)" && item.name != "未分類" && !names.contains(item.name) {
                    names.append(item.name)
                }
            }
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
            content(compact: proxy.size.height < (typeSize >= .xxLarge ? AddEntryView.largeTypeCompactHeight : AddEntryView.compactHeight))
        }
        .background(Theme.bg.ignoresSafeArea())
        // 再大的字級會讓數字鍵與四顆按鈕放不進同一個畫面
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onChange(of: category) { (_: String, newValue: String) in
            if !newValue.isEmpty { necessary = necessaryNames.contains(newValue) }
        }
        .onChange(of: methodIndex) { (_: Int, _: Int) in
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        .onChange(of: noteFocused) { (_: Bool, focused: Bool) in
            if !focused { noteMode = false }
        }
    }

    private func content(compact: Bool) -> some View {
        VStack(spacing: 0) {
            header
            upperArea(compact: compact)
            if noteMode {
                noteBar
            } else {
                lowerArea(compact: compact)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: noteMode)
    }

    // MARK: - 上半部

    private var header: some View {
        HStack {
            Button("取消") { dismiss() }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            Spacer()
            Text("記帳").font(.headline).foregroundStyle(Theme.text)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    /// 金額＋四顆按鈕（打備註時只剩金額與已選分類）。儲存成功提示只蓋這一塊
    private func upperArea(compact: Bool) -> some View {
        VStack(spacing: compact ? 4 : 8) {
            amountDisplay(compact: compact)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { closeExtras() }
            if noteMode {
                noteSummary
            } else {
                // 跟下面四顆按鈕多留一段距離，避免誤按
                methodSwitch
                    .padding(.bottom, compact ? 8 : 10)
                optionButtons(compact: compact)
                if !compact {
                    necessaryNote
                }
            }
        }
        .allowsHitTesting(savedAmount == nil)
        .overlay {
            if let amount = savedAmount {
                successOverlay(amount)
            }
        }
    }

    private func amountDisplay(compact: Bool) -> some View {
        let base: CGFloat = min(amountSize, 80)
        let size: CGFloat = compact ? base * 0.75 : base
        let shown: String = digits.isEmpty ? "0" : Formats.money(Double(digits) ?? 0)
        return VStack(spacing: compact ? 0 : 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("NT$")
                    .font(.system(size: size * 0.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.text2)
                    // 不可折行或縮短；放不下時縮的是後面的金額
                    .lineLimit(1)
                    .fixedSize()
                Text(shown)
                    .font(.system(size: size, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(digits.isEmpty ? Theme.text2.opacity(0.5) : Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: digits)
            }
            // 刷卡說明跟「輸入金額」用同一行，不另外佔高度
            if paysByCard {
                Text("計入信用卡應繳")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else if digits.isEmpty {
                Text("輸入金額")
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((digits.isEmpty ? "金額，尚未輸入" : "金額 " + shown + " 元") + (paysByCard ? "，計入信用卡應繳" : ""))
    }

    // MARK: - 付款方式

    private var methodSwitch: some View {
        SegmentedPill(titles: ["現金", "刷卡"], selection: $methodIndex, style: .solid, label: "付款方式", icons: ["banknote", "creditcard"])
            .frame(width: 232)
            // 字級再大會改成上下兩段，把數字鍵擠出畫面
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var dateLabel: String {
        if Formats.dayString(date) == Formats.dayString(Date()) { return "今日" }
        return Formats.shortDate(Formats.dayString(date))
    }

    // MARK: - 四顆常駐按鈕

    /// 矮螢幕且字級不大時排成一列 4 顆；其餘排 2×2（大字級在一列裡放不下）
    @ViewBuilder
    private func optionButtons(compact: Bool) -> some View {
        if compact && typeSize <= DynamicTypeSize.xLarge {
            HStack(spacing: 6) {
                categoryButton(compact: compact, narrow: true)
                dateButton(compact: compact, narrow: true)
                noteButton(compact: compact, narrow: true)
                necessaryButton(compact: compact, narrow: true)
            }
            .padding(.horizontal, 16)
        } else {
            VStack(spacing: compact ? 6 : 8) {
                HStack(spacing: 8) {
                    categoryButton(compact: compact, narrow: false)
                    dateButton(compact: compact, narrow: false)
                }
                HStack(spacing: 8) {
                    noteButton(compact: compact, narrow: false)
                    necessaryButton(compact: compact, narrow: false)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func categoryButton(compact: Bool, narrow: Bool) -> some View {
        let name: String = category.isEmpty ? "未分類" : category
        // 矮版面沒有小標，未選時直接寫「分類」才認得出這顆按鈕
        let short: String = category.isEmpty ? "分類" : category
        return Button(action: { togglePanel(.category) }) {
            chip(label: "分類", value: compact ? short : name, icon: "square.grid.2x2", compact: compact, narrow: narrow)
                .modifier(ChipLook(filled: !category.isEmpty, solid: false, active: panel == .category))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("分類，" + name)
    }

    private func dateButton(compact: Bool, narrow: Bool) -> some View {
        let changed: Bool = Formats.dayString(date) != Formats.dayString(Date())
        return Button(action: { togglePanel(.date) }) {
            chip(label: "日期", value: dateLabel, icon: "calendar", compact: compact, narrow: narrow)
                .modifier(ChipLook(filled: changed, solid: false, active: panel == .date))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("日期，" + dateLabel)
    }

    private func noteButton(compact: Bool, narrow: Bool) -> some View {
        let trimmed: String = note.trimmingCharacters(in: .whitespacesAndNewlines)
        // 只取開頭幾個字，避免出現省略號
        let head: String = String(trimmed.prefix(narrow ? 4 : 6))
        let value: String = trimmed.isEmpty ? "備註" : head
        return Button(action: openNote) {
            chip(label: nil, value: value, icon: "pencil", compact: compact, narrow: narrow)
                .modifier(ChipLook(filled: !trimmed.isEmpty, solid: false, active: false))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(trimmed.isEmpty ? "備註，未填" : "備註，" + trimmed)
    }

    private func necessaryButton(compact: Bool, narrow: Bool) -> some View {
        let icon: String = necessary ? "checkmark.circle.fill" : "circle"
        return Button(action: { necessary.toggle() }) {
            chip(label: nil, value: "必要支出", icon: icon, compact: compact, narrow: narrow)
                .modifier(ChipLook(filled: necessary, solid: true, active: false))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("必要支出")
        .accessibilityValue(necessary ? "開啟" : "關閉")
        .accessibilityHint(AddEntryView.necessaryHelp)
    }

    private static let necessaryHelp: String = "僅供標記，金額照常計入"

    /// 「必要支出」開啟時的一行說明。位置一直留著、只切換顯示，按鈕與數字鍵才不會跳動；矮螢幕放不下，不顯示
    private var necessaryNote: some View {
        Text("必要支出" + AddEntryView.necessaryHelp)
            .font(.footnote)
            .foregroundStyle(Theme.text2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 16)
            .opacity(necessary ? 1 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: necessary)
            .accessibilityHidden(true)
    }

    /// 按鈕內容：窄版圖示在上；矮版圖示在左；一般版有小標，橫排放不下就改上下排
    @ViewBuilder
    private func chip(label: String?, value: String, icon: String, compact: Bool, narrow: Bool) -> some View {
        if narrow {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.body)
                chipText(value, font: .footnote)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        } else if let label = label, !compact {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(label).font(.footnote).opacity(0.7).lineLimit(1)
                    chipText(value, font: .body)
                }
                VStack(spacing: 2) {
                    Text(label).font(.footnote).opacity(0.7).lineLimit(1)
                    chipText(value, font: .body)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        } else {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.body)
                chipText(value, font: .body)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: compact ? 46 : 52)
            .contentShape(Rectangle())
        }
    }

    private func chipText(_ value: String, font: Font) -> some View {
        Text(value)
            .font(font)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    private func togglePanel(_ target: Panel) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        panel = (panel == target) ? .keys : target
    }

    private func openNote() {
        panel = .keys
        noteMode = true
    }

    /// 點金額區：收起鍵盤或面板，回到數字鍵
    private func closeExtras() {
        noteFocused = false
        noteMode = false
        panel = .keys
    }

    // MARK: - 下半部（數字鍵／分類／日期）

    private func lowerArea(compact: Bool) -> some View {
        let keyHeight: CGFloat = compact ? 48 : 58
        let gap: CGFloat = compact ? 6 : 8
        // 三種面板同高，切換時上方按鈕不會跳動
        let panelHeight: CGFloat = keyHeight * 4 + gap * 3
        return VStack(spacing: 0) {
            Group {
                switch panel {
                case .keys:
                    keypad(keyHeight: keyHeight, gap: gap)
                case .category:
                    categoryPanel(gap: gap)
                case .date:
                    datePanel(height: panelHeight)
                }
            }
            .frame(height: panelHeight)
            .padding(.horizontal, 16)
            .padding(.top, gap)
            saveButton(fullWidth: true)
                .padding(.horizontal, 16)
                .padding(.vertical, compact ? 8 : 12)
        }
        .allowsHitTesting(savedAmount == nil)
        // 「已記錄」之後數字鍵與儲存鈕整塊變淡，看得出不能再按
        .opacity(savedAmount == nil ? 1 : 0.35)
    }

    private func categoryPanel(gap: CGFloat) -> some View {
        let count: Int = typeSize.isAccessibilitySize ? 2 : 3
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: gap), count: count)
        // 空字串代表未分類
        let options: [String] = [""] + categoryNames
        return ScrollView {
            LazyVGrid(columns: columns, spacing: gap) {
                ForEach(options, id: \.self) { (name: String) in
                    categoryTile(name)
                }
            }
        }
    }

    private func categoryTile(_ name: String) -> some View {
        let selected: Bool = category == name
        let title: String = name.isEmpty ? "未分類" : name
        return Button(action: { pickCategory(name) }) {
            chipText(title, font: .body.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(selected ? Theme.accent : Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }

    private func pickCategory(_ name: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        category = name
        panel = .keys
    }

    private func datePanel(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            DatePicker("日期", selection: $date, in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .frame(height: height - 44)
                .clipped()
            Button("確定") { panel = .keys }
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .tint(Theme.accent)
    }

    // MARK: - 備註輸入

    /// 打備註時仍要看得到已選分類
    private var noteSummary: some View {
        let name: String = category.isEmpty ? "未分類" : category
        return chipText("分類　" + name, font: .subheadline.weight(.semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
    }

    private var noteBar: some View {
        HStack(spacing: 8) {
            TextField("備註（選填）", text: $note)
                .focused($noteFocused)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.accent, lineWidth: 1.5)
                )
                .onAppear {
                    // 等輸入框進到畫面上，焦點才設得進去
                    DispatchQueue.main.async { noteFocused = true }
                }
            saveButton(fullWidth: false)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - 數字鍵盤

    private let keyRows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["00", "0", "⌫"]
    ]

    private func keypad(keyHeight: CGFloat, gap: CGFloat) -> some View {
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
                            .frame(maxWidth: .infinity, minHeight: keyHeight, maxHeight: keyHeight)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(key == "⌫" ? "刪除一位" : key)
                    }
                }
            }
        }
    }

    private func press(_ key: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if key == "⌫" {
            if !digits.isEmpty { digits.removeLast() }
            return
        }
        // 開頭不放 0；最多 8 位數，避免打爆
        if digits.isEmpty && (key == "0" || key == "00") { return }
        if digits.count + key.count > AddEntryView.maxDigits { return }
        digits += key
    }

    // MARK: - 存

    /// 一般時是整寬大鍵；打備註時縮成輸入框旁的小鍵（全畫面只有這一個「儲存」）
    private func saveButton(fullWidth: Bool) -> some View {
        Button(action: save) {
            Text("儲存")
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(amountValue == nil ? Theme.text2 : Theme.onAccent)
                .padding(.horizontal, 20)
                .frame(maxWidth: fullWidth ? CGFloat.infinity : nil, minHeight: 56)
                // 不能按時：淡卡片底＋次要文字色＋細框，仍看得出是按鈕
                .background(amountValue == nil ? Theme.card.opacity(0.6) : Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.line.opacity(amountValue == nil ? 1 : 0), lineWidth: 1)
                )
        }
        .buttonStyle(PressableStyle())
        .disabled(amountValue == nil || savedAmount != nil)
        .accessibilityLabel("儲存")
        .accessibilityHint(amountValue == nil ? "尚未輸入金額" : "儲存本筆記帳")
    }

    private func save() {
        guard let amount = amountValue else { return }
        noteFocused = false
        noteMode = false
        panel = .keys
        let method: String = paysByCard ? Entry.methodCard : Entry.methodCash
        store.record(amount: amount, necessary: necessary, category: category, note: note, date: date, method: method)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if reduceMotion {
            savedAmount = amount
        } else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { savedAmount = amount }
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
                .transition(.scale)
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
                    .padding(.horizontal, 32)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

/// 常駐按鈕外觀：空白＝細框；已填＝藍底淡色＋藍框；solid（必要支出開啟）＝實心藍底
private struct ChipLook: ViewModifier {
    let filled: Bool
    let solid: Bool
    let active: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let fill: Color = filled ? (solid ? Theme.accent : Theme.accent.opacity(0.18)) : Theme.card
        let ink: Color = (filled && solid) ? Theme.onAccent : Theme.text
        let edge: Color = (filled || active) ? Theme.accent : Theme.line
        return content
            .foregroundStyle(ink)
            .background(fill, in: shape)
            .overlay(shape.stroke(edge, lineWidth: active ? 2 : 1))
    }
}
