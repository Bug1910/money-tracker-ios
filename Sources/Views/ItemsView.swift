// 角色：事項頁（v6）。需要他動手或確認的事集中一處：待處理、近期帳單、待確認、訂閱、帳戶更新。
// 逾期與其他狀態一律中性色，靠「逾期 N 天」文字辨識。待確認只顯示日期＋金額＋類別，不顯示店名（隱私規則）。
import SwiftUI

struct ItemsView: View {
    let snapshot: Snapshot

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

    private func freshness(_ account: Snapshot.Account) -> String {
        guard !account.asOf.isEmpty, let days = Formats.daysFromToday(account.asOf) else { return "未更新" }
        if days >= 0 { return "已更新" }
        return "\(-days) 天未更新"
    }

    private var hasAnything: Bool {
        return !actions.isEmpty || !snapshot.due.isEmpty || !snapshot.pending.isEmpty || !snapshot.subscriptions.isEmpty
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

            if !snapshot.subscriptions.isEmpty {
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
                    Text("超過 30 天未更新的帳戶另行標示")
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
    }

    private func actionRow(_ item: Snapshot.ActionItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(item.label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .overlay(Capsule().stroke(Theme.line.opacity(0.5), lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).foregroundStyle(Theme.text)
                if !item.date.isEmpty {
                    Text(Formats.shortDate(item.date) + "・" + Formats.relativeDays(item.date))
                        .font(.footnote)
                        .foregroundStyle(Theme.text2)
                }
            }
            Spacer()
            if let amount = item.amount {
                Text(Formats.money(amount)).monospacedDigit().foregroundStyle(Theme.text)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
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
