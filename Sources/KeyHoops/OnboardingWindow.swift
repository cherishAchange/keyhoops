import AppKit

/// Clean, native macOS onboarding card shown automatically when Input Monitoring permission
/// is not yet granted, so new users know how to enable global keystroke shooting in 1 click.
final class OnboardingWindowController: NSWindowController {
    var onOpenSettings: (() -> Void)?
    var onTestShot: (() -> Void)?

    init() {
        let size = NSSize(width: 410, height: 270)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "KeyHoops"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.center()
        window.isReleasedWhenClosed = false

        super.init(window: window)
        setupUI(in: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI(in window: NSWindow) {
        let visualEffect = NSVisualEffectView(frame: window.contentView!.bounds)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.autoresizingMask = [.width, .height]
        window.contentView = visualEffect

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        visualEffect.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: visualEffect.topAnchor, constant: 32),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: visualEffect.bottomAnchor, constant: -22)
        ])

        let iconLabel = NSTextField(labelWithString: "🏀")
        iconLabel.font = NSFont.systemFont(ofSize: 40)
        stack.addArrangedSubview(iconLabel)

        let titleLabel = NSTextField(labelWithString: "开启「输入监控」权限，敲键盘就能投篮")
        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.alignment = .center
        stack.addArrangedSubview(titleLabel)

        let descLabel = NSTextField(wrappingLabelWithString:
            "KeyHoops 需要 macOS「输入监控」权限才能在你打字时触发投篮动画。\n" +
            "🔒 隐私承诺：仅统计按键次数，不读取、不记录、不上传任何输入内容。\n" +
            "勾选后如未立即生效，可在顶部菜单栏点「重启 KeyHoops」。"
        )
        descLabel.font = NSFont.systemFont(ofSize: 12.5)
        descLabel.textColor = .secondaryLabelColor
        descLabel.alignment = .center
        descLabel.maximumNumberOfLines = 4
        stack.addArrangedSubview(descLabel)

        let btnRow = NSStackView()
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        btnRow.translatesAutoresizingMaskIntoConstraints = false

        let laterBtn = NSButton(title: "先投一球试看", target: self, action: #selector(handleTestShot))
        laterBtn.bezelStyle = .rounded

        let openBtn = NSButton(title: "前往系统设置开启", target: self, action: #selector(handleOpenSettings))
        openBtn.bezelStyle = .rounded
        openBtn.keyEquivalent = "\r"

        btnRow.addArrangedSubview(laterBtn)
        btnRow.addArrangedSubview(openBtn)
        stack.addArrangedSubview(btnRow)
        stack.setCustomSpacing(18, after: descLabel)
    }

    func showCentered() {
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleTestShot() {
        onTestShot?()
    }
}
