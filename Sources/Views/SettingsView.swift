// 角色：設定頁（第四個分頁）。管：選資料來源、看資料更新時間、補寫還沒進雲端的記帳、版本、App 記錄。
// 資料來源兩種（v7）：選一個資料夾，或分別選資料檔（snapshot.json）、記帳檔（entries.json）與店名檔（merchant_names.json，v21）。
// 有些雲端硬碟在系統選擇器裡不提供選資料夾（顯示成灰色），所以多了選檔案這條路。
// 每個選擇器各掛在自己的按鈕上：同一個畫面元件掛多個選擇器時只有最後一個會生效。
// 紀錄與系統錯誤原文預設收合：平常只看一般說明，實機除錯時展開「詳細資訊」。
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: FolderStore
    @State private var pickingFolder = false
    @State private var pickingSnapshot = false
    @State private var pickingEntries = false
    @State private var pickingNames = false
    @State private var logLines: [String] = []
    @State private var showLog = false
    @State private var showLogDetail = false
    @State private var showErrorDetail = false

    /// 版本日期：發新版時跟 project.yml 的版本號一起改
    private static let releaseDate: String = "2027-01-03"

    private var versionText: String {
        let info: [String: Any] = Bundle.main.infoDictionary ?? [:]
        let short: String = (info["CFBundleShortVersionString"] as? String) ?? ""
        // 版本號只取第一段整數，跟標籤 v<N> 一致
        let major: String = short.split(separator: ".").first.map { (part: Substring) -> String in String(part) } ?? "—"
        return "v" + major + "（" + SettingsView.releaseDate + "）"
    }

    private var pendingFootnote: String {
        if !store.pending.isEmpty { return "暫存於本機，待自動同步" }
        if store.folderName == nil { return "尚未選擇資料來源" }
        if store.fileMode && store.entriesFileName == nil { return "尚未選擇記帳檔" }
        return "記帳皆已同步"
    }

    private var dataTimeText: String {
        // 格式跟「本機讀取」一致：MM/DD HH:mm
        guard let snap = store.snapshot, let stamp = snap.generatedAt else { return "—" }
        let day: String = Formats.shortDate(stamp)
        if let t = snap.generatedTime { return day + " " + String(t.prefix(5)) }
        return day
    }

    var body: some View {
        settingsStack
            // 從外面開記帳時，開著的檔案選擇器要先收掉
            .onReceive(LaunchRouter.shared.closePanels) { (_: Void) in
                pickingFolder = false
                pickingSnapshot = false
                pickingEntries = false
                pickingNames = false
            }
    }

    private var settingsStack: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(store.fileMode ? "資料檔" : "位置", value: store.folderName ?? "未選擇")
                    if store.fileMode {
                        LabeledContent("記帳檔", value: store.entriesFileName ?? "未選擇")
                        LabeledContent("店名檔", value: store.namesFileName ?? "未選擇")
                    }
                    Button((store.folderName == nil || store.fileMode) ? "選擇資料夾" : "變更資料夾") { pickingFolder = true }
                        .frame(minHeight: 44)
                        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [UTType.folder], allowsMultipleSelection: false) { (result: Result<[URL], Error>) in
                            handlePick(result, use: { (url: URL) -> Void in store.setFolder(url) })
                        }
                    Button("選擇資料檔") { pickingSnapshot = true }
                        .frame(minHeight: 44)
                        .fileImporter(isPresented: $pickingSnapshot, allowedContentTypes: [UTType.json, UTType.data], allowsMultipleSelection: false) { (result: Result<[URL], Error>) in
                            handlePick(result, use: { (url: URL) -> Void in store.setSnapshotFile(url) })
                        }
                    if store.fileMode {
                        Button("選擇記帳檔") { pickingEntries = true }
                            .frame(minHeight: 44)
                            .fileImporter(isPresented: $pickingEntries, allowedContentTypes: [UTType.json, UTType.data], allowsMultipleSelection: false) { (result: Result<[URL], Error>) in
                                handlePick(result, use: { (url: URL) -> Void in store.setEntriesFile(url) })
                            }
                        Button("選擇店名檔") { pickingNames = true }
                            .frame(minHeight: 44)
                            .fileImporter(isPresented: $pickingNames, allowedContentTypes: [UTType.json, UTType.data], allowsMultipleSelection: false) { (result: Result<[URL], Error>) in
                                handlePick(result, use: { (url: URL) -> Void in store.setNamesFile(url) })
                            }
                    }
                } header: {
                    Text("資料來源")
                } footer: {
                    Text("雲端硬碟資料夾無法選擇時，分別選擇資料檔 snapshot.json、記帳檔 entries.json 與店名檔 merchant_names.json")
                }
                .listRowBackground(Theme.card)

                Section {
                    LabeledContent("資料更新", value: dataTimeText)
                    LabeledContent("本機讀取", value: timeText(store.readAt))
                    Button("重新讀取") { store.reload() }
                        .disabled(store.folderName == nil || store.busy)
                        .frame(minHeight: 44)
                } header: {
                    Text("資料")
                } footer: {
                    Text("電腦端定時更新；首頁下拉重新讀取")
                }
                .listRowBackground(Theme.card)

                Section {
                    LabeledContent("待同步", value: "\(store.pending.count) 筆")
                    if !store.pending.isEmpty {
                        Button("立即同步") { store.flushPending() }
                            .frame(minHeight: 44)
                    }
                } header: {
                    Text("記帳")
                } footer: {
                    Text(pendingFootnote)
                }
                .listRowBackground(Theme.card)

                Section("關於") {
                    LabeledContent("版本", value: versionText)
                }
                .listRowBackground(Theme.card)

                logSection

                statusSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .modifier(SolidNavigationBar())
            // 底部墊一層不透明底色，清單文字才不會從分頁列後面透出來
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear.frame(height: 0).background(Theme.bg)
            }
            .onAppear { logLines = AppLog.recent(50) }
            .navigationTitle("設定")
            .overlay {
                if store.busy {
                    ProgressView()
                }
            }
        }
    }

    private var logSection: some View {
        let recent: [String] = AppLog.displayRecent(logLines, limit: 20)
        let emptyText: String = logLines.isEmpty ? "尚無紀錄" : "近兩日無紀錄"
        // 最小高度放在標籤上：套在整個 DisclosureGroup 外面，展開的內容會跟標題擠成同一列
        return Section("紀錄") {
            DisclosureGroup(isExpanded: $showLog) {
                if recent.isEmpty {
                    Text(emptyText).foregroundStyle(Theme.text2)
                } else {
                    Text(recent.joined(separator: "\n"))
                        .font(.footnote)
                        .foregroundStyle(Theme.text)
                        .textSelection(.enabled)
                }
                if !logLines.isEmpty {
                    DisclosureGroup(isExpanded: $showLogDetail) {
                        Text(logLines.joined(separator: "\n"))
                            .font(.caption2.monospaced())
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                    } label: {
                        Text("詳細資訊").frame(minHeight: 44)
                    }
                }
                Button("重新整理紀錄") { logLines = AppLog.recent(50) }
                    .frame(minHeight: 44)
            } label: {
                Text("最近紀錄").frame(minHeight: 44)
            }
        }
        .listRowBackground(Theme.card)
    }

    @ViewBuilder
    private var statusSection: some View {
        if let message = store.message {
            Section {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                if let detail = store.detail {
                    DisclosureGroup(isExpanded: $showErrorDetail) {
                        Text(detail)
                            .font(.footnote.monospaced())
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                    } label: {
                        Text("詳細資訊").frame(minHeight: 44)
                    }
                }
            } header: {
                Text(store.isError ? "錯誤" : "狀態")
            }
            .listRowBackground(Theme.card)
        }
    }

    private func handlePick(_ result: Result<[URL], Error>, use: (URL) -> Void) {
        switch result {
        case .success(let urls):
            if let url = urls.first { use(url) }
        case .failure(let error):
            store.showError(error)
        }
    }

    private func timeText(_ date: Date?) -> String {
        guard let date = date else { return "—" }
        let f = DateFormatter()
        // 固定地區：手機關掉 24 小時制時 HH 才不會變成上午／下午
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM/dd HH:mm"
        return f.string(from: date)
    }
}
