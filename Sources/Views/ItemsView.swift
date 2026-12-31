// 角色：事項頁。需要他動手或確認的事集中一處：待處理、近期帳單、固定扣款（入口，有不符會寫項數）、待確認、帳戶更新。
// 訂閱已併在固定扣款清單裡，只有沒有清單的舊快照才另外列「訂閱」。
// 逾期與其他狀態一律中性色，靠「逾期 N 天」文字辨識。待確認只顯示日期＋金額＋類別，不顯示店名（隱私規則）。
import SwiftUI

struct ItemsView: View {
    let snapshot: Snapshot
    /// 切到支出頁並停在固定扣款清單
    let openFixedCharges: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 待處理左側標籤的最小寬度（放得下 4 個字），讓標題左緣對齊
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 70

    /// 同標題同日期已列在「待處理」的帳單，這裡不再列一次
    private var sortedDue: [Snapshot.DueItem] {
        let listed: [Snapshot.ActionItem] = actions
        return snapshot.due
            .filter { (d: Snapshot.DueItem) -> Bool in
                !listed.contains { (a: Snapshot.ActionItem) -> Bool in
                    (a.target == "due" || a.target == "fixed") && a.title == d.title && a.date == d.date
                }
            }
            .sorted { (a: Snapshot.DueItem, b: Snapshot.DueItem) -> Bool in a.date < b.date }
    }

    private var actions: [Snapshot.ActionItem] {
        return snapshot.actions ?? []
    }

    /// 「幾天未更新」算的是最後一次確認餘額的日期（seen），跟圖示用的 stale 同一個依據；
    /// 舊快照沒有 seen 才退回最後一筆交易日（as_of）
    private func freshness(_ account: Snapshot.Account) -> String {
        let confirmed: String = account.seen.isEmpty ? account.asOf : account.seen
        guard !confirmed.isEmpty, let days = Formats.daysFromToday(confirmed) else { return "未更新" }
        if days >= 0 { return "今日確認" }
        // 打勾的帳戶寫「N 天前確認」；時鐘圖示（需要更新）的才寫「未更新」
        return account.stale ? "\(-days) 天未更新" : "\(-days) 天前確認"
    }

    private var hasAnything: Bool {
        return !actions.isEmpty || !snapshot.due.isEmpty || !snapshot.pending.isEmpty || !snapshot.subscriptions.isEmpty || !snapshot.fixedCharges.isEmpty
    }

    var body: some View {
        List {
            if !hasAnything {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(Theme.accent)
                        Text("目前無事項").font(.headline).foregroundStyle(Theme.text)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .accessibilityElement(children: .combine)
                }
                .listRowBackground(Theme.card)
            }

            if !actions.isEmpty {
                Section("待處理") {
                    ForEach(actions) { (item: Snapshot.ActionItem) in
                        actionRow(item)
                    }
                }
                .listRowBackground(Theme.card)
            }

            if !sortedDue.isEmpty {
                Section("近期帳單") {
                    ForEach(sortedDue) { (item: Snapshot.DueItem) in
                        dueRow(item)
                    }
                }
                .listRowBackground(Theme.card)
            }

            if !snapshot.fixedCharges.isEmpty {
                Section("固定扣款") {
                    fixedChargesRow
                }
                .listRowBackground(Theme.card)
            }

            if !snapshot.pending.isEmpty {
                Section {
                    ForEach(snapshot.pending) { (item: Snapshot.PendingItem) in
                        HStack {
                            Text(Formats.shortDate(item.date)).foregroundStyle(Theme.text2)
                            Text(Formats.category(item.category)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(Formats.money(item.amount)).monospacedDigit().foregroundStyle(Theme.text)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("待確認")
                } footer: {
                    Text("分類或用途待補，電腦端整理時確認")
                }
                .listRowBackground(Theme.card)
            }

            // 有固定扣款清單時訂閱已列在裡面，這裡不再列一次；舊快照沒有清單才顯示
            if snapshot.fixedCharges.isEmpty && !snapshot.subscriptions.isEmpty {
                Section("訂閱") {
                    ForEach(snapshot.subscriptions) { (sub: Snapshot.Subscription) in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(sub.name).foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(Formats.money(sub.amount)) / \(sub.period)")
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.text)
                            }
                            if !sub.note.isEmpty {
                                Text(sub.note).font(.footnote).foregroundStyle(Theme.text2)
                            }
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                }
                .listRowBackground(Theme.card)
            }

            if let assets = snapshot.assets, !assets.accounts.isEmpty {
                Section {
                    ForEach(assets.accounts) { (account: Snapshot.Account) in
                        HStack {
                            Image(systemName: account.stale ? "clock.badge.exclamationmark" : "checkmark.circle")
                                .foregroundStyle(account.stale ? Theme.stale : Theme.accent)
                                .accessibilityHidden(true)
                            Text(account.name).foregroundStyle(Theme.text)
                            Spacer()
                            Text(freshness(account)).font(.footnote).foregroundStyle(Theme.text2)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("帳戶更新")
                } footer: {
                    Text("時鐘圖示表示該帳戶資料需要更新")
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .modifier(SolidNavigationBar())
    }

    /// 固定扣款入口：有不符就寫項數，整列點了到支出頁的固定扣款清單。中性色，不用警示色
    private var fixedChargesRow: some View {
        var mismatch: Int = 0
        for charge in snapshot.fixedCharges where charge.mismatchLabel != nil {
            mismatch += 1
        }
        let title: String = mismatch > 0 ? "\(mismatch) 項與扣款紀錄不符" : "目前無不符項目"
        let detail: String = "共 \(snapshot.fixedCharges.count) 項（含訂閱）"
        return Button(action: openFixedCharges) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("開啟支出頁的固定扣款清單")
    }

    /// 輔助字級時改上下排：標籤、標題、金額左右擠在一起會一字一行
    @ViewBuilder
    private func actionRow(_ item: Snapshot.ActionItem) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                actionLabel(item)
                actionText(item)
                actionAmount(item)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                actionLabel(item)
                    .frame(minWidth: labelWidth, alignment: .leading)
                actionText(item)
                Spacer()
                actionAmount(item)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }

    private func actionLabel(_ item: Snapshot.ActionItem) -> some View {
        Text(item.label)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.text)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 2)
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
    }

    private func actionText(_ item: Snapshot.ActionItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(actionTitle(item)).foregroundStyle(Theme.text)
            if !item.date.isEmpty {
                Text(Formats.shortDate(item.date) + "・" + Formats.relativeDays(item.date))
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
        }
    }

    @ViewBuilder
    private func actionAmount(_ item: Snapshot.ActionItem) -> some View {
        if let amount = item.amount {
            Text(Formats.money(amount)).monospacedDigit().foregroundStyle(Theme.text)
        }
    }

    /// 有筆數的項目在標題後面寫「N 筆」
    private func actionTitle(_ item: Snapshot.ActionItem) -> String {
        guard let count = item.count else { return item.title }
        return item.title + " \(count) 筆"
    }

    private func dueRow(_ item: Snapshot.DueItem) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).foregroundStyle(Theme.text)
                Text(Formats.shortDate(item.date) + "・" + Formats.relativeDays(item.date))
                    .font(.footnote)
                    .foregroundStyle(Theme.text2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = item.amount {
                    Text(Formats.money(amount)).monospacedDigit().foregroundStyle(Theme.text)
                }
                if item.paidGuess {
                    Text("疑似已繳").font(.footnote).foregroundStyle(Theme.text2)
                }
            }
        }
        .frame(minHeight: 44)
        .opacity(item.paidGuess ? 0.6 : 1.0)
        .accessibilityElement(children: .combine)
    }
}
