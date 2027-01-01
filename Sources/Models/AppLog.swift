// 角色：App 自己的「日誌員」。
// 把開 App、讀取、記帳、錯誤這些事件一行一行記進 App 的 Documents/logs/app_YYYYMMDD.log，
// 每行開頭帶時間；超過 7 天的舊檔在啟動時自動刪。
// 檔案裡存原始代碼；設定頁另外轉成一般說明（今天與昨天），原始內容收在「詳細資訊」。
// 🔴 隱私：只記事件名稱、筆數、錯誤代碼；不記金額、店名、帳號、資料夾路徑、備註內容。
import Foundation

enum AppLog {
    private static let queue = DispatchQueue(label: "app.log")
    private static let keepDays: Int = 7

    private static var directory: URL {
        let docs: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("logs", isDirectory: true)
    }

    private static func dayStamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f.string(from: date)
    }

    private static func fileURL(for date: Date) -> URL {
        return directory.appendingPathComponent("app_" + dayStamp(date) + ".log")
    }

    /// 寫一行；失敗就算了（日誌壞掉不能拖垮 App）
    static func write(_ message: String) {
        let now = Date()
        queue.async {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd HH:mm:ss"
            let line: String = f.string(from: now) + " " + message + "\n"
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
                let url: URL = fileURL(for: now)
                if let data = line.data(using: .utf8) {
                    if FileManager.default.fileExists(atPath: url.path) {
                        let handle = try FileHandle(forWritingTo: url)
                        defer { try? handle.close() }
                        try handle.seekToEnd()
                        try handle.write(contentsOf: data)
                    } else {
                        try data.write(to: url)
                    }
                }
            } catch {
                // 不再遞迴寫 log
            }
        }
    }

    /// 只記錯誤的 domain 與 code，不記說明文字（說明可能含檔名路徑）
    static func writeError(_ context: String, _ error: Error) {
        let ns = error as NSError
        write("錯誤 " + context + " " + ns.domain + " " + String(ns.code))
    }

    /// 刪掉超過 7 天的舊日誌
    static func purgeOld() {
        queue.async {
            let cutoff: Date = Date().addingTimeInterval(-Double(keepDays) * 86400)
            let urls: [URL] = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [])) ?? []
            for url in urls where url.pathExtension == "log" {
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
                if let modified = values?.contentModificationDate, modified < cutoff {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    /// 把錯誤的 domain 與 code 換成給使用者看的一句話
    static func friendlyError(_ domain: String, _ code: Int) -> String {
        if domain.hasSuffix("FolderError") {
            // 沒有附帶值的 enum，code 就是宣告順序（見 FolderStore.swift 的 FolderError）
            switch code {
            case 0: return "尚未選擇資料來源"
            case 1: return "記帳檔格式錯誤"
            case 2: return "請選擇 entries.json"
            case 3: return "請選擇 snapshot.json"
            case 4: return "找不到記帳檔或尚未下載完成"
            case 5: return "請選擇 merchant_names.json"
            case 6: return "店名檔格式錯誤"
            case 7: return "找不到店名檔或尚未下載完成"
            default: break
            }
        }
        if domain == "NSFileProviderErrorDomain" {
            return "雲端檔案讀取失敗，請確認雲端硬碟登入帳號"
        }
        if domain == NSCocoaErrorDomain {
            switch code {
            case 4, 260: return "找不到檔案，請重新選擇"
            case 257, 513: return "無檔案存取權限，請重新選擇"
            case 3840, 4864, 4865: return "資料檔格式錯誤"
            default: break
            }
        }
        return "操作未完成，請稍後再試"
    }

    /// 一行紀錄換成「MM-dd HH:mm　說明」；認不得的格式原樣回傳
    static func display(_ line: String) -> String {
        // 行首固定是 "yyyy-MM-dd HH:mm:ss "（20 個字）
        guard line.count > 20 else { return line }
        let time: String = String(line.prefix(16).suffix(11))
        var message: String = String(line.dropFirst(20))
        let parts: [String] = message.split(separator: " ").map { (s: Substring) -> String in String(s) }
        if parts.count >= 4, parts[0] == "錯誤", let code = Int(parts[parts.count - 1]) {
            let context: String = parts[1]
            // 本機儲存失敗跟雲端檔案無關，不能叫使用者重新選檔（舊紀錄的情境字是「存佇列」）
            if context == "存佇列" || context == "儲存待寫入資料" {
                message = "本機儲存失敗"
            } else {
                message = context + "：" + friendlyError(parts[parts.count - 2], code)
            }
        }
        message = message.replacingOccurrences(of: "記帳加入佇列 佇列", with: "記帳暫存 待寫入")
        return time + "　" + message
    }

    /// 只留今天與昨天的行，轉成一般說明，最多 limit 行
    static func displayRecent(_ lines: [String], limit: Int) -> [String] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let now = Date()
        let today: String = f.string(from: now)
        let yesterday: String = f.string(from: Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now)
        let kept: [String] = lines.filter { (line: String) -> Bool in line.hasPrefix(today) || line.hasPrefix(yesterday) }
        return kept.suffix(limit).map { (line: String) -> String in display(line) }
    }

    /// 最近 count 行（跨日期由新檔往舊檔補）
    static func recent(_ count: Int) -> [String] {
        return queue.sync { () -> [String] in
            let urls: [URL] = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [])) ?? []
            let logs: [URL] = urls.filter { (u: URL) -> Bool in u.pathExtension == "log" }
                .sorted { (a: URL, b: URL) -> Bool in a.lastPathComponent > b.lastPathComponent }
            var lines: [String] = []
            for url in logs {
                let text: String = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                let part: [String] = text.split(separator: "\n").map { (s: Substring) -> String in String(s) }
                lines = part + lines
                if lines.count >= count { break }
            }
            return Array(lines.suffix(count))
        }
    }
}
