// 角色：App 的骨架（v6）。底下四個分頁：首頁／支出／事項／設定。
// 前三頁底部都有一顆大大的「記帳」按鈕（一步打開記帳畫面）；刪掉記帳後，按鈕上方會出現「復原」。
// 還沒選資料夾或讀不到快照時，各分頁改顯示「尚無資料」引導去設定（記帳仍可用，會先存在手機）。
import SwiftUI

enum AppTab: Hashable {
    case home
    case spend
    case items
    case settings
}

struct RootView: View {
    @StateObject private var store = FolderStore()
    @State private var showAdd = false
    @State private var tab: AppTab = .home
    /// 支出頁上方切換停在哪一個（2＝固定扣款）
    @State private var spendMode: Int = 0
    /// 事項頁帶去支出頁的次數；支出頁看到它變了就捲回最上面
    @State private var spendJump: Int = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TabView(selection: $tab) {
            page(title: "首頁", isHome: true) { (snap: Snapshot) -> AnyView in
                AnyView(HomeView(snapshot: snap, entries: store.visibleEntries, isCovered: showAdd, isBusy: store.busy, store: store))
            }
            .tabItem { Label("首頁", systemImage: "house") }
            .tag(AppTab.home)

            page(title: "支出") { (snap: Snapshot) -> AnyView in
                AnyView(SpendView(snapshot: snap, mode: $spendMode, jump: spendJump))
            }
            .tabItem { Label("支出", systemImage: "chart.pie") }
            .tag(AppTab.spend)

            page(title: "事項") { (snap: Snapshot) -> AnyView in
                AnyView(ItemsView(snapshot: snap, openFixedCharges: {
                    spendMode = 2
                    spendJump += 1
                    tab = .spend
                }))
            }
            .tabItem { Label("事項", systemImage: "checklist") }
            .tag(AppTab.items)

            SettingsView(store: store)
                .tabItem { Label("設定", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .tint(Theme.accent)
        .sheet(isPresented: $showAdd) {
            AddEntryView(store: store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        .onAppear {
            if store.folderName != nil && store.snapshot == nil {
                store.reload()
            }
            store.flushPending()
        }
        .onChange(of: scenePhase) { (_: ScenePhase, newPhase: ScenePhase) in
            // 回到前景：補寫佇列；資料超過一分鐘沒讀就重讀
            if newPhase == .active {
                store.flushPending()
                if store.folderName != nil && !store.busy {
                    if let at = store.readAt {
                        if Date().timeIntervalSince(at) > 60 { store.reload() }
                    } else {
                        store.reload()
                    }
                }
            }
        }
        .task(id: store.lastRemoved?.id) {
            // 「復原」按鈕只留 6 秒
            if store.lastRemoved != nil {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                store.lastRemoved = nil
            }
        }
    }

    private var emptyKind: EmptyKind {
        if store.folderName == nil { return .noFolder }
        if store.busy { return .loading }
        return .notFound
    }

    private var emptyState: some View {
        EmptyStateView(kind: emptyKind, openSettings: { tab = .settings }, retry: { store.reload() })
    }

    /// 每個分頁共用的外框：導覽列＋空狀態處理＋下拉重新讀取＋底部「記帳」
    /// 已有資料再重新讀取時，大數字不閃爍，改顯示小轉圈（首頁畫在自己的標題列，其他頁在導覽列）
    /// isHome：首頁不用導覽列，有資料時由 HomeView 自畫標題列，空狀態與讀取中畫面用同一個
    private func page(title: String, isHome: Bool = false, content: @escaping (Snapshot) -> AnyView) -> some View {
        NavigationStack {
            Group {
                if let snap = store.snapshot {
                    content(snap)
                } else if isHome {
                    VStack(spacing: 0) {
                        HomeHeader()
                        emptyState
                    }
                    .background(Theme.bg.ignoresSafeArea())
                    .toolbar(.hidden, for: .navigationBar)
                } else {
                    emptyState
                        .background(Theme.bg.ignoresSafeArea())
                }
            }
            .navigationTitle(title)
            .refreshable { store.reload() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if store.busy && store.snapshot != nil {
                        ProgressView()
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomBar
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let removed = store.lastRemoved {
                HStack {
                    Text("已刪除 " + Formats.money(removed.amount))
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Button("復原") {
                        withAnimation(reduceMotion ? nil : .default) { store.undoRemove() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                }
                .padding(.horizontal, 16)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.line.opacity(0.18), lineWidth: 1))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Button(action: { showAdd = true }) {
                Label("記帳", systemImage: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("開啟記帳畫面，僅需輸入金額")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .background(.bar)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: store.lastRemoved?.id)
    }
}
