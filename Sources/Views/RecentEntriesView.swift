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
        // 各筆淨額：退款是負數，一起加；金額待補的不算
        for entry in entries where !entry.isAmountMissing { sum += entry.amount }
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
            // 復原提示自己佔高度：顯示期間清單跟著縮短，不會蓋在任何一列上
            VStack(spacing: 0) {
                Group {
                    if ids.isEmpty {
                        emptyState
                    } else {
                        list(todayList: todayList, earlierList: earlierList)
                            .animation(reduceMotion ? nil : Motion.segmentSwitch, value: ids)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                undoArea
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("記帳紀錄")
            .navigationBarTitleDisplayMode(.inline)
            // 大字級時捲上來的列不可透過導覽列疊在標題上
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .modifier(HardTopEdge())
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
            // 「今日記帳　合計」是清單裡的一列，不是區段標頭：捲到舊帳時它跟著捲走，置頂的換成「先前紀錄」，
            // 舊帳才不會看起來像今天的；一般的列在刪除、復原後一定跟著更新（置頂標頭不會）
            Section {
                todayHeader(todayList, all: todayList + earlierList)
                    // 不透明底：別的列捲動時不會透出來疊在一起
                    .listRowBackground(Theme.bg)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 0, trailing: 16))
            }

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
        .listSectionSpacing(8)
        // 清單預設的上方留白拿掉，跟標題列的間隔放在「今日」列自己身上
        .contentMargins(.top, 0, for: .scrollContent)
    }

    /// 清單最上面的「今日記帳　合計」；有金額待補或待同步時下面才有說明，各一行
    private func todayHeader(_ todayList: [Entry], all: [Entry]) -> some View {
        // 只有一筆時合計等於那一列的金額，不重複列
        var sum: String? = nil
        if todayList.count >= 2 {
            sum = "合計 " + Formats.signed(RecentEntries.total(todayList))
        }
        let missing: Int = todayList.filter { (e: Entry) -> Bool in e.isAmountMissing }.count
        let waiting: Int = all.filter { (e: Entry) -> Bool in store.isPending(e) }.count
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text("今日記帳").lineLimit(1)
                    Spacer(minLength: 8)
                    if let text = sum { Text(text).monospacedDigit().lineLimit(1) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日記帳")
                    if let text = sum { Text(text).monospacedDigit() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if missing > 0 {
                // App 沒有改金額的功能，只能刪掉重記
                headerNote("金額待補 \(missing) 筆，未計入合計，請刪除後重新記帳")
            }
            if waiting > 0 {
                headerNote(pendingText(waiting))
            }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 一行放不下時先在「，」後換行，避免詞從中間折開
    private func headerNote(_ text: String) -> some View {
        var parts: [String] = text.components(separatedBy: "，")
        for index in parts.indices.dropLast() { parts[index] += "，" }
        return ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1)
            // 三段時先試只換一次行
            if parts.count > 2 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(parts.dropLast().joined()).lineLimit(1)
                    Text(parts[parts.count - 1]).lineLimit(1)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(parts, id: \.self) { (part: String) in
                    Text(part).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.footnote.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    /// 沒有可寫的記帳檔時不能寫「將自動同步」
    private func pendingText(_ count: Int) -> String {
        let canSync: Bool = store.folderName != nil && (!store.fileMode || store.entriesFileName != nil)
        if canSync { return "待同步 \(count) 筆，已存於本機，將自動同步" }
        return "待同步 \(count) 筆，請至設定選擇記帳檔"
    }

    private func row(_ entry: Entry, isToday: Bool) -> some View {
        entryRow(entry, isToday: isToday)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                if !snapshot.isMatched(entry) {
                    Button(role: .destructive) {
                        withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { store.remove(entry) }
                    } label: {
                        Label("刪除", systemImage: "trash")
                    }
                    // 清單整體是藍色系，刪除鈕不用系統預設的警示色
                    .tint(Theme.stale)
                }
            }
    }

    /// 今日的列寫時分，先前的列寫日期
    private func whenText(_ entry: Entry, isToday: Bool) -> String {
        if isToday, let time = RecentEntries.clock(entry.createdAt) { return time }
        return Formats.shortDate(entry.date)
    }

    private func entryRow(_ entry: Entry, isToday: Bool) -> some View {
        return PhoneEntryLines(
            title: entry.title,
            head: entry.headParts(when: whenText(entry, isToday: isToday), isMatched: snapshot.isMatched(entry), isPending: store.isPending(entry), showsSaved: true),
            tail: entry.tailParts,
            titleFont: .body,
            detailFont: .footnote.monospacedDigit(),
            detailColor: Theme.text2,
            stacked: dynamicTypeSize.isAccessibilitySize,
            amount: rowAmount(entry)
        )
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private func rowAmount(_ entry: Entry) -> some View {
        Text(entry.isAmountMissing ? "—" : Formats.signed(entry.amount))
            .font(.body.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // 副標已經寫「金額待補」，破折號不用再唸
            .accessibilityHidden(entry.isAmountMissing)
    }

    // MARK: - 復原

    /// 首頁底部那顆「復原」被面板蓋住，面板裡要自己放一份
    private var undoArea: some View {
        VStack(spacing: 0) {
            if let removed = store.lastRemoved {
                UndoBar(text: removed.deletedText) {
                    withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { store.undoRemove() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Motion.segmentSwitch, value: store.lastRemoved?.id)
    }
}

/// iOS 26 預設的柔化邊緣是半透明的，導覽列底下改用硬邊緣
private struct HardTopEdge: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.hard, for: .top)
        } else {
            content
        }
    }
}

/// 「已刪除 N／復原」提示列
private struct UndoBar: View {
    let text: String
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
        Text(text)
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
