import AppKit

/// 動画の上に重ねる透明なビュー。クリック・ダブルクリック・ドラッグ移動・キー操作・マウス移動を拾う
@MainActor
final class InteractionView: NSView {
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onMouseActivity: (() -> Void)?
    var onMouseExited: (() -> Void)?
    var onKeyDown: ((NSEvent) -> Bool)?

    private var pendingClick: Task<Void, Never>?

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { onMouseActivity?() }
    override func mouseMoved(with event: NSEvent) { onMouseActivity?() }
    override func mouseExited(with event: NSEvent) { onMouseExited?() }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)

        if event.clickCount >= 2 {
            pendingClick?.cancel()
            pendingClick = nil
            if event.clickCount == 2 { onDoubleClick?() }
            return
        }

        // ドラッグならウインドウ移動、そのまま離せばクリック
        guard let window else { return }
        let start = event.locationInWindow
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp { break }
            let p = next.locationInWindow
            if hypot(p.x - start.x, p.y - start.y) > 3 {
                window.performDrag(with: event)
                return
            }
        }

        // ダブルクリックと区別するため、少し待ってからシングルクリックとして扱う
        pendingClick?.cancel()
        pendingClick = Task { [weak self] in
            try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
            guard !Task.isCancelled else { return }
            self?.onSingleClick?()
        }
    }

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) != true {
            super.keyDown(with: event)
        }
    }
}
