import AppKit

@MainActor
enum MainMenu {
    static func build() -> NSMenu {
        let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? ProcessInfo.processInfo.processName
        let mainMenu = NSMenu()

        // アプリケーションメニュー
        let appMenu = NSMenu(title: appName)
        appMenu.addItem(withTitle: "\(appName)について",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "\(appName)を隠す",
                        action: #selector(NSApplication.hide(_:)),
                        keyEquivalent: "h")
        appMenu.addItem(withTitle: "ほかを隠す",
                        action: #selector(NSApplication.hideOtherApplications(_:)),
                        keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "すべてを表示",
                        action: #selector(NSApplication.unhideAllApplications(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "\(appName)を終了",
                        action: #selector(NSApplication.terminate(_:)),
                        keyEquivalent: "q")
        addSubmenu(appMenu, to: mainMenu)

        // ファイル
        let fileMenu = NSMenu(title: "ファイル")
        fileMenu.addItem(withTitle: "開く…",
                         action: #selector(AppDelegate.openDocument(_:)),
                         keyEquivalent: "o")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "閉じる",
                         action: #selector(NSWindow.performClose(_:)),
                         keyEquivalent: "w")
        fileMenu.addItem(withTitle: "名前を付けて保存…",
                         action: #selector(PlayerWindowController.saveDocumentAs(_:)),
                         keyEquivalent: "s")
            .keyEquivalentModifierMask = [.command, .shift]
        addSubmenu(fileMenu, to: mainMenu)

        // 編集
        let editMenu = NSMenu(title: "編集")
        editMenu.addItem(withTitle: "トリム…",
                         action: #selector(PlayerWindowController.trimMovie(_:)),
                         keyEquivalent: "t")
        addSubmenu(editMenu, to: mainMenu)

        // ウインドウ
        let windowMenu = NSMenu(title: "ウインドウ")
        windowMenu.addItem(withTitle: "しまう",
                           action: #selector(NSWindow.performMiniaturize(_:)),
                           keyEquivalent: "m")
        windowMenu.addItem(withTitle: "拡大/縮小",
                           action: #selector(NSWindow.performZoom(_:)),
                           keyEquivalent: "")
        windowMenu.addItem(withTitle: "フルスクリーンにする",
                           action: #selector(NSWindow.toggleFullScreen(_:)),
                           keyEquivalent: "f")
            .keyEquivalentModifierMask = [.command, .control]
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "すべてを手前に移動",
                           action: #selector(NSApplication.arrangeInFront(_:)),
                           keyEquivalent: "")
        addSubmenu(windowMenu, to: mainMenu)
        NSApp.windowsMenu = windowMenu

        return mainMenu
    }

    private static func addSubmenu(_ submenu: NSMenu, to menu: NSMenu) {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        menu.addItem(item)
    }
}
