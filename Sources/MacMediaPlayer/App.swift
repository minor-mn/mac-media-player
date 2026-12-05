import AppKit

@main
@MainActor
enum MacMediaPlayerApp {
    private static let delegate = AppDelegate()

    static func main() {
        // 自前のメニューに「フルスクリーンにする」を入れるので、AppKit による自動追加は止める
        UserDefaults.standard.set(false, forKey: "NSFullScreenMenuItemEverywhere")

        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        app.run()
    }
}
