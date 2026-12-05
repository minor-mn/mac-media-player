import AppKit

/// 再生位置バー・音量バー・リピート切り替えだけを持つ、動画上に浮かぶパネル
@MainActor
final class ControlPanelView: NSVisualEffectView {
    var onScrubBegan: (() -> Void)?
    var onScrub: ((Double) -> Void)?
    var onScrubEnded: (() -> Void)?
    var onVolumeChanged: ((Float) -> Void)?
    var onRepeatChanged: ((Bool) -> Void)?

    private let positionSlider = TrackingSlider()
    private let elapsedLabel = ControlPanelView.makeTimeLabel(alignment: .right)
    private let remainingLabel = ControlPanelView.makeTimeLabel(alignment: .left)
    private let volumeSlider = NSSlider()
    private let repeatButton = NSButton()
    private var duration: Double = 0

    var isScrubbing: Bool { positionSlider.isUserScrubbing }

    init() {
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .withinWindow
        state = .active
        appearance = NSAppearance(named: .darkAqua)
        maskImage = Self.roundedMask(radius: 12)

        positionSlider.minValue = 0
        positionSlider.maxValue = 1
        positionSlider.doubleValue = 0
        positionSlider.isContinuous = true
        positionSlider.controlSize = .small
        positionSlider.refusesFirstResponder = true
        positionSlider.target = self
        positionSlider.action = #selector(positionChanged(_:))
        positionSlider.onTrackingBegan = { [weak self] in self?.onScrubBegan?() }
        positionSlider.onTrackingEnded = { [weak self] in self?.onScrubEnded?() }
        positionSlider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        positionSlider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        positionSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true

        volumeSlider.minValue = 0
        volumeSlider.maxValue = 1
        volumeSlider.doubleValue = 1
        volumeSlider.isContinuous = true
        volumeSlider.controlSize = .small
        volumeSlider.refusesFirstResponder = true
        volumeSlider.target = self
        volumeSlider.action = #selector(volumeChanged(_:))
        volumeSlider.widthAnchor.constraint(equalToConstant: 100).isActive = true

        repeatButton.image = NSImage(systemSymbolName: "repeat", accessibilityDescription: "リピート")
        repeatButton.imagePosition = .imageOnly
        repeatButton.isBordered = false
        repeatButton.setButtonType(.pushOnPushOff)
        repeatButton.state = .off
        repeatButton.refusesFirstResponder = true
        repeatButton.toolTip = "リピート"
        repeatButton.target = self
        repeatButton.action = #selector(repeatToggled(_:))
        updateRepeatAppearance()

        let speakerLow = Self.makeSymbol("speaker.fill")
        let speakerHigh = Self.makeSymbol("speaker.wave.3.fill")

        let positionRow = NSStackView(views: [elapsedLabel, positionSlider, remainingLabel])
        positionRow.orientation = .horizontal
        positionRow.alignment = .centerY
        positionRow.spacing = 6

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        spacer.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let bottomRow = NSStackView(views: [spacer, speakerLow, volumeSlider, speakerHigh, repeatButton])
        bottomRow.orientation = .horizontal
        bottomRow.alignment = .centerY
        bottomRow.spacing = 6
        bottomRow.setCustomSpacing(14, after: speakerHigh)

        let stack = NSStackView(views: [positionRow, bottomRow])
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        update(current: 0, duration: 0)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setVolume(_ volume: Float) {
        volumeSlider.floatValue = min(max(volume, 0), 1)
    }

    func update(current: Double, duration: Double) {
        let duration = duration.isFinite ? max(duration, 0) : 0
        let current = current.isFinite ? min(max(current, 0), duration) : 0
        self.duration = duration
        positionSlider.maxValue = max(duration, 0.001)
        if !positionSlider.isUserScrubbing {
            positionSlider.doubleValue = current
        }
        updateLabels(current: current)
    }

    private func updateLabels(current: Double) {
        elapsedLabel.stringValue = Self.format(current)
        remainingLabel.stringValue = "-" + Self.format(max(duration - current, 0))
    }

    // MARK: - Actions

    @objc private func positionChanged(_ sender: NSSlider) {
        updateLabels(current: sender.doubleValue)
        onScrub?(sender.doubleValue)
    }

    @objc private func volumeChanged(_ sender: NSSlider) {
        onVolumeChanged?(sender.floatValue)
    }

    @objc private func repeatToggled(_ sender: NSButton) {
        updateRepeatAppearance()
        onRepeatChanged?(sender.state == .on)
    }

    private func updateRepeatAppearance() {
        repeatButton.contentTintColor = repeatButton.state == .on
            ? .controlAccentColor
            : NSColor.white.withAlphaComponent(0.55)
    }

    // MARK: - Helpers

    private static func makeTimeLabel(alignment: NSTextAlignment) -> NSTextField {
        let label = NSTextField(labelWithString: "0:00")
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        label.textColor = .white
        label.alignment = alignment
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private static func makeSymbol(_ name: String) -> NSImageView {
        let view = NSImageView(image: NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage())
        view.symbolConfiguration = .init(pointSize: 10, weight: .regular)
        view.contentTintColor = NSColor.white.withAlphaComponent(0.8)
        return view
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}

/// ドラッグ開始・終了を通知するスライダー(ドラッグ中は再生を止めるために使う)
@MainActor
final class TrackingSlider: NSSlider {
    var onTrackingBegan: (() -> Void)?
    var onTrackingEnded: (() -> Void)?
    private(set) var isUserScrubbing = false

    override func mouseDown(with event: NSEvent) {
        isUserScrubbing = true
        onTrackingBegan?()
        super.mouseDown(with: event) // マウスアップまでここで追跡ループが回る
        isUserScrubbing = false
        onTrackingEnded?()
    }
}
