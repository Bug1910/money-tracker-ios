// 角色：從 App 外面「直接開記帳」的轉接頭。
// 主畫面長按圖示的「記帳」由這裡接住，記在 LaunchRouter，RootView 看到就打開記帳畫面。
// 網址 moneytracker://add 由 RootView 直接處理，不經過這裡。
// 需要 App 宣告掛上 QuickActionAppDelegate（@UIApplicationDelegateAdaptor），快捷選單才會生效。
import Combine
import SwiftUI
import UIKit

final class LaunchRouter: ObservableObject {
    static let shared = LaunchRouter()
    /// Info.plist 的 UIApplicationShortcutItemType
    static let addShortcutType: String = "com.bug1910.moneytracker.add"

    @Published var pendingAdd = false

    /// 要開記帳但別的面板還開著：各畫面收到後收掉自己的面板
    let closePanels = PassthroughSubject<Void, Never>()

    /// 畫面上是否已經蓋著任何面板。面板開著時再開記帳會疊不上去，要先收掉
    @MainActor
    static var hasOpenPanel: Bool {
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { (scene: UIScene) -> UIWindowScene? in
            return scene as? UIWindowScene
        }
        return scenes.contains { (scene: UIWindowScene) -> Bool in
            return scene.windows.contains { (window: UIWindow) -> Bool in
                return window.rootViewController?.presentedViewController != nil
            }
        }
    }

    @discardableResult
    func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard item.type == LaunchRouter.addShortcutType else { return false }
        pendingAdd = true
        return true
    }
}

final class QuickActionAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // App 沒開著時，點快捷選單的項目是跟著場景一起送進來的
        if let item = options.shortcutItem {
            LaunchRouter.shared.handle(item)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

/// App 已經開著時，快捷選單的項目送到場景代理
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        completionHandler(LaunchRouter.shared.handle(shortcutItem))
    }
}
