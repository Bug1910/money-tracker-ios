// 角色：管「同步資料夾」的管家。
// 1. 記住使用者選的資料夾（存 bookmark，下次開 App 不用重選）
// 2. 讀 snapshot.json：透過 NSFileCoordinator 讀，雲端硬碟（如 Google 雲端硬碟）
//    的檔案若還沒下載到手機，系統會先下載再交給我們
// 3. 手動記帳（v6）：先存進手機本機的「待寫入佇列」（pending_entries.json，App 私有資料夾），
//    再嘗試追加到雲端資料夾的 entries.json；寫失敗（沒選資料夾、雲端沒同步）佇列不動，下次開 App／讀取時自動重試，所以資料不會丟。
//    寫入以 id 去重，重複補寫不會記兩次。
// 4. 刪除／復原：只動「還沒被電腦配對」的筆；寫入全部排在同一條序列佇列，不會互相踩。
// 5. 資料來源兩種（v7）：資料夾模式（選一個資料夾）或檔案模式（snapshot.json 與 entries.json 各選一次）。
//    實機發現有些雲端硬碟在選擇器裡不能選資料夾，所以加檔案模式；檔案模式下 App 不能自己在旁邊建新檔，entries.json 要電腦端先建好。
// 6. 店名對照（v21）：使用者命名的店名先存手機，再併進雲端的 merchant_names.json；每次重新讀取時也讀回來併進本機。
//    走另一條佇列，店名檔讀寫卡住或失敗都不影響快照與記帳。
// 出錯時設定頁顯示一般說明；系統錯誤原文（domain／code／說明）收在「詳細資訊」，方便實機除錯。
import Foundation

enum FolderError: LocalizedError {
    case noFolder
    case notArray
    case wrongEntriesName
    case wrongSnapshotName
    case entriesMissing
    case wrongNamesName
    // 店名檔自己的錯誤，紀錄才不會指向記帳檔。新的 case 只能加在最後（AppLog.friendlyError 照順序對代碼）
    case namesNotArray
    case namesMissing

    var errorDescription: String? {
        switch self {
        case .noFolder: return "尚未選擇資料來源"
        case .notArray: return "entries.json 格式錯誤，未寫入"
        case .wrongEntriesName: return "請選擇 entries.json 檔案"
        case .wrongSnapshotName: return "請選擇 snapshot.json 檔案"
        case .wrongNamesName: return "請選擇 merchant_names.json 檔案"
        case .entriesMissing: return "記帳檔不存在或未下載完成，未寫入。請確認電腦端已建立 entries.json 並重新選擇"
        case .namesNotArray: return "merchant_names.json 格式錯誤，未寫入"
        case .namesMissing: return "店名檔不存在或未下載完成，未寫入。請確認電腦端已建立 merchant_names.json 並重新選擇"
        }
    }
}

/// 資料來源。資料夾模式：選一個資料夾，裡面有 snapshot.json 與 entries.json。
/// 檔案模式（v7）：兩個檔各選一次。有些雲端硬碟在系統選擇器裡不提供選資料夾（顯示成灰色），只能選檔案。
struct Source {
    /// 要開存取權限的網址：資料夾模式是那個資料夾；檔案模式是選到的檔案本身
    let scoped: [URL]
    let snapshotURL: URL
    /// 檔案模式還沒選記帳檔時是 nil（記帳先留在手機佇列）
    let entriesURL: URL?
    /// 檔案模式還沒選店名檔時是 nil（店名只存在手機）
    let namesURL: URL?
    let isFile: Bool

    var label: String {
        return isFile ? snapshotURL.lastPathComponent : scoped[0].lastPathComponent
    }

    /// 開啟存取權限；回傳真的開成功的那些，做完交給 end 關掉
    func begin() -> [URL] {
        return scoped.filter { (u: URL) -> Bool in u.startAccessingSecurityScopedResource() }
    }

    static func end(_ started: [URL]) {
        for u in started { u.stopAccessingSecurityScopedResource() }
    }
}

final class FolderStore: ObservableObject {
    /// 畫面與捷徑動作共用同一份：佇列只有一個主人，App 開著時捷徑記的帳畫面也會跟著更新。只在主執行緒使用
    static let shared = FolderStore()

    /// 資料夾模式＝資料夾名稱；檔案模式＝資料檔檔名。nil ＝還沒選
    @Published var folderName: String?
    /// true ＝檔案模式（資料檔與記帳檔各選一次）
    @Published var fileMode = false
    @Published var entriesFileName: String?
    @Published var namesFileName: String?
    /// 帳單名稱 → 使用者命名的店名（含已取消的紀錄）
    @Published var merchantNames: [String: MerchantName] = [:]
    /// 儲存店名後畫面下方的短提示
    @Published var nameToast: NameToast?
    @Published var snapshot: Snapshot?
    @Published var readAt: Date?
    /// entries.json 目前的內容
    @Published var entries: [Entry] = []
    /// 手機本機待寫入佇列（還沒進雲端資料夾的記帳）
    @Published var pending: [Entry] = []
    /// 記帳／補寫的白話提示（nil ＝ 一切正常）
    @Published var notice: String?
    /// 剛刪掉的那一筆，畫面顯示「復原」用
    @Published var lastRemoved: Entry?
    @Published var message: String?
    /// 錯誤的系統原文（nil ＝ 沒有），設定頁收在「詳細資訊」
    @Published var detail: String?
    @Published var isError = false
    @Published var busy = false

    private let bookmarkKey = "folderBookmark"
    private let snapshotFileKey = "snapshotFileBookmark"
    private let entriesFileKey = "entriesFileBookmark"
    /// 所有讀寫資料夾的動作都排這條序列佇列，避免同時改同一個檔
    private let ioQueue = DispatchQueue(label: "app.folder.io", qos: .userInitiated)
    private var flushing = false
    /// 等補寫結束的人（捷徑動作要等寫完才能回報，不然系統可能中途暫停 App）
    private var flushWaiters: [() -> Void] = []
    private let lastCardPaymentKey = "lastCardPayment"
    private let namesFileKey = "merchantNamesFileBookmark"
    private let namesQueue = DispatchQueue(label: "app.folder.names", qos: .utility)
    private var syncingNames = false
    /// 同步進行中又有新的變更：結束後再跑一次
    private var namesDirty = false

    init() {
        restoreSource()
        pending = FolderStore.loadPending()
        merchantNames = MerchantNames.loadLocal()
    }

    /// 把上次選的資料來源接回來。捷徑動作在背景建立這份時，雲端硬碟可能還沒就緒，
    /// 所以畫面出現時若還是空的要再試一次
    func restoreSource() {
        if let src = try? resolveSource() {
            folderName = src.label
            fileMode = src.isFile
            entriesFileName = src.isFile ? src.entriesURL?.lastPathComponent : nil
            namesFileName = src.isFile ? src.namesURL?.lastPathComponent : nil
        }
    }

    /// 畫面用的記帳清單：entries.json ＋ 還在佇列裡的（佇列裡已被寫進檔案的不重複算）
    var visibleEntries: [Entry] {
        let ids: Set<String> = Set(entries.map { (e: Entry) -> String in e.id })
        return entries + pending.filter { (e: Entry) -> Bool in !ids.contains(e.id) }
    }

    func isPending(_ entry: Entry) -> Bool {
        return pending.contains(where: { (e: Entry) -> Bool in e.id == entry.id })
    }

    // MARK: - 選資料夾

    func setFolder(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            // iOS 的 bookmark 不需要 .withSecurityScope（那是 macOS 專用）
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            // 選了資料夾就回到資料夾模式，檔案模式記的兩個檔作廢
            UserDefaults.standard.removeObject(forKey: snapshotFileKey)
            UserDefaults.standard.removeObject(forKey: entriesFileKey)
            UserDefaults.standard.removeObject(forKey: namesFileKey)
            fileMode = false
            entriesFileName = nil
            namesFileName = nil
            folderName = url.lastPathComponent
            snapshot = nil
            readAt = nil
            AppLog.write("選擇資料夾")
            showInfo("已選擇資料夾")
        } catch {
            showError(error)
            return
        }
        reload()
    }

    /// 檔案模式：選資料檔（snapshot.json）。選了就進檔案模式，原本記的資料夾作廢。
    func setSnapshotFile(_ url: URL) {
        // 檔名不對就不收：快照解析很寬鬆，選錯檔也會「讀成功」變成空白畫面，還會把原本的資料夾設定蓋掉
        if url.lastPathComponent != "snapshot.json" {
            showError(FolderError.wrongSnapshotName)
            return
        }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: snapshotFileKey)
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            folderName = url.lastPathComponent
            fileMode = true
            snapshot = nil
            readAt = nil
            AppLog.write("選擇資料檔")
            showInfo("已選擇資料檔")
        } catch {
            showError(error)
            return
        }
        reload()
    }

    /// 檔案模式：選記帳檔（entries.json，電腦端先建好）。檔名不對就不收，避免寫進別的檔。
    func setEntriesFile(_ url: URL) {
        if url.lastPathComponent != "entries.json" {
            showError(FolderError.wrongEntriesName)
            return
        }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: entriesFileKey)
            entriesFileName = url.lastPathComponent
            AppLog.write("選擇記帳檔")
            showInfo("已選擇記帳檔")
        } catch {
            showError(error)
            return
        }
        if fileMode { reload() }
    }

    /// 檔案模式：選店名檔（merchant_names.json，電腦端先建好）
    func setNamesFile(_ url: URL) {
        if url.lastPathComponent != "merchant_names.json" {
            showError(FolderError.wrongNamesName)
            return
        }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(data, forKey: namesFileKey)
            namesFileName = url.lastPathComponent
            AppLog.write("選擇店名檔")
            showInfo("已選擇店名檔")
        } catch {
            showError(error)
            return
        }
        if fileMode { reload() }
    }

    /// 把存起來的 bookmark 換回網址；沒存過回 nil
    private func resolveBookmark(_ key: String) throws -> URL? {
        guard let data = UserDefaults.standard.data(forKey: key) else {
            return nil
        }
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        if stale {
            // 過期的 bookmark 這一次還能用，順手換一份新的
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(fresh, forKey: key)
            }
        }
        return url
    }

    /// 有選資料檔就是檔案模式，否則看有沒有選資料夾
    private func resolveSource() throws -> Source {
        if let fileURL = try resolveBookmark(snapshotFileKey) {
            var entriesURL: URL? = nil
            do {
                entriesURL = try resolveBookmark(entriesFileKey)
            } catch {
                // 記帳檔的 bookmark 壞了：資料檔照讀，記帳先留在手機佇列
                AppLog.writeError("記帳檔位置失效", error)
                entriesURL = nil
            }
            var namesURL: URL? = nil
            do {
                namesURL = try resolveBookmark(namesFileKey)
            } catch {
                // 店名檔的位置壞了：店名只存手機，其他照常
                AppLog.writeError("店名檔位置失效", error)
                namesURL = nil
            }
            var scoped: [URL] = [fileURL]
            if let e = entriesURL { scoped.append(e) }
            if let n = namesURL { scoped.append(n) }
            return Source(scoped: scoped, snapshotURL: fileURL, entriesURL: entriesURL, namesURL: namesURL, isFile: true)
        }
        guard let folder = try resolveBookmark(bookmarkKey) else {
            throw FolderError.noFolder
        }
        return Source(
            scoped: [folder],
            snapshotURL: folder.appendingPathComponent("snapshot.json"),
            entriesURL: folder.appendingPathComponent("entries.json"),
            namesURL: folder.appendingPathComponent("merchant_names.json"),
            isFile: false
        )
    }

    // MARK: - 讀取

    func reload() {
        AppLog.write("讀取開始")
        run(work: { (src: Source) -> LoadResult in
            let data = try FolderStore.coordinatedRead(src.snapshotURL)
            let snap = try JSONDecoder().decode(Snapshot.self, from: data)
            // entries.json 還不存在（沒記過帳）是正常狀況，當成空的
            var list: [Entry] = []
            var entriesError: Error? = nil
            if let entriesURL = src.entriesURL {
                do {
                    list = try FolderStore.readEntries(entriesURL)
                } catch {
                    // 資料夾模式下檔案不存在是正常的；檔案模式下記帳檔一定要讀得到，讀不到要讓人知道
                    if src.isFile { entriesError = error }
                }
            }
            return LoadResult(snapshot: snap, entries: list, entriesError: entriesError)
        }, success: { (result: LoadResult) -> Void in
            self.snapshot = result.snapshot
            self.entries = result.entries
            self.readAt = Date()
            FolderStore.saveNecessaryNames(result.snapshot)
            AppLog.write("讀取完成 記帳筆數 " + String(result.entries.count))
            self.showInfo("讀取完成")
            if let entriesError = result.entriesError {
                AppLog.writeError("讀取記帳檔", entriesError)
                self.notice = "記帳檔暫時無法讀取，記帳將暫存於本機。"
            }
            self.flushPending()
            self.syncMerchantNames()
        })
    }

    struct LoadResult {
        let snapshot: Snapshot
        let entries: [Entry]
        let entriesError: Error?
    }

    // MARK: - 手動記帳（先進本機佇列，再補寫雲端）

    /// 記一筆。立刻回傳（畫面可以馬上顯示成功）；寫雲端資料夾在背景做，失敗會留在佇列等下次。
    @discardableResult
    func record(amount: Int, necessary: Bool, category: String, note: String, date: Date, method: String, place: String = "") -> Entry {
        let now = Date()
        let entry = Entry(
            id: UUID().uuidString,
            amount: Double(amount),
            necessary: necessary,
            date: Formats.dayString(date),
            createdAt: Formats.stampString(now),
            matched: false,
            category: category,
            note: note,
            place: place,
            method: method
        )
        pending.append(entry)
        FolderStore.savePending(pending)
        AppLog.write("記帳暫存 待寫入 " + String(pending.count) + " 筆")
        flushPending()
        return entry
    }

    /// 存檔後才查到街道：只補 id 那一筆、只在它還沒有地點時補；那筆已刪除就什麼都不做
    func fillPlace(id: String, place: String) {
        if place.isEmpty { return }
        // 還在佇列：改佇列那份，之後補寫就帶著地點
        if let index = pending.firstIndex(where: { (e: Entry) -> Bool in e.id == id && e.place.isEmpty }) {
            pending[index].place = place
            FolderStore.savePending(pending)
        }
        if let index = entries.firstIndex(where: { (e: Entry) -> Bool in e.id == id && e.place.isEmpty }) {
            entries[index].place = place
        }
        guard let src = try? resolveSource(), let url = src.entriesURL else { return }
        let mustExist: Bool = src.isFile
        // 跟補寫同一條序列佇列：正在寫入中的那一批寫完才輪到這裡
        ioQueue.async {
            let started = src.begin()
            let result = Result<[Entry]?, Error>(catching: { () throws -> [Entry]? in
                return try FolderStore.setPlace(url, id: id, place: place, mustExist: mustExist)
            })
            Source.end(started)
            DispatchQueue.main.async {
                switch result {
                case .success(let list):
                    if let list = list {
                        self.entries = list
                        AppLog.write("記帳地點已補寫")
                    }
                case .failure(let error):
                    AppLog.writeError("補寫地點", error)
                }
            }
        }
    }

    /// 捷徑動作「記帳」：先進本機佇列，回 false＝沒寫進手機（呼叫端接著用 flushAndWait 補寫）
    func recordShortcut(amount: Int, category: String, place: String, method: String, now: Date = Date()) -> Bool {
        let entry = Entry(
            id: UUID().uuidString,
            amount: Double(amount),
            necessary: isNecessaryCategory(category),
            date: Formats.dayString(now),
            createdAt: Formats.stampString(now),
            matched: false,
            category: category,
            note: "",
            place: place,
            source: Entry.shortcutSource,
            method: method
        )
        pending.append(entry)
        if !FolderStore.savePending(pending) {
            pending.removeLast()
            return false
        }
        AppLog.write("捷徑記帳暫存 待寫入 " + String(pending.count) + " 筆")
        return true
    }

    /// 背景啟動時還沒讀快照，所以「哪些分類是必要支出」另外記一份在手機
    private static let necessaryNamesKey = "necessaryCategoryNames"

    private static func saveNecessaryNames(_ snapshot: Snapshot) {
        var names: Set<String> = []
        for month in snapshot.months {
            for item in month.categories where item.necessary {
                names.insert(item.name)
            }
        }
        UserDefaults.standard.set(Array(names), forKey: necessaryNamesKey)
    }

    private func isNecessaryCategory(_ name: String) -> Bool {
        let names: [String] = UserDefaults.standard.stringArray(forKey: FolderStore.necessaryNamesKey) ?? []
        return names.contains(name)
    }

    enum CardPaymentResult {
        case added
        /// 90 秒內已有相同紀錄，沒有新增
        case duplicate
        /// 本機佇列寫不進去，沒有記到
        case failed
    }

    /// 感應付款記一筆：先進本機佇列
    func recordCardPayment(amount: Int, merchant: String, place: String, card: String, note: String, now: Date = Date()) -> CardPaymentResult {
        // 退款是負數、外幣的原文在 note，都要算進鍵裡，才不會把不同的交易當成重複
        let key: String = String(amount) + "|" + merchant + "|" + note
        // 金額解析不到時兩筆不同的消費會長得一樣，不做重複判斷
        let comparable: Bool = amount != 0 || note.hasPrefix(CardPayment.foreignPrefix)
        if comparable && isRecentCardPayment(key: key, amount: amount, merchant: merchant, note: note, now: now) {
            AppLog.write("感應付款重複，未新增")
            return .duplicate
        }
        let entry = Entry(
            id: UUID().uuidString,
            amount: Double(amount),
            necessary: false,
            date: Formats.dayString(now),
            createdAt: Formats.stampString(now),
            matched: false,
            category: "",
            note: note,
            merchant: merchant,
            place: place,
            card: card,
            source: Entry.applePaySource,
            method: Entry.methodCard
        )
        pending.append(entry)
        if !FolderStore.savePending(pending) {
            pending.removeLast()
            return .failed
        }
        UserDefaults.standard.set(["key": key, "at": now.timeIntervalSince1970] as [String: Any], forKey: lastCardPaymentKey)
        AppLog.write("感應付款暫存 待寫入 " + String(pending.count) + " 筆")
        return .added
    }

    /// 背景啟動時 entries 還沒讀進來、佇列也可能已清空，所以另外記住上一筆
    private func isRecentCardPayment(key: String, amount: Int, merchant: String, note: String, now: Date) -> Bool {
        if let last = UserDefaults.standard.dictionary(forKey: lastCardPaymentKey),
           last["key"] as? String == key,
           let at = last["at"] as? Double,
           abs(now.timeIntervalSince1970 - at) < 90 {
            return true
        }
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime]
        return visibleEntries.contains { (e: Entry) -> Bool in
            guard e.isApplePay, e.amount == Double(amount), e.merchant == merchant, e.note == note,
                  let at = parser.date(from: e.createdAt) else { return false }
            return abs(now.timeIntervalSince(at)) < 90
        }
    }

    /// 補寫佇列並等到結束；雲端硬碟卡住時最多等 timeout 秒，帳仍在佇列裡
    @MainActor
    func flushAndWait(timeout: TimeInterval) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var waiting: CheckedContinuation<Void, Never>? = continuation
            let resume: () -> Void = {
                waiting?.resume()
                waiting = nil
            }
            flushWaiters.append(resume)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { resume() }
            flushPending()
        }
    }

    private func finishFlush() {
        let waiters: [() -> Void] = flushWaiters
        flushWaiters = []
        for waiter in waiters { waiter() }
    }

    /// 把佇列裡的記帳寫進 entries.json；失敗就留著，下次再試
    func flushPending() {
        // 正在寫：等的人由那一次結束時叫醒
        if flushing { return }
        if pending.isEmpty {
            finishFlush()
            return
        }
        let src: Source
        do {
            src = try resolveSource()
        } catch {
            notice = "尚未選擇資料來源，已暫存於本機。選擇資料來源後自動同步。"
            finishFlush()
            return
        }
        guard let url = src.entriesURL else {
            notice = "尚未選擇記帳檔，已暫存於本機。選擇記帳檔後自動同步。"
            finishFlush()
            return
        }
        flushing = true
        let batch: [Entry] = pending
        let mustExist: Bool = src.isFile
        ioQueue.async {
            let started = src.begin()
            let result = Result<[Entry], Error>(catching: { () throws -> [Entry] in
                try FolderStore.appendEntries(url, entries: batch, mustExist: mustExist)
                return try FolderStore.readEntries(url)
            })
            Source.end(started)
            DispatchQueue.main.async {
                self.flushing = false
                switch result {
                case .success(let list):
                    // 只把「重讀檔案真的看得到」的那幾筆移出佇列；沒看到的留著下次再補
                    let batchIDs: Set<String> = Set(batch.map { (e: Entry) -> String in e.id })
                    let landed: Set<String> = batchIDs.intersection(Set(list.map { (e: Entry) -> String in e.id }))
                    self.pending.removeAll(where: { (e: Entry) -> Bool in landed.contains(e.id) })
                    FolderStore.savePending(self.pending)
                    self.entries = list
                    AppLog.write("記帳寫入完成 共 " + String(list.count) + " 筆")
                    if landed.count < batchIDs.count {
                        self.notice = "部分記帳尚未同步，已暫存於本機，稍後自動同步。"
                    } else {
                        self.notice = nil
                    }
                    // 只有佇列裡出現這一批以外的新帳才馬上再跑；沒寫進去的那幾筆等下次，避免原地打轉
                    if self.pending.contains(where: { (e: Entry) -> Bool in !batchIDs.contains(e.id) }) {
                        self.flushPending()
                    } else {
                        self.finishFlush()
                    }
                case .failure(let error):
                    AppLog.writeError("記帳寫入", error)
                    self.notice = "記帳檔暫時無法寫入，已暫存於本機，稍後自動同步。"
                    self.finishFlush()
                }
            }
        }
    }

    // MARK: - 刪除／復原

    /// 刪掉一筆（只限還沒被電腦配對的）；lastRemoved 會留著給「復原」
    func remove(_ entry: Entry) {
        if let snap = snapshot, snap.isMatched(entry) { return }
        if entry.matched { return }
        lastRemoved = entry
        if isPending(entry) {
            pending.removeAll(where: { (e: Entry) -> Bool in e.id == entry.id })
            FolderStore.savePending(pending)
        }
        let before: [Entry] = entries
        entries.removeAll(where: { (e: Entry) -> Bool in e.id == entry.id })
        AppLog.write("刪除記帳 1 筆")
        guard let src = try? resolveSource(), let url = src.entriesURL else {
            // 這筆已經在記帳檔裡、但現在沒有可寫的位置：畫面放回去並說明，不要假裝刪掉了
            if before.contains(where: { (e: Entry) -> Bool in e.id == entry.id }) {
                entries = before
                lastRemoved = nil
                notice = "刪除未完成，目前無可寫入的記帳檔。"
            }
            return
        }
        let mustExist: Bool = src.isFile
        let target: String = entry.id
        ioQueue.async {
            let started = src.begin()
            let result = Result<[Entry], Error>(catching: { () throws -> [Entry] in
                if FileManager.default.fileExists(atPath: url.path) {
                    try FolderStore.removeEntry(url, id: target, mustExist: mustExist)
                }
                return try FolderStore.readEntries(url)
            })
            Source.end(started)
            DispatchQueue.main.async {
                switch result {
                case .success(let list):
                    self.entries = list
                case .failure(let error):
                    AppLog.writeError("刪除記帳", error)
                    self.entries = before
                    self.lastRemoved = nil
                    self.notice = "刪除未完成，記帳檔暫時無法寫入，請稍後再試。"
                }
            }
        }
    }

    /// 復原剛刪的那一筆（同一個 id 放回佇列再補寫；寫入以 id 去重）
    func undoRemove() {
        guard let entry = lastRemoved else { return }
        lastRemoved = nil
        if !pending.contains(where: { (e: Entry) -> Bool in e.id == entry.id }) {
            pending.append(entry)
            FolderStore.savePending(pending)
        }
        AppLog.write("復原記帳 1 筆")
        flushPending()
    }

    // MARK: - 店名對照

    struct NameToast: Equatable {
        let id: UUID
        let text: String
    }

    /// name 空字串＝取消命名。畫面立刻套用，雲端在背景寫
    func setMerchantName(raw: String, name: String, sameCount: Int) {
        // 原本就是這個名字：照樣存（上次沒寫成功可以靠再按一次補），只是不說「更名」
        let unchanged: Bool = merchantNames[raw]?.name == name
        let record = MerchantName(raw: raw, name: name, updatedAt: Formats.stampString(Date()), unsynced: true)
        merchantNames[raw] = record
        let saved: Bool = MerchantNames.saveLocal(merchantNames)
        var text: String = name.isEmpty ? "已還原帳單名稱" : "已儲存"
        if sameCount >= 2 {
            if name.isEmpty {
                text += "・\(sameCount) 筆"
            } else if !unchanged {
                text += "・更名 \(sameCount) 筆"
            }
        }
        nameToast = NameToast(id: UUID(), text: saved ? text : "儲存未完成")
        AppLog.write("店名已變更")
        syncMerchantNames()
    }

    /// 讀雲端店名檔併進本機，並補寫雲端沒有的筆。任何失敗只記紀錄，下次再試
    func syncMerchantNames() {
        if syncingNames {
            namesDirty = true
            return
        }
        guard let src = try? resolveSource(), let url = src.namesURL else { return }
        syncingNames = true
        let local: [MerchantName] = Array(merchantNames.values)
        let mustExist: Bool = src.isFile
        namesQueue.async {
            let started = src.begin()
            let result = Result<[String: MerchantName], Error>(catching: { () throws -> [String: MerchantName] in
                return try FolderStore.syncNamesFile(url, local: local, mustExist: mustExist)
            })
            Source.end(started)
            DispatchQueue.main.async {
                self.syncingNames = false
                switch result {
                case .success(let cloud):
                    // 本機放後面：同步途中剛改的那筆不會被雲端舊值蓋掉
                    var merged: [String: MerchantName] = MerchantNames.merge(cloud, Array(self.merchantNames.values))
                    for (key, record) in merged {
                        var updated: MerchantName = record
                        updated.unsynced = MerchantNames.isMissing(record, in: cloud)
                        merged[key] = updated
                    }
                    self.merchantNames = merged
                    MerchantNames.saveLocal(merged)
                case .failure(let error):
                    AppLog.writeError("店名同步", error)
                }
                if self.namesDirty {
                    self.namesDirty = false
                    self.syncMerchantNames()
                }
            }
        }
    }

    /// 回傳雲端檔最後的內容。檔案模式下檔案不存在或是 0 位元組不寫（updateEntriesFile 的 mustExist 擋掉）
    static func syncNamesFile(_ url: URL, local: [MerchantName], mustExist: Bool) throws -> [String: MerchantName] {
        var array: [Any] = []
        do {
            let data = try coordinatedRead(url)
            if !data.isEmpty {
                let object = try JSONSerialization.jsonObject(with: data, options: [])
                guard let parsed = object as? [Any] else { throw FolderError.namesNotArray }
                array = parsed
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile && !mustExist {
            // 資料夾模式還沒有店名檔：當成空的，有東西要寫時才建
        }
        let cloud: [String: MerchantName] = MerchantNames.records(array)
        if !local.contains(where: { (record: MerchantName) -> Bool in MerchantNames.isMissing(record, in: cloud) }) {
            return cloud
        }
        do {
            try updateEntriesFile(url, mustExist: mustExist, transform: { (list: [Any]) -> [Any] in
                return MerchantNames.apply(local, to: list)
            })
        } catch FolderError.entriesMissing {
            // updateEntriesFile 是跟記帳共用的，丟出的是記帳檔的錯誤，這裡換成店名檔的
            throw FolderError.namesMissing
        } catch FolderError.notArray {
            throw FolderError.namesNotArray
        }
        let data = try coordinatedRead(url)
        let object = try JSONSerialization.jsonObject(with: data, options: [])
        guard let written = object as? [Any] else { throw FolderError.namesNotArray }
        return MerchantNames.records(written)
    }

    // MARK: - 共用

    /// 在背景執行緒開啟資料夾權限做事，做完回主執行緒更新畫面。
    private func run<T>(work: @escaping (Source) throws -> T, success: @escaping (T) -> Void) {
        let src: Source
        do {
            src = try resolveSource()
        } catch {
            showError(error)
            return
        }
        busy = true
        ioQueue.async {
            let started = src.begin()
            let result = Result<T, Error>(catching: { try work(src) })
            Source.end(started)
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let value): success(value)
                case .failure(let error): self.showError(error)
                }
            }
        }
    }

    static func coordinatedRead(_ url: URL) throws -> Data {
        var coordError: NSError?
        var result = Result<Data, Error>.failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
            result = Result<Data, Error>(catching: { try Data(contentsOf: readURL) })
        }
        if let coordError = coordError {
            throw coordError
        }
        return try result.get()
    }

    static func readEntries(_ url: URL) throws -> [Entry] {
        let data = try coordinatedRead(url)
        if data.isEmpty { return [] }
        let object = try JSONSerialization.jsonObject(with: data, options: [])
        guard let array = object as? [Any] else { throw FolderError.notArray }
        var list: [Entry] = []
        for item in array {
            if let entry = Entry.fromJSON(item) { list.append(entry) }
        }
        return list
    }

    /// 讀出 entries.json 的原始陣列、交給 transform 改、再寫回。
    /// 用原始 JSON 物件讀寫，電腦端寫的其他欄位原樣保留；檔案不存在當空陣列。
    /// mustExist（檔案模式用）：檔案不在或是 0 位元組就不寫。單選一個檔時 App 不能建新檔，
    /// 而且雲端硬碟還沒把內容下載下來時看起來也像「不存在／空的」，這時寫下去會蓋掉原本的記帳。
    static func updateEntriesFile(_ url: URL, mustExist: Bool, transform: ([Any]) -> [Any]) throws {
        var coordError: NSError?
        var result = Result<Void, Error>.failure(CocoaError(.fileWriteUnknown))
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { writeURL in
            result = Result<Void, Error>(catching: { () throws -> Void in
                var list: [Any] = []
                let exists: Bool = FileManager.default.fileExists(atPath: writeURL.path)
                if mustExist && !exists { throw FolderError.entriesMissing }
                if exists {
                    let data = try Data(contentsOf: writeURL)
                    if mustExist && data.isEmpty { throw FolderError.entriesMissing }
                    if !data.isEmpty {
                        let object = try JSONSerialization.jsonObject(with: data, options: [])
                        guard let array = object as? [Any] else { throw FolderError.notArray }
                        list = array
                    }
                }
                let changed: [Any] = transform(list)
                let out = try JSONSerialization.data(withJSONObject: changed, options: [.prettyPrinted, .sortedKeys])
                // 不用 .atomic：原子寫入是「寫暫存檔再換名」，雲端硬碟可能當成刪檔＋新檔兩個動作同步
                try out.write(to: writeURL, options: [])
            })
        }
        if let coordError = coordError {
            throw coordError
        }
        try result.get()
    }

    private static func idOf(_ item: Any) -> String? {
        guard let dict = item as? [String: Any] else { return nil }
        return dict["id"] as? String
    }

    /// 在陣列尾端追加；檔案裡已有同 id 的就跳過（補寫不會重複）
    static func appendEntries(_ url: URL, entries: [Entry], mustExist: Bool) throws {
        try updateEntriesFile(url, mustExist: mustExist, transform: { (list: [Any]) -> [Any] in
            var out: [Any] = list
            var seen: Set<String> = []
            for item in list {
                if let existing = FolderStore.idOf(item) { seen.insert(existing) }
            }
            for entry in entries {
                if seen.contains(entry.id) { continue }
                out.append(entry.toJSON())
                seen.insert(entry.id)
            }
            return out
        })
    }

    /// 刪掉同 id 且還沒被電腦配對（matched 不是 true）的那一筆
    static func removeEntry(_ url: URL, id: String, mustExist: Bool) throws {
        try updateEntriesFile(url, mustExist: mustExist, transform: { (list: [Any]) -> [Any] in
            return list.filter { (item: Any) -> Bool in
                guard let dict = item as? [String: Any], (dict["id"] as? String) == id else { return true }
                return (dict["matched"] as? Bool) == true
            }
        })
    }

    /// 幫記帳檔裡 id 那一筆補 place，其他筆與其他欄位原樣保留。
    /// 檔案裡沒有這筆（還沒寫入或已刪除）或已經有地點時不寫，回 nil
    static func setPlace(_ url: URL, id: String, place: String, mustExist: Bool) throws -> [Entry]? {
        let needed: Bool = try readEntries(url).contains(where: { (e: Entry) -> Bool in e.id == id && e.place.isEmpty })
        if !needed { return nil }
        try updateEntriesFile(url, mustExist: mustExist, transform: { (list: [Any]) -> [Any] in
            return list.map { (item: Any) -> Any in
                guard var dict = item as? [String: Any], (dict["id"] as? String) == id else { return item }
                dict["place"] = place
                return dict
            }
        })
        return try readEntries(url)
    }

    // MARK: - 本機待寫入佇列（App 私有資料夾，不進雲端）

    private static var pendingURL: URL {
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("pending_entries.json")
    }

    static func loadPending() -> [Entry] {
        let url: URL = pendingURL
        if !FileManager.default.fileExists(atPath: url.path) { return [] }
        let array: [Any]
        do {
            let data = try Data(contentsOf: url)
            if data.isEmpty { return [] }
            let object = try JSONSerialization.jsonObject(with: data, options: [])
            guard let parsed = object as? [Any] else { throw FolderError.notArray }
            array = parsed
        } catch {
            AppLog.writeError("讀取待寫入資料", error)
            keepBrokenPending(url)
            return []
        }
        var list: [Entry] = []
        for item in array {
            if let entry = Entry.fromJSON(item) { list.append(entry) }
        }
        return list
    }

    /// 讀不懂的佇列檔改名留著，下一次存檔才不會把它蓋掉
    private static func keepBrokenPending(_ url: URL) {
        let name: String = "pending_entries.broken-" + String(Int(Date().timeIntervalSince1970)) + ".json"
        do {
            try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent(name))
        } catch {
            AppLog.writeError("保留待寫入資料", error)
        }
    }

    /// 回傳 false＝沒寫進手機
    @discardableResult
    static func savePending(_ list: [Entry]) -> Bool {
        let url: URL = pendingURL
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
            let array: [Any] = list.map { (e: Entry) -> Any in e.toJSON() }
            let data = try JSONSerialization.data(withJSONObject: array, options: [.prettyPrinted, .sortedKeys])
            // 本機檔用原子寫入：背景執行中途被系統結束時，舊內容仍完整
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            AppLog.writeError("儲存待寫入資料", error)
            return false
        }
    }

    private func showInfo(_ text: String) {
        message = text
        detail = nil
        isError = false
    }

    func showError(_ error: Error) {
        let ns = error as NSError
        // 外層常是一般的檔案錯誤，底層才是雲端硬碟的錯誤：畫面與紀錄都用底層的代碼，才提示得到檢查帳號
        var cause: NSError = ns
        if ns.domain != "NSFileProviderErrorDomain",
           let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           under.domain == "NSFileProviderErrorDomain" {
            cause = under
        }
        AppLog.writeError("操作失敗", cause)
        var text = "\(ns.domain) \(ns.code)\n\(ns.localizedDescription)"
        if let under = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += "\n詳細原因：\(under.domain) \(under.code) \(under.localizedDescription)"
        }
        if error is DecodingError {
            text += "\n\(error)"
        }
        detail = text
        if error is FolderError {
            message = error.localizedDescription
        } else if error is DecodingError {
            message = "資料檔格式錯誤"
        } else {
            message = AppLog.friendlyError(cause.domain, cause.code)
        }
        isError = true
    }
}
