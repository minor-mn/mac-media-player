import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controllers: [PlayerWindowController] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate()
    }

    /// AppKit の判定は開くパネルやアラートも「最後のウインドウ」に数えてしまうので使わない。
    /// 代わりにプレイヤーウインドウが 0 になったら自分で終了する(常駐しない)
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// Finder からのダブルクリックやドックへのドロップ
    func application(_ application: NSApplication, open urls: [URL]) {
        open(urls)
    }

    /// ファイル指定なしで起動されたときは QuickTime と同じく「開く」パネルを出す
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        presentOpenPanel()
        return true
    }

    @objc func openDocument(_ sender: Any?) {
        presentOpenPanel()
    }

    // MARK: - Opening

    private func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        Task {
            let response = await panel.begin()
            if response == .OK {
                open(panel.urls)
            } else {
                terminateIfNoWindows()
            }
        }
    }

    private func open(_ urls: [URL]) {
        for url in urls {
            guard Self.isMP4(url) else {
                showAlert(message: "\(url.lastPathComponent) は開けません", info: "対応しているのは MP4 ファイルのみです。")
                continue
            }
            if let existing = controllers.first(where: { $0.fileURL.standardizedFileURL == url.standardizedFileURL }) {
                existing.showWindow(nil)
                continue
            }

            let controller = PlayerWindowController(url: url)
            controller.onClose = { [weak self] closed in
                guard let self else { return }
                controllers.removeAll { $0 === closed }
                // windowWillClose の最中なので、閉じ終わってから判定する
                Task { self.terminateIfNoWindows() }
            }
            controllers.append(controller)

            Task {
                do {
                    try await controller.loadAndShow()
                } catch {
                    controllers.removeAll { $0 === controller }
                    showAlert(message: "\(url.lastPathComponent) を開けませんでした", info: error.localizedDescription)
                }
                terminateIfNoWindows()
            }
        }
        terminateIfNoWindows()
    }

    private func terminateIfNoWindows() {
        if controllers.isEmpty {
            NSApp.terminate(nil)
        }
    }

    private func showAlert(message: String, info: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = info
        alert.runModal()
    }

    private static func isMP4(_ url: URL) -> Bool {
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)
            ?? UTType(filenameExtension: url.pathExtension)
        return type?.conforms(to: .mpeg4Movie) ?? false
    }
}
