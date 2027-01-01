// 角色：店名對照的「名冊」。電腦端認不出的卡片帳單名稱，使用者在明細點一下自己打店名，這裡記住「帳單名稱 → 店名」。
// 手機本機存一份（不用連得到雲端就能立刻套用），再併進雲端的 merchant_names.json 給電腦端讀。
// 這個檔只有純資料與本機讀寫；雲端檔的讀寫在 FolderStore.swift。
import Foundation

struct MerchantName {
    /// 卡片帳單上的完整字串（含付款管道字頭），是對照的鍵，一個字都不能改
    let raw: String
    /// 使用者打的店名；空字串＝取消命名。取消的紀錄也要留著，電腦端靠它知道要還原
    let name: String
    /// 跟記帳 created_at 同一種格式
    let updatedAt: String
    /// 還沒確認寫進雲端檔（只存在本機檔，不寫進雲端檔）
    var unsynced: Bool = false

    static func fromJSON(_ item: Any) -> MerchantName? {
        guard let dict = item as? [String: Any],
              let raw = dict["raw"] as? String,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let name = dict["name"] as? String else { return nil }
        let stamp: String = (dict["updated_at"] as? String) ?? ""
        return MerchantName(raw: raw, name: name, updatedAt: stamp, unsynced: (dict["unsynced"] as? Bool) ?? false)
    }

    func toJSON() -> [String: Any] {
        return ["raw": raw, "name": name, "updated_at": updatedAt]
    }
}

/// 明細一列要顯示的店名與狀態
struct MerchantTitle {
    let title: String
    let raw: String?
    let canName: Bool
    /// 目前顯示的是使用者自己命名的
    let isNamed: Bool
}

enum MerchantNames {
    static let maxLength: Int = 20

    // MARK: - 套用到明細

    static func resolve(_ item: Snapshot.DayItem, names: [String: MerchantName]) -> MerchantTitle {
        guard let raw = item.titleRaw else {
            return MerchantTitle(title: item.title, raw: nil, canName: false, isNamed: false)
        }
        let record: MerchantName? = names[raw]
        if let record = record, !record.name.isEmpty {
            return MerchantTitle(title: record.name, raw: raw, canName: true, isNamed: true)
        }
        var title: String = item.title
        // 取消命名時快照可能還是上一版（標題仍是舊店名），要等電腦端下次產快照，先用帳單名稱頂著
        if record != nil && item.titleSource == "alias" { title = withoutPrefix(raw) }
        return MerchantTitle(title: title, raw: raw, canName: !item.titleKnown || record != nil, isNamed: false)
    }

    /// 拿掉 "XXXX*" 這種付款管道字頭
    private static func withoutPrefix(_ raw: String) -> String {
        guard let star = raw.firstIndex(of: "*") else { return raw }
        let rest: String = String(raw[raw.index(after: star)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return rest.isEmpty ? raw : rest
    }

    // MARK: - 輸入清理

    /// 去掉前後空白與換行；空字串代表取消命名
    static func clean(_ input: String) -> String {
        let oneLine: String = input.components(separatedBy: .newlines).joined(separator: " ")
        return oneLine.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 不能存的原因；nil ＝ 可以存。超過上限不自動截斷，讓使用者自己改
    static func problem(_ name: String) -> String? {
        if name.isEmpty { return nil }
        if name.count > maxLength { return "店名上限 \(maxLength) 字" }
        var run: Int = 0
        var longest: Int = 0
        var onlyDigits: Bool = true
        for scalar in name.unicodeScalars {
            // 只認阿拉伯數字（含全形）；國字「三」「九」是店名的一部分
            if scalar.properties.generalCategory == .decimalNumber {
                run += 1
                longest = max(longest, run)
            } else {
                run = 0
                if !scalar.properties.isWhitespace { onlyDigits = false }
            }
        }
        if onlyDigits { return "店名不可全為數字" }
        // 電腦端的隱私檢查會擋長串數字（像帳號），先在這裡擋下來
        if longest >= 6 { return "店名不可包含 6 位以上連續數字" }
        return nil
    }

    // MARK: - 合併

    /// 同一個帳單名稱只留時間最新的一筆；時間相同時 incoming（後來者）為準
    static func merge(_ base: [String: MerchantName], _ incoming: [MerchantName]) -> [String: MerchantName] {
        var out: [String: MerchantName] = base
        for record in incoming {
            if let old = out[record.raw], isEarlier(record.updatedAt, than: old.updatedAt) { continue }
            out[record.raw] = record
        }
        return out
    }

    static func records(_ array: [Any]) -> [String: MerchantName] {
        return merge([:], array.compactMap { (item: Any) -> MerchantName? in MerchantName.fromJSON(item) })
    }

    /// 雲端檔裡沒有這一筆、或比本機舊
    static func isMissing(_ record: MerchantName, in cloud: [String: MerchantName]) -> Bool {
        guard let there = cloud[record.raw] else { return true }
        if isEarlier(there.updatedAt, than: record.updatedAt) { return true }
        if isEarlier(record.updatedAt, than: there.updatedAt) { return false }
        return there.name != record.name
    }

    /// 時間字串帶著手機當下的時區位移，換時區後字串順序不等於先後，要換算成時間點再比；
    /// 任一邊讀不懂（空字串、別的格式）才退回比字串
    private static func isEarlier(_ a: String, than b: String) -> Bool {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime]
        if let first = parser.date(from: a), let second = parser.date(from: b) { return first < second }
        return a < b
    }

    /// 把本機紀錄併進雲端檔的原始陣列：不認得的鍵、讀不懂的單筆都原樣保留
    static func apply(_ local: [MerchantName], to array: [Any]) -> [Any] {
        var out: [Any] = array
        let cloud: [String: MerchantName] = records(array)
        for record in local.sorted(by: { (a: MerchantName, b: MerchantName) -> Bool in a.raw < b.raw }) {
            if !isMissing(record, in: cloud) { continue }
            var found: Bool = false
            for index in out.indices {
                guard var dict = out[index] as? [String: Any], (dict["raw"] as? String) == record.raw else { continue }
                for (key, value) in record.toJSON() { dict[key] = value }
                out[index] = dict
                found = true
            }
            if !found { out.append(record.toJSON()) }
        }
        return out
    }

    // MARK: - 手機本機（App 私有資料夾）

    private static var localURL: URL {
        let base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("merchant_names.json")
    }

    static func loadLocal() -> [String: MerchantName] {
        let url: URL = localURL
        if !FileManager.default.fileExists(atPath: url.path) { return [:] }
        do {
            let data = try Data(contentsOf: url)
            if data.isEmpty { return [:] }
            let object = try JSONSerialization.jsonObject(with: data, options: [])
            guard let array = object as? [Any] else { throw FolderError.namesNotArray }
            return records(array)
        } catch {
            AppLog.writeError("讀取本機店名", error)
            // 改名留著，下一次存檔才不會把它蓋掉
            let name: String = "merchant_names.broken-" + String(Int(Date().timeIntervalSince1970)) + ".json"
            try? FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent(name))
            return [:]
        }
    }

    /// 回傳 false＝沒寫進手機
    @discardableResult
    static func saveLocal(_ names: [String: MerchantName]) -> Bool {
        let url: URL = localURL
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
            let array: [Any] = names.keys.sorted().compactMap { (key: String) -> Any? in
                guard let record = names[key] else { return nil }
                var dict: [String: Any] = record.toJSON()
                if record.unsynced { dict["unsynced"] = true }
                return dict
            }
            let data = try JSONSerialization.data(withJSONObject: array, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: [.atomic])
            return true
        } catch {
            AppLog.writeError("儲存本機店名", error)
            return false
        }
    }
}
