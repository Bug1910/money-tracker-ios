// 角色：App 的大門。
// 開 App 時只做一件事：把主骨架 RootView 擺出來。
import SwiftUI

@main
struct MoneyTrackerApp: App {
    // 主畫面長按圖示的「記帳」要靠這個代理接住（LaunchRouter.swift），沒掛上只會單純打開 App
    @UIApplicationDelegateAdaptor(QuickActionAppDelegate.self) private var appDelegate

    init() {
        AppLog.purgeOld()
        AppLog.write("App 啟動")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
