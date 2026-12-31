// 角色：「捷徑」App 的收單窗口。
// iPhone 的錢包交易自動化在感應付款當下執行這個動作，把金額、店家、卡片、地點交進來，
// App 不用打開：先存進手機本機佇列，再補寫 entries.json（寫不進去留在佇列，下次開 App 自動補）。
// 任何欄位缺漏都照樣記，不丟錯，自動化才不會中斷。
import AppIntents
import Foundation

struct AddCardPaymentIntent: AppIntent {
    static var title: LocalizedStringResource = "新增刷卡紀錄"
    static var description = IntentDescription("將一筆刷卡消費的金額、店家、卡片與地點存入記帳紀錄。")
    static var openAppWhenRun: Bool = false

    /// 用文字收：交易金額可能帶幣別（例如 "NT$1,234.00"）
    @Parameter(title: "金額")
    var amountText: String?

    @Parameter(title: "店家")
    var merchant: String?

    @Parameter(title: "卡片")
    var card: String?

    @Parameter(title: "地點")
    var place: String?

    static var parameterSummary: some ParameterSummary {
        // 四個欄位各自一列：寫成一整句時，欄位名稱會重複出現、色塊還會被斷行切開
        Summary("新增刷卡紀錄") {
            \.$amountText
            \.$merchant
            \.$card
            \.$place
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let parsed: CardPayment.Amount? = CardPayment.parseAmount(amountText)
        var value: Int = 0
        var note: String = "金額待補"
        if let parsed = parsed, parsed.isForeign {
            // 外幣不換算、不當台幣扣：金額留 0，原文放備註
            note = CardPayment.foreignPrefix + CardPayment.clean(amountText) + "・金額待補"
        } else if let parsed = parsed, parsed.value != 0 {
            // 退款記負數：畫面顯示「−N」；電腦端只收正數，不會被當成支出
            value = parsed.isRefund ? -parsed.value : parsed.value
            note = parsed.isRefund ? "退款" : ""
        }
        let store: FolderStore = FolderStore.shared
        let outcome: FolderStore.CardPaymentResult = store.recordCardPayment(
            amount: value,
            merchant: CardPayment.clean(merchant),
            place: CardPayment.clean(place),
            card: CardPayment.clean(card),
            note: note
        )
        // 重複的那次也補寫一次：前一次可能還沒寫進雲端
        await store.flushAndWait(timeout: 15)

        let text: String
        if outcome == .failed {
            text = "記錄失敗"
        } else if outcome == .duplicate {
            text = "已有相同紀錄"
        } else if value == 0 {
            text = "金額待補"
        } else if value < 0 {
            text = "已記錄退款 " + Formats.money(Double(-value))
        } else {
            text = "已記錄 " + Formats.money(Double(value))
        }
        return .result(value: text, dialog: "\(text)")
    }
}

/// 讓動作一定出現在「捷徑」App
struct MoneyTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddCardPaymentIntent(),
            phrases: ["用\(.applicationName)新增刷卡紀錄"],
            shortTitle: "新增刷卡紀錄",
            systemImageName: "creditcard"
        )
    }
}
