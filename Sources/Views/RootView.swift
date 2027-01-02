// 角色：App 的骨架。四個分頁：首頁／支出／事項／設定。
// 底部列是自畫的五欄（v14）：中間「記帳」膠囊一步打開記帳畫面；刪掉記帳後，底部列上方會出現「復原」。
// 還沒選資料夾或讀不到快照時，各分頁改顯示「尚無資料」引導去設定（記帳仍可用，會先存在手機）。
import SwiftUI

enum AppTab: Hashable {
    case home
    case spend
    case items
    case settings
}

struct RootView: View {
    @StateObject private var store = FolderStore.shared
    @State private var showAdd = false
    @State private var tab: AppTab = .home
    /// 支出頁上方切換停在哪一個（2＝固定扣款）
    @State private var spendMode: Int = 0
    /// 首頁或事項頁帶去支出頁的次數；支出頁看到它變了就捲回最上面
    @State private var spendJump: Int = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 底部列放在 TabView 外面：四頁（含自帶導覽的設定頁）都不會被它蓋住
        VStack(spacing: 0) {
            TabView(selection: $tab) {
                page(title: "首頁", isHome: true) { (snap: Snapshot) -> AnyView in
                    AnyView(HomeView(snapshot: snap, entries: store.visibleEntries, isCovered: showAdd, isBusy: store.busy, store: store, openFixedCharges: openFixedCharges))
                }
                .tabItem { Label("首頁", systemImage: "house") }
                .tag(AppTab.home)

                page(title: "支出") { (snap: Snapshot) -> AnyView in
                    AnyView(SpendView(snapshot: snap, entries: store.visibleEntries, store: store, mode: $spendMode, jump: spendJump))
                }
                .tabItem { Label("支出", systemImage: "chart.pie") }
                .tag(AppTab.spend)

                page(title: "事項") { (snap: Snapshot) -> AnyView in
                    AnyView(ItemsView(snapshot: snap, openFixedCharges: openFixedCharges))
                }
                .tabItem { Label("事項", systemImage: "checklist") }
                .tag(AppTab.items)

                SettingsView(store: store)
                    .toolbar(.hidden, for: .tabBar)
                    .tabItem { Label("設定", systemImage: "gearshape") }
                    .tag(AppTab.settings)
            }
            // 提示自己佔一列高度：顯示期間清單跟著縮短，最下面一列才不會被蓋住
            nameToast
            bottomBar
        }
        .background(Theme.bg.ignoresSafeArea())
        // App 只做深色：系統元件（清單、導覽列、面板）也一起固定
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showAdd) {
            AddEntryView(store: store)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        // 要放在 sheet 外層，記帳面板的「取消」等系統按鈕才會吃到主色
        .tint(Theme.accent)
        // moneytracker://add：直接開記帳
        .onOpenURL { (url: URL) in
            if url.scheme?.lowercased() == "moneytracker" && url.host?.lowercased() == "add" {
                openAddFromOutside()
            }
        }
        // 主畫面長按圖示的「記帳」。冷啟動時值已經是 true，訂閱當下就收得到
        .onReceive(LaunchRouter.shared.$pendingAdd) { (pending: Bool) in
            guard pending else { return }
            // 晚一拍再改回 false：在通知當下改，會被原本那次寫入蓋掉
            DispatchQueue.main.async {
                LaunchRouter.shared.pendingAdd = false
                openAddFromOutside()
            }
        }
        .onAppear {
            if store.folderName == nil { store.restoreSource() }
            if store.folderName != nil && store.snapshot == nil {
                store.reload()
            }
            store.flushPending()
        }
        .onChange(of: scenePhase) { (_: ScenePhase, newPhase: ScenePhase) in
            // 回到前景：補寫佇列；資料超過一分鐘沒讀就重讀
            if newPhase == .active {
                if store.folderName == nil { store.restoreSource() }
                store.flushPending()
                // 一分鐘內不重讀快照，店名檔仍要讀一次
                store.syncMerchantNames()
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
                // 又刪了一筆時這個工作會被取消，不可把新那筆的「復原」收掉
                if !Task.isCancelled { store.lastRemoved = nil }
            }
        }
    }

    @ViewBuilder
    private var nameToast: some View {
        if let toast = store.nameToast {
            Text(toast.text)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Theme.side, in: Capsule())
                .overlay(Capsule().stroke(Theme.sideEdge, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .allowsHitTesting(false)
                .transition(.opacity)
                .task(id: toast.id) {
                    AccessibilityNotification.Announcement(toast.text).post()
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    // 被下一則提示取代時這個工作會被取消，不可把新的那則收掉
                    if !Task.isCancelled { store.nameToast = nil }
                }
        }
    }

    /// 從 App 外面開記帳（網址、長按圖示）：有別的面板開著時先收掉，等收完再開
    @MainActor
    private func openAddFromOutside() {
        // 記帳畫面已經開著：不動它，也不收它上面的面板
        if showAdd { return }
        if !LaunchRouter.hasOpenPanel {
            showAdd = true
            return
        }
        LaunchRouter.shared.closePanels.send()
        // 面板收合要一小段時間，同一拍就開會被系統擋掉
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            showAdd = true
        }
    }

    /// 首頁與事項頁共用：切到支出頁的固定扣款清單
    private func openFixedCharges() {
        spendMode = 2
        spendJump += 1
        tab = .spend
    }

    private var emptyKind: EmptyKind {
        if store.folderName == nil { return .noFolder }
        if store.busy { return .loading }
        return .notFound
    }

    private var emptyState: some View {
        EmptyStateView(kind: emptyKind, openSettings: { tab = .settings }, retry: { store.reload() })
    }

    /// 每個分頁共用的外框：導覽列＋空狀態處理＋下拉重新讀取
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
            .toolbar(.hidden, for: .tabBar)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let removed = store.lastRemoved {
                HStack {
                    Text(removed.deletedText)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    // 尺寸放在按鈕標籤裡面，整塊 64×44 都能點（放在按鈕外面只有兩個字可點）
                    Button {
                        withAnimation(reduceMotion ? nil : Motion.segmentSwitch) { store.undoRemove() }
                    } label: {
                        Text("復原")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 64, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 16)
                .background(Theme.card, in: Capsule())
                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            dock
        }
        .animation(reduceMotion ? nil : Motion.segmentSwitch, value: store.lastRemoved?.id)
    }

    private var dock: some View {
        HStack(alignment: .top, spacing: 0) {
            tabButton(.home, title: "首頁", icon: "house")
            tabButton(.spend, title: "支出", icon: "chart.bar")
            addButton
            tabButton(.items, title: "事項", icon: "list.bullet")
            tabButton(.settings, title: "設定", icon: "slider.horizontal.3")
        }
        .padding(.top, 10)
        .padding(.bottom, 2)
        .background(Theme.dock.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
        .accessibilityElement(children: .contain)
    }

    /// 字級固定（跟系統分頁列一樣不放大），長按由大型內容檢視器放大
    private func tabButton(_ target: AppTab, title: String, icon: String) -> some View {
        let selected: Bool = tab == target
        return Button(action: { tab = target }) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 23)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Theme.accent : Theme.text2)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label(title, systemImage: icon)
        }
    }

    private var addButton: some View {
        Button(action: { showAdd = true }) {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .accessibilityHidden(true)
                Text("記帳")
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.onAccent)
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .frame(height: 46)
            .background(Theme.accent, in: Capsule())
            // 外圈 4pt 淡藍
            .padding(4)
            .background(Theme.accent.opacity(0.16), in: Capsule())
            .frame(minWidth: 88)
        }
        .buttonStyle(PressableStyle(scale: 0.95))
        .accessibilityHint("開啟記帳畫面")
        .accessibilityShowsLargeContentViewer {
            Label("記帳", systemImage: "plus")
        }
    }
}
