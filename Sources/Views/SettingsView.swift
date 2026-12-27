// 角色：設定頁（第四個分頁）。管：選資料來源、看資料更新時間、補寫還沒進雲端的記帳、版本、App 記錄。
// 資料來源兩種（v7）：選一個資料夾，或分別選資料檔（snapshot.json）與記帳檔（entries.json）。
// 有些雲端硬碟在系統選擇器裡不提供選資料夾（顯示成灰色），所以多了選檔案這條路。
// 三個選擇器各掛在自己的按鈕上：同一個畫面元件掛多個選擇器時只有最後一個會生效。
// 系統錯誤原文放在最下面的「狀態」，方便實機除錯；平常用不到。
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: FolderStore
    @State private var pickingFolder = false
    @State private var pickingSnapshot = false
    @State private var pickingEntries = false
    @State private var logLines: [String] = []

    private var versionText: String {
        let info: [String: Any] = Bundle.main.infoDictionary ?? [:]
        let short: String = (info["CFBundleShortVersionString"] as? String) ?? "—"
        let build: String = (info["CFBundleVersion"] as? String) ?? "—"
        return short + "（" + build + "）"
    }

    private var pendingFootnote: String {
        if !store.pending.isEmpty { return "這些帳已先存在手機，可寫入時會自動補上" }
        if store.folderName == nil { return "尚未選擇資料來源" }
        if store.fileMode && store.entriesFileName == nil { return "尚未選擇記帳檔" }
        return "記帳皆已寫入"
    }

    private var dataTimeText: String {
        guard let snap = store.snapshot else { return "—" }
        let day: String = snap.generatedAt ?? "—"
        if let t = snap.generatedTime { return day + " " + t }
        return day
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(store.fileMode ? "資料檔" : "位置", value: store.folderName ?? "未選擇")
                    if store.fileMode {
                        LabeledContent("記帳檔", value: store.entriesFileName ?? "未選擇")
                    }
                    Button((store.folderName == nil || store.fileMode) ? "選擇資料夾" : "換一個資料夾") { pickingFolder = true }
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
                    }
                } header: {
                    Text("資料來源")
                } footer: {
                    Text("雲端硬碟無法選取資料夾時，改為分別選取資料檔 snapshot.json 與記帳檔 entries.json")
                }
                .listRowBackground(Theme.card)

                Section {
                    LabeledContent("資料更新", value: dataTimeText)
                    LabeledContent("手機讀取", value: timeText(store.readAt))
                    Button("重新讀取") { store.reload() }
                        .disabled(store.folderName == nil || store.busy)
                        .frame(minHeight: 44)
                } header: {
                    Text("資料")
                } footer: {
                    Text("資料由電腦端定時更新；在首頁往下拉也能重新讀取")
                }
                .listRowBackground(Theme.card)

                Section {
                    LabeledContent("等待寫入", value: "\(store.pending.count) 筆")
                    if !store.pending.isEmpty {
                        Button("立即補寫") { store.flushPending() }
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

                Section("記錄（最近 50 行）") {
                    if logLines.isEmpty {
                        Text("尚無記錄").foregroundStyle(Theme.text2)
                    } else {
                        Text(logLines.joined(separator: "\n"))
                            .font(.caption2.monospaced())
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                    }
                    Button("重新整理記錄") { logLines = AppLog.recent(50) }
                        .frame(minHeight: 44)
                }
                .listRowBackground(Theme.card)

                if let message = store.message {
                    Section {
                        Text(message)
                            .font(.footnote.monospaced())
                            .foregroundStyle(Theme.text)
                            .textSelection(.enabled)
                    } header: {
                        Text(store.isError ? "錯誤" : "狀態")
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .onAppear { logLines = AppLog.recent(50) }
            .navigationTitle("設定")
            .overlay {
                if store.busy {
                    ProgressView()
                }
            }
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
        f.dateFormat = "MM/dd HH:mm"
        return f.string(from: date)
    }
}
