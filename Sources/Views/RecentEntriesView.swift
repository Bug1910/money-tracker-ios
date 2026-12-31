// 角色：手機上「記帳紀錄」的全部零件：首頁那一列「今日記帳」、點開後的半版清單、左滑刪除與「復原」提示。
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
        for entry in entries { sum += entry.amount }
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

/// 首頁的「今日記帳 N 筆」：最新一筆的金額用大字，剛記完一眼就能核對
struct HomeRecentRow: View {
    /// 今日的記帳，新的在前
    let todayEntries: [Entry]
    let action: () -> Void
    @ScaledMetric(relativeTo: .title2) private var amountSize: CGFloat = 26

    private var latest: Entry? {
        return todayEntries.first
    }

    private var countText: String {
        return "今日記帳 \(todayEntries.count) 筆"
    }

    /// 只有一筆時合計跟下面的大字金額是同一個數字，所以兩筆以上才給
    private var totalText: String? {
        if todayEntries.count < 2 { return nil }
        return "合計 " + Formats.money(RecentEntries.total(todayEntries))
    }

    /// 「18:05 超商」；沒有分類就只寫時間
    private func latestTitle(_ entry: Entry) -> String {
        var parts: [String] = []
        if let time = RecentEntries.clock(entry.createdAt) { parts.append(time) }
        if !entry.category.isEmpty && entry.category != "(未分類)" { parts.append(entry.category) }
        return parts.isEmpty ? "最新一筆" : parts.joined(separator: " ")
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.text2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("開啟記帳紀錄")
        .accessibilityAction { action() }
    }

    @ViewBuilder
    private var content: some View {
        if let entry = latest {
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        smallText(countText)
                        Spacer(minLength: 8)
                        if let total = totalText { smallText(total) }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        smallText(countText)
                        if let total = totalText { smallText(total) }
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        titleText(latestTitle(entry))
                        Spacer(minLength: 8)
                        amount(entry)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        titleText(latestTitle(entry))
                        amount(entry)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                titleText(countText)
                smallText("點按查看記帳紀錄")
            }
        }
    }

    private func smallText(_ text: String) -> some View {
        Text(text)
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Theme.text2)
    }

    private func titleText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
    }

    private func amount(_ entry: Entry) -> some View {
        NumberText(value: entry.amount, font: .system(size: amountSize, weight: .semibold))
    }

    private var spoken: String {
        guard let entry = latest else { return countText }
        var text: String = countText
        if let total = totalText { text += "，" + total + " 元" }
        text += "，最新 " + latestTitle(entry)
        text += "，" + Formats.money(entry.amount) + " 元"
        return text
    }
}

/// 半版的「記帳紀錄」清單
struct RecentEntriesSheet: View {
    let snapshot: Snapshot
    @ObservedObject var store: FolderStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                    Text("左滑可刪除")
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
        if snapshot.isMatched(entry) { return "已入帳" }
        if store.isPending(entry) { return "待同步" }
        return "已同步"
    }

    /// 今日的列寫時分，先前的列寫日期
    private func whenText(_ entry: Entry, isToday: Bool) -> String {
        if isToday, let time = RecentEntries.clock(entry.createdAt) { return time }
        return Formats.shortDate(entry.date)
    }

    private func entryRow(_ entry: Entry, isToday: Bool) -> some View {
        let name: String = Formats.category(entry.category)
        let detail: String = whenText(entry, isToday: isToday) + "　" + statusText(entry)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                rowLabels(name: name, detail: detail)
                Spacer(minLength: 0)
                rowAmount(entry.amount)
            }
            VStack(alignment: .leading, spacing: 4) {
                rowLabels(name: name, detail: detail)
                rowAmount(entry.amount)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func rowLabels(name: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).foregroundStyle(Theme.text)
            Text(detail)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Theme.text2)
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

    private var button: some View {
        Button("復原", action: undo)
            .font(.subheadline.weight(.semibold))
            .frame(minWidth: 44, minHeight: 44)
    }
}
