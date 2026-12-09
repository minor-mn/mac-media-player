import AppKit
import AVFoundation
import AVKit
import UniformTypeIdentifiers

enum PlayerError: LocalizedError {
    case notPlayable
    case exportUnavailable

    var errorDescription: String? {
        switch self {
        case .notPlayable: "このファイルは再生できません。"
        case .exportUnavailable: "このムービーは書き出せません。"
        }
    }
}

/// 1 ファイル = 1 ウインドウ
@MainActor
final class PlayerWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private(set) var fileURL: URL
    var onClose: ((PlayerWindowController) -> Void)?

    private var asset: AVAsset?
    private var duration: CMTime = .zero
    private let player = AVPlayer()
    private let playerView = AVPlayerView()
    private let interactionView = InteractionView()
    private let controlPanel = ControlPanelView()

    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var hideTimer: Timer?

    private var isRepeatOn = false
    private var isTrimming = false
    private var isExporting = false
    private var wasPlayingBeforeScrub = false
    private var controlsVisible = true

    private static var cascadePoint: NSPoint?
    private static let volumeDefaultsKey = "playerVolume"

    private var isPlaying: Bool { player.rate != 0 }
    private var isFullScreen: Bool { window?.styleMask.contains(.fullScreen) ?? false }

    init(url: URL) {
        fileURL = url
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.isReleasedWhenClosed = false
        super.init(window: window)

        window.delegate = self
        buildViews(in: window)
        bindControls()
        updateWindowTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Setup

    private func buildViews(in window: NSWindow) {
        let container = NSView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = container

        playerView.player = player
        playerView.controlsStyle = .none
        playerView.videoGravity = .resizeAspect
        playerView.showsFullScreenToggleButton = false
        playerView.allowsVideoFrameAnalysis = false

        for view in [playerView, interactionView, controlPanel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }

        let panelWidth = controlPanel.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.9)
        panelWidth.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            playerView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            playerView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            playerView.topAnchor.constraint(equalTo: container.topAnchor),
            playerView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            interactionView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            interactionView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            interactionView.topAnchor.constraint(equalTo: container.topAnchor),
            interactionView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            controlPanel.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            controlPanel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16),
            panelWidth,
        ])

        window.initialFirstResponder = interactionView
    }

    private func bindControls() {
        let savedVolume: Float = UserDefaults.standard.object(forKey: Self.volumeDefaultsKey) != nil
            ? min(max(UserDefaults.standard.float(forKey: Self.volumeDefaultsKey), 0), 1)
            : 1.0
        player.volume = savedVolume
        controlPanel.setVolume(savedVolume)

        controlPanel.onScrubBegan = { [weak self] in self?.scrubBegan() }
        controlPanel.onScrub = { [weak self] seconds in self?.scrub(to: seconds) }
        controlPanel.onScrubEnded = { [weak self] in self?.scrubEnded() }
        controlPanel.onVolumeChanged = { [weak self] volume in
            self?.player.volume = volume
            UserDefaults.standard.set(volume, forKey: Self.volumeDefaultsKey)
        }
        controlPanel.onRepeatChanged = { [weak self] on in self?.isRepeatOn = on }

        interactionView.onSingleClick = { [weak self] in self?.togglePlay() }
        interactionView.onDoubleClick = { [weak self] in self?.window?.toggleFullScreen(nil) }
        interactionView.onMouseActivity = { [weak self] in self?.showControls() }
        interactionView.onMouseExited = { [weak self] in self?.setControlsVisible(false) }
        interactionView.onKeyDown = { [weak self] event in self?.handleKey(event) ?? false }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.timeDidChange(time) }
        }
    }

    private func updateWindowTitle() {
        window?.title = fileURL.lastPathComponent
        window?.representedURL = fileURL
    }

    // MARK: - Loading

    func loadAndShow() async throws {
        let asset = AVURLAsset(url: fileURL)
        guard try await asset.load(.isPlayable) else { throw PlayerError.notPlayable }
        let videoSize = try await Self.presentationSize(of: asset)
        try await install(asset: asset, at: .zero)

        sizeWindow(for: videoSize)
        showWindow(nil)
        player.play()
        showControls()
    }

    /// 再生対象を差し替える(読み込み・トリム後・保存後に使う)
    private func install(asset: AVAsset, at time: CMTime) async throws {
        let duration = try await asset.load(.duration)
        let item = AVPlayerItem(asset: asset)

        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.playbackDidReachEnd() }
        }

        self.asset = asset
        self.duration = duration
        player.replaceCurrentItem(with: item)
        if time > .zero {
            await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        controlPanel.update(current: time.seconds, duration: duration.seconds)
    }

    private static func presentationSize(of asset: AVAsset) async throws -> CGSize? {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return nil }
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let rect = CGRect(origin: .zero, size: size).applying(transform)
        guard rect.width > 0, rect.height > 0 else { return nil }
        return CGSize(width: abs(rect.width), height: abs(rect.height))
    }

    private func sizeWindow(for videoSize: CGSize?) {
        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        var size = videoSize ?? CGSize(width: 640, height: 360)
        let scale = min(1, visible.width * 0.8 / size.width, visible.height * 0.8 / size.height)
        size = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))

        window.setContentSize(size)
        if videoSize != nil {
            window.contentAspectRatio = size
            let minWidth: CGFloat = 400
            window.contentMinSize = NSSize(width: minWidth, height: floor(minWidth * size.height / size.width))
        } else {
            window.contentMinSize = NSSize(width: 400, height: 200)
        }

        if let point = Self.cascadePoint, NSApp.windows.contains(where: { $0 !== window && $0.isVisible }) {
            Self.cascadePoint = window.cascadeTopLeft(from: point)
        } else {
            window.center()
            Self.cascadePoint = window.cascadeTopLeft(from: .zero)
        }
    }

    // MARK: - Playback

    private func togglePlay() {
        guard !isTrimming else { return }
        if isPlaying {
            player.pause()
            showControls()
        } else {
            // 最後まで再生し終わっていたら頭から
            if player.currentTime() >= duration - CMTime(value: 1, timescale: 30) {
                Task {
                    let finished = await player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                    guard finished, !isTrimming else { return }
                    player.play()
                    showControls()
                }
                return
            }
            player.play()
            showControls()
        }
    }

    private func step(by count: Int) {
        player.pause()
        player.currentItem?.step(byCount: count)
        showControls()
    }

    private func playbackDidReachEnd() {
        if isRepeatOn {
            Task {
                let finished = await player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                guard finished, isRepeatOn, !isTrimming else { return }
                player.play()
            }
        } else {
            showControls()
        }
    }

    private func timeDidChange(_ time: CMTime) {
        guard !controlPanel.isScrubbing else { return }
        controlPanel.update(current: time.seconds, duration: duration.seconds)
    }

    private func scrubBegan() {
        wasPlayingBeforeScrub = isPlaying
        player.pause()
        hideTimer?.invalidate()
    }

    private func scrub(to seconds: Double) {
        player.seek(
            to: CMTime(seconds: seconds, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    private func scrubEnded() {
        if wasPlayingBeforeScrub { player.play() }
        showControls()
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.function, .numericPad])
        guard modifiers.isEmpty else { return false }

        switch event.keyCode {
        case 49: togglePlay()           // space
        case 123: step(by: -1)          // ←
        case 124: step(by: 1)           // →
        case 53 where isFullScreen:     // esc
            window?.toggleFullScreen(nil)
        default:
            return false
        }
        return true
    }

    // MARK: - Controls visibility

    private var titlebarView: NSView? {
        window?.standardWindowButton(.closeButton)?.superview
    }

    private func showControls() {
        setControlsVisible(true)
        scheduleHide()
    }

    private func scheduleHide() {
        hideTimer?.invalidate()
        guard isPlaying, !isTrimming else { return }
        hideTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideIfIdle() }
        }
    }

    private func hideIfIdle() {
        guard isPlaying, !isTrimming else { return }
        if isMouseOverPanel {
            scheduleHide()
        } else {
            setControlsVisible(false)
        }
    }

    private var isMouseOverPanel: Bool {
        guard let window else { return false }
        let point = controlPanel.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        return controlPanel.bounds.contains(point)
    }

    private func setControlsVisible(_ visible: Bool) {
        guard !isTrimming, visible != controlsVisible else { return }
        controlsVisible = visible
        if !visible { hideTimer?.invalidate() }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            controlPanel.animator().alphaValue = visible ? 1 : 0
            if !isFullScreen {
                titlebarView?.animator().alphaValue = visible ? 1 : 0
            }
        }
        if !visible, isFullScreen {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    // MARK: - Trim (編集 > トリム…)

    @objc func trimMovie(_ sender: Any?) {
        guard let window, asset != nil, !isTrimming, !isExporting else { return }

        // トリム UI は AVPlayerView 標準のものを使う。表示中だけ標準コントロールに切り替える
        playerView.controlsStyle = .inline
        guard playerView.canBeginTrimming else {
            playerView.controlsStyle = .none
            NSSound.beep()
            return
        }

        hideTimer?.invalidate()
        player.pause()
        setControlsVisible(true)
        isTrimming = true
        controlPanel.isHidden = true
        interactionView.isHidden = true
        titlebarView?.alphaValue = 1
        window.makeFirstResponder(playerView)

        Task {
            let result = await playerView.beginTrimming()
            await finishTrimming(result)
        }
    }

    private func finishTrimming(_ result: AVPlayerViewTrimResult) async {
        let item = player.currentItem
        let start = item?.reversePlaybackEndTime ?? .invalid
        let end = item?.forwardPlaybackEndTime ?? .invalid
        item?.reversePlaybackEndTime = .invalid
        item?.forwardPlaybackEndTime = .invalid

        playerView.controlsStyle = .none
        controlPanel.isHidden = false
        interactionView.isHidden = false
        isTrimming = false
        window?.makeFirstResponder(interactionView)
        defer { showControls() }

        guard result == .okButton, let asset else { return }
        let range = CMTimeRange(
            start: start.isValid ? start : .zero,
            end: end.isValid ? end : duration
        )
        guard range.duration > .zero, range != CMTimeRange(start: .zero, duration: duration) else { return }

        do {
            let trimmed = try await Self.makeComposition(from: asset, range: range)
            try await install(asset: trimmed, at: .zero)
        } catch {
            presentErrorSheet(error)
        }
    }

    /// 指定範囲だけを切り出したコンポジションを作る(映像・音声トラックのみ)
    private static func makeComposition(from asset: AVAsset, range: CMTimeRange) async throws -> AVComposition {
        let composition = AVMutableComposition()
        for track in try await asset.load(.tracks) where track.mediaType == .video || track.mediaType == .audio {
            let (trackRange, transform, language) = try await track.load(.timeRange, .preferredTransform, .languageCode)
            let source = trackRange.intersection(range)
            guard source.duration > .zero,
                  let destination = composition.addMutableTrack(
                      withMediaType: track.mediaType,
                      preferredTrackID: kCMPersistentTrackID_Invalid
                  )
            else { continue }
            try destination.insertTimeRange(source, of: track, at: source.start - range.start)
            destination.preferredTransform = transform
            destination.languageCode = language
        }
        return composition.copy() as! AVComposition
    }

    // MARK: - Save As (ファイル > 名前を付けて保存…)

    @objc(saveDocumentAs:) func saveDocumentAs(_ sender: Any?) {
        guard let window, let asset, !isTrimming, !isExporting else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.nameFieldStringValue = fileURL.deletingPathExtension().lastPathComponent + ".mp4"

        Task {
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
            await export(asset, to: url)
        }
    }

    private func export(_ asset: AVAsset, to destination: URL) async {
        guard let window else { return }
        isExporting = true
        let sheet = Self.makeProgressSheet(message: "“\(destination.lastPathComponent)” を書き出し中…")
        window.beginSheet(sheet, completionHandler: nil)

        let resumeTime = player.currentTime()
        let wasPlaying = isPlaying
        var failure: Error?
        do {
            try await Self.write(asset, to: destination)
            // 保存後はこのウインドウが保存先ファイルを表す
            fileURL = destination
            updateWindowTitle()
            try await install(asset: AVURLAsset(url: destination), at: resumeTime)
            if wasPlaying { player.play() }
        } catch {
            failure = error
        }

        window.endSheet(sheet)
        isExporting = false
        if let failure { presentErrorSheet(failure) }
    }

    /// 再エンコードせずに MP4 として書き出す。上書き(元ファイル自身を含む)にも対応するため一時ファイル経由で置き換える
    private static func write(_ asset: AVAsset, to destination: URL) async throws {
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw PlayerError.exportUnavailable
        }
        let fileManager = FileManager.default
        let tempDirectory = try fileManager.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: destination,
            create: true
        )
        defer { try? fileManager.removeItem(at: tempDirectory) }

        let tempURL = tempDirectory.appendingPathComponent(destination.lastPathComponent)
        try await session.export(to: tempURL, as: .mp4)

        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: tempURL)
        } else {
            try fileManager.moveItem(at: tempURL, to: destination)
        }
    }

    private static func makeProgressSheet(message: String) -> NSWindow {
        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 90),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let label = NSTextField(labelWithString: message)
        label.lineBreakMode = .byTruncatingMiddle
        let indicator = NSProgressIndicator()
        indicator.style = .bar
        indicator.isIndeterminate = true
        indicator.startAnimation(nil)

        let stack = NSStackView(views: [label, indicator])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        indicator.widthAnchor.constraint(equalToConstant: 280).isActive = true
        label.widthAnchor.constraint(lessThanOrEqualToConstant: 280).isActive = true
        sheet.contentView = stack
        return sheet
    }

    private func presentErrorSheet(_ error: Error) {
        let alert = NSAlert(error: error)
        if let window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    // MARK: - NSMenuItemValidation

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(trimMovie(_:)), #selector(saveDocumentAs(_:)):
            return asset != nil && !isTrimming && !isExporting
        default:
            return true
        }
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        !isExporting
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        titlebarView?.alphaValue = controlsVisible ? 1 : 0
    }

    func windowWillClose(_ notification: Notification) {
        hideTimer?.invalidate()
        player.pause()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        player.replaceCurrentItem(with: nil)
        onClose?(self)
    }
}
