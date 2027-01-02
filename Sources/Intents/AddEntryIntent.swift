// 角色：捷徑動作「記帳」，給手機側邊的「動作按鈕」用：不開 App，問金額就記完。
// 分類預設「餐飲」、付款預設現金；地點可以接捷徑的「取得目前位置」裡的街道。
// 先存進手機本機佇列，再補寫記帳檔（寫不進去留在佇列，下次開 App 自動補）。
import AppIntents
import Foundation

enum ShortcutPayMethod: String, AppEnum {
    case cash
    case card

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "付款方式"
    static var caseDisplayRepresentations: [ShortcutPayMethod: DisplayRepresentation] = [
        .cash: "現金",
        .card: "刷卡"
    ]
}

enum AddEntryIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount
    case saveFailed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidAmount: return "金額無效，請輸入大於 0 的數字。本筆未記錄"
        case .saveFailed: return "手機儲存失敗，本筆未記錄，請開啟 App 重新記帳"
        }
    }
}

struct AddEntryIntent: AppIntent {
    static var title: LocalizedStringResource = "記帳"
    static var description = IntentDescription("不開啟 App，直接記一筆消費。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "金額", requestValueDialog: "請輸入金額")
    var amount: Double

    @Parameter(title: "分類", default: "餐飲")
    var category: String

    @Parameter(title: "付款方式", default: ShortcutPayMethod.cash)
    var method: ShortcutPayMethod

    @Parameter(title: "地點")
    var place: String?

    static var parameterSummary: some ParameterSummary {
        // 欄位直接排在動作那一行；放進展開區在 iOS 27 實機看不到（見 AddCardPaymentIntent）
        Summary("記帳 \(\.$amount) \(\.$category) \(\.$method) \(\.$place)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard amount.isFinite, amount.rounded() >= 1, amount < 100_000_000 else {
            throw AddEntryIntentError.invalidAmount
        }
        let value: Int = Int(amount.rounded())
        var name: String = CardPayment.clean(category)
        if name.isEmpty { name = QuickPicks.defaultCategory }
        if name == "未分類" { name = "" }

        let store: FolderStore = FolderStore.shared
        let saved: Bool = store.recordShortcut(
            amount: value,
            category: name,
            // 捷徑可能接整個「目前位置」或完整地址：只留路名與段，切不出來就不寫
            place: StreetName.parse(CardPayment.clean(place)) ?? "",
            method: method == .card ? Entry.methodCard : Entry.methodCash
        )
        guard saved else { throw AddEntryIntentError.saveFailed }
        await store.flushAndWait(timeout: 15)

        let text: String = "已記帳 " + Formats.money(Double(value))
        // 動作按鈕記帳沒有畫面，要回一句話才知道有記到
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}
