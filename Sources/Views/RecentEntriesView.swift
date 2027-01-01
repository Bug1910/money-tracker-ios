// 角色：手機上「記帳紀錄」的零件：排序與分今日的算法、點開後的半版清單、左滑刪除與「復原」提示。
// 集中在一個檔，狀態字與排序規則只有一份，首頁與清單不會各講各的。
import SwiftUI

/// 排序、分今日、取時間的共用算法
enum RecentEntries {
    /// 新的在上；時間字串相同時用 id 決定先後，重新讀取後列的順序才不會互換
    static func newestFirst(_ entries: [Entry]) -> [Entry] {
        return entries.sorted { (a: Entry, b: Entry) -> Bool in
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.id > b.id
        }
    }

    static func ofToday(_ entries: [Entry]) -> [Entry] {
        let key: String = Formats.dayString(Date())
        return newestFirst(entries.filter { (e: Entry) -> Bool in e.date == key })
    }

    static func beforeToday(_ entries: [Entry]) -> [Entry] {
        let key: String = Formats.dayString(Date())
        return newestFirst(entries.filter { (e: Entry) -> Bool in e.date != key })
    }

    static func total(_ entries: [Entry]) -> Double {
        var sum: Double = 0
        // 退款不計，跟「今日花費」同一個口徑
        for entry in entries where entry.amount > 0 { sum += entry.amount }
        return sum
    }

    /// 記帳當下的時分 "HH:mm"；時間戳格式不對是 nil
    static func clock(_ stamp: String) -> String? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime]
        guard let date = parser.date(from: stamp) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

/// 半版的「記帳紀錄」清單
struct RecentEntriesSheet: View {
    let snapshot: Snapshot
    @ObservedObject var store: FolderStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 先前紀錄只列最近這麼多筆：記帳檔會一直累積，舊帳在這裡沒有用途
    private static let earlierLimit: Int = 30

    var body: some View {
        let all: [Entry] = store.visibleEntries
        let todayList: [Entry] = RecentEntries.ofToday(all)
        let earlierList: [Entry] = Array(RecentEntries.beforeToday(all).prefix(RecentEntriesSheet.earlierLimit))
        let ids: [String] = (todayList + earlierList).map { (e: Entry) -> String in e.id }
        return NavigationStack {
            Group {
                if ids.isEmpty {
                    emptyState
                } else {
                    list(todayList: todayList, earlierList: earlierList)
                        .animation(reduceMotion ? nil : .default, value: ids)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { undoArea }
            .navigationTitle("記帳紀錄")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .tint(Theme.accent)
    }

    private var emptyState: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "tray")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.text2)
                    .accessibilityHidden(true)
                Text("尚無記帳紀錄")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                if let text = store.notice {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }

    private func list(todayList: [Entry], earlierList: [Entry]) -> some View {
        List {
            Section {
                if todayList.isEmpty {
                    Text("今日尚無記帳")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                } else {
                    ForEach(todayList) { (entry: Entry) in
                        row(entry, isToday: true)
                    }
                }
            } header: {
                todayHeader(todayList)
            }
            .listRowBackground(Theme.card)

            if !earlierList.isEmpty {
                Section("先前紀錄") {
                    ForEach(earlierList) { (entry: Entry) in
                        row(entry, isToday: false)
                    }
                }
                .listRowBackground(Theme.card)
            }

            Section {
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("左滑刪除")
                    // 刪除失敗時那一筆會自己回到清單，要在這裡交代原因
                    if let text = store.notice { Text(text) }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func todayHeader(_ todayList: [Entry]) -> some View {
        // 只有一筆時合計等於那一列的金額，不重複列
        var sum: String? = nil
        if todayList.count >= 2 {
            sum = "合計 " + Formats.money(RecentEntries.total(todayList))
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text("今日")
                Spacer(minLength: 8)
                if let text = sum { Text(text).monospacedDigit() }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("今日")
                if let text = sum { Text(text).monospacedDigit() }
            }
        }
    }

    private func row(_ entry: Entry, isToday: Bool) -> some View {
        entryRow(entry, isToday: isToday)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if !snapshot.isMatched(entry) {
                    Button(role: .destructive) {
                        withAnimation(reduceMotion ? nil : .default) { store.remove(entry) }
                    } label: {
                        Label("刪除", systemImage: "trash")
                    }
                    // 清單整體是藍色系，刪除鈕不用系統預設的警示色
                    .tint(Theme.stale)
                }
            }
    }

    private func statusText(_ entry: Entry) -> String {
        if snapshot.isMatched(entry) { return "已對帳" }
        if store.isPending(entry) { return "待同步" }
        return "已儲存"
    }

    /// 今日的列寫時分，先前的列寫日期
    private func whenText(_ entry: Entry, isToday: Bool) -> String {
        if isToday, let time = RecentEntries.clock(entry.createdAt) { return time }
        return Formats.shortDate(entry.date)
    }

    private func entryRow(_ entry: Entry, isToday: Bool) -> some View {
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    rowLabels(entry, isToday: isToday)
                    rowAmount(entry.amount)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    rowLabels(entry, isToday: isToday)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    rowAmount(entry.amount)
                        .layoutPriority(1)
                }
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    /// 店家與地址不限行數，才不會被截掉
    private func rowLabels(_ entry: Entry, isToday: Bool) -> some View {
        let detail: String = whenText(entry, isToday: isToday) + "　" + statusText(entry)
        return VStack(alignment: .leading, spacing: 2) {
            Text(entry.title)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if let text = entry.detailLine {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(detail)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let method = entry.methodLabel {
                Text(method)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.accent.opacity(0.16), in: Capsule())
            }
        }
    }

    private func rowAmount(_ value: Double) -> some View {
        Text(Formats.money(value))
            .font(.body.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    // MARK: - 復原

    /// 首頁底部那顆「復原」被面板蓋住，面板裡要自己放一份
    private var undoArea: some View {
        VStack(spacing: 0) {
            if let removed = store.lastRemoved {
                UndoBar(amount: removed.amount) {
                    withAnimation(reduceMotion ? nil : .default) { store.undoRemove() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: store.lastRemoved?.id)
    }
}

/// 「已刪除 N／復原」提示列
private struct UndoBar: View {
    let amount: Double
    let undo: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                message
                Spacer(minLength: 8)
                button
            }
            VStack(alignment: .leading, spacing: 0) {
                message.padding(.top, 8)
                button
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    private var message: some View {
        Text("已刪除 " + Formats.money(amount))
            .font(.subheadline.monospacedDigit())
            .foregroundStyle(Theme.text)
    }

    /// 尺寸放在按鈕標籤裡面，整塊 64×44 都能點（放在按鈕外面只有兩個字可點）
    private var button: some View {
        Button(action: undo) {
            Text("復原")
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 64, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }
}
