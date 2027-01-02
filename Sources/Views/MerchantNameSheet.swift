// 角色：店名命名的畫面零件。明細裡認不出的列多一顆「命名」膠囊（NamePill），
// 點整列由底部升起 MerchantNameSheet：看帳單名稱、打店名、儲存；命名過的可以還原。
// 當日明細與分類明細共用，兩邊行為一致。
import SwiftUI

/// 點了哪一列
struct MerchantNameTarget: Identifiable {
    /// 帳單名稱
    let raw: String
    var id: String { return raw }
}

extension Snapshot {
    /// 快照裡同一個帳單名稱有幾筆（改一次全部一起換）
    func itemCount(raw: String) -> Int {
        var count: Int = 0
        for month in months {
            for day in month.daily {
                count += day.items.filter { (item: DayItem) -> Bool in item.titleRaw == raw }.count
            }
        }
        return count
    }
}

/// 只是標示，點擊由整列接手
struct NamePill: View {
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "pencil")
            Text("命名")
        }
        .font(.system(size: size, weight: .bold))
        .foregroundStyle(Theme.accent)
        .lineLimit(1)
        .padding(.horizontal, 12)
        // 上下留白要小：膠囊跟副標同一行，太高會把那一列撐得比別列高
        .padding(.vertical, 1)
        .background(Theme.accent.opacity(0.16), in: Capsule())
        .overlay(Capsule().stroke(Theme.sideEdge, lineWidth: 1))
        .fixedSize()
    }
}

/// 已命名的列在店名旁的筆形圖示
struct NamedMark: View {
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13

    var body: some View {
        Image(systemName: "pencil")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Theme.accent)
    }
}

struct MerchantNameSheet: View {
    @ObservedObject var store: FolderStore
    let target: MerchantNameTarget
    /// 同一個帳單名稱的筆數
    let sameCount: Int

    @State private var text: String = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focused: Bool

    /// XXL 起底部固定區加上還原鈕，在小螢幕半版面板會蓋住輸入框
    private var largeType: Bool {
        return typeSize >= .xxLarge
    }

    /// 打開面板當下的店名。儲存後面板收起的期間版面不能再變（「還原帳單名稱」冒出來或消失，
    /// 正在做按下動畫的「儲存」鈕會慢半拍移動、蓋到它）
    @State private var nameAtOpen: String? = nil

    private var currentName: String {
        return nameAtOpen ?? store.merchantNames[target.raw]?.name ?? ""
    }

    private var cleaned: String {
        return MerchantNames.clean(text)
    }

    /// 空白時只有「原本已命名、把字清掉」可以存（等於還原）
    private var canSave: Bool {
        if cleaned.isEmpty { return !currentName.isEmpty }
        return MerchantNames.problem(cleaned) == nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("編輯店名")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                rawBox
                field
                // 大字級時固定在底部的區塊太高會蓋住輸入框，還原鈕改放進捲動內容
                if largeType { restoreButton }
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 12)
        }
        // 固定在底部：鍵盤升起時按鈕跟著上移，不會被蓋住
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .presentationDetents(largeType ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.card)
        .onAppear {
            nameAtOpen = currentName
            text = currentName
            // 還沒命名的筆打開就能打字；面板升起途中設焦點會被系統忽略，所以晚一點
            if currentName.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focused = true }
            }
        }
    }

    private var rawBox: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("帳單名稱")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.text3)
            Text(target.raw)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("店名")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.text3)
            TextField("", text: $text, prompt: Text("輸入店名").foregroundStyle(Theme.text3))
                .font(.body)
                .foregroundStyle(Theme.text)
                .submitLabel(.done)
                .accessibilityLabel("店名")
                .focused($focused)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Theme.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.accent, lineWidth: 1.5))
                // 文字框本身只有一行高，框內上下留白點了也要能叫出鍵盤
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
            if let problem = MerchantNames.problem(cleaned) {
                hint(problem, color: Theme.text)
            } else if sameCount >= 2 {
                hint("同店 \(sameCount) 筆一併套用", color: Theme.text3)
            }
        }
    }

    private func hint(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold).monospacedDigit())
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Button(action: { dismiss() }) {
                    buttonLabel("取消")
                        .foregroundStyle(Theme.accent)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.sideEdge, lineWidth: 1))
                }
                .buttonStyle(PressableStyle())
                Button(action: { save(cleaned) }) {
                    // 不能按時整顆變淡、拿掉藍底，打了字才亮起來
                    buttonLabel("儲存")
                        .foregroundStyle(canSave ? Theme.onAccent : Theme.text3)
                        .background(canSave ? Theme.accent : Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .opacity(canSave ? 1 : 0.45)
                }
                .buttonStyle(PressableStyle())
                .disabled(!canSave)
            }
            if !largeType { restoreButton }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.card)
    }

    private func buttonLabel(_ title: String) -> some View {
        Text(title)
            .font(.body.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private var restoreButton: some View {
        if !currentName.isEmpty {
            Button(action: { save("") }) {
                Text("還原帳單名稱")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func save(_ name: String) {
        store.setMerchantName(raw: target.raw, name: name, sameCount: sameCount)
        dismiss()
    }
}
