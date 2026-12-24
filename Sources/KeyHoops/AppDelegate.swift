import AppKit
import CoreGraphics
import QuartzCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let shooterSize = CGSize(width: 132, height: 156)
    private let hoopSize = CGSize(width: 212, height: 252)

    private var shooterWindow: FloatingWidgetWindow!
    private var shooterView: ShooterView!

    private var hoopWindow: FloatingWidgetWindow!
    private var hoopView: HoopView!

    private let overlayManager = OverlayManager()
    private let physics = PhysicsEngine()
    private let keyMonitor = KeyMonitor()

    private var statusItem: NSStatusItem!
    private var scoreMenuItem: NSMenuItem!
    private var modeMenuItem: NSMenuItem!
    private var permissionMenuItem: NSMenuItem!
    private var lockMenuItem: NSMenuItem!
    private var soundMenuItem: NSMenuItem!
    private var launchAtLoginMenuItem: NSMenuItem!
    private var onboardingController: OnboardingWindowController?

    private var isShootingEnabled: Bool = true
    private var lastAnimTimestamp: CFTimeInterval = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupWindows()
        setupOverlayAndPhysics()
        setupMenuBar()
        setupKeyMonitor()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Fire one cheerful welcome shot on launch so the user immediately sees the arc!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            self?.shootBall()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        keyMonitor.stop()
        physics.stop()
    }

    // MARK: - Window Setup & Multi-Monitor Placement

    private func setupWindows() {
        let defaultShooterOrigin = computeDefaultShooterOrigin()
        let defaultHoopOrigin = computeDefaultHoopOrigin()

        let shooterOrigin = validatedOrigin(AppSettings.shared.shooterOrigin, size: shooterSize) ?? defaultShooterOrigin
        let hoopOrigin = validatedOrigin(AppSettings.shared.hoopOrigin, size: hoopSize) ?? defaultHoopOrigin

        shooterWindow = FloatingWidgetWindow(size: shooterSize, origin: shooterOrigin)
        shooterView = ShooterView(frame: NSRect(origin: .zero, size: shooterSize))
        shooterWindow.contentView = shooterView
        shooterWindow.onMoved = { [weak self] origin in
            AppSettings.shared.shooterOrigin = origin
            self?.updateShooterFacing()
        }

        hoopWindow = FloatingWidgetWindow(size: hoopSize, origin: hoopOrigin)
        hoopView = HoopView(frame: NSRect(origin: .zero, size: hoopSize))
        hoopView.score = AppSettings.shared.score
        hoopView.windowOriginProvider = { [weak self] in
            self?.hoopWindow.frame.origin ?? .zero
        }
        hoopWindow.contentView = hoopView
        hoopWindow.onMoved = { [weak self] origin in
            AppSettings.shared.hoopOrigin = origin
            self?.updateShooterFacing()
        }

        let locked = AppSettings.shared.isLocked
        shooterWindow.setLocked(locked)
        hoopWindow.setLocked(locked)
        shooterView.isLocked = locked
        hoopView.isLocked = locked

        shooterWindow.orderFrontRegardless()
        hoopWindow.orderFrontRegardless()
        updateShooterFacing()
    }

    private func setupOverlayAndPhysics() {
        overlayManager.rebuildForScreens()

        physics.onScore = { [weak self] ball in
            guard let self = self else { return }
            let newScore = AppSettings.shared.score + 1
            AppSettings.shared.score = newScore
            self.hoopView.score = newScore
            self.hoopView.triggerSwish(incomingVx: ball.velocity.x)
            self.updateScoreUI()
            SoundManager.shared.playSwish()
        }

        physics.onFrame = { [weak self] in
            guard let self = self else { return }
            let now = CACurrentMediaTime()
            let dt = min(max(CGFloat(now - self.lastAnimTimestamp), 1.0 / 240.0), 1.0 / 24.0)
            self.lastAnimTimestamp = now

            self.shooterView.stepAnimation(dt: dt)
            self.hoopView.swishingBalls = self.physics.balls
            self.hoopView.stepAnimation(dt: dt)
            self.overlayManager.render(balls: self.physics.balls)
        }

        physics.start()
    }

    private func setupKeyMonitor() {
        keyMonitor.onKeyDown = { [weak self] in
            guard let self = self, self.isShootingEnabled else { return }
            self.shootBall()
        }
        keyMonitor.onStopShooting = { [weak self] in
            self?.setShootingEnabled(false)
        }
        keyMonitor.onStartShooting = { [weak self] in
            self?.setShootingEnabled(true)
        }
        keyMonitor.onStatusChanged = { [weak self] listening in
            self?.updatePermissionMenuItem(isListening: listening)
            if listening {
                self?.onboardingController?.close()
                self?.onboardingController = nil
            }
        }
        keyMonitor.start()
        updatePermissionMenuItem(isListening: keyMonitor.isListening)

        // Show friendly first-launch onboarding card if Input Monitoring isn't granted yet
        if !keyMonitor.isListening {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                guard let self = self, !self.keyMonitor.isListening else { return }
                self.showOnboarding()
            }
        }
    }

    private func showOnboarding() {
        if onboardingController == nil {
            let controller = OnboardingWindowController()
            controller.onOpenSettings = { [weak self] in
                self?.keyMonitor.requestPermissionAndOpenSettings()
            }
            controller.onTestShot = { [weak self] in
                self?.shootBall()
            }
            onboardingController = controller
        }
        onboardingController?.showCentered()
    }

    private func setShootingEnabled(_ enabled: Bool) {
        isShootingEnabled = enabled
        shooterView.isTraining = !enabled
        updateModeUI()
    }

    // MARK: - Shooting Action

    func shootBall() {
        updateShooterFacing()
        shooterView.triggerShot()

        let launchLocal = shooterView.localLaunchPoint
        let launchGlobal = CGPoint(
            x: shooterWindow.frame.origin.x + launchLocal.x,
            y: shooterWindow.frame.origin.y + launchLocal.y
        )

        let rimLocal = hoopView.localRimCenter
        let rimGlobal = CGPoint(
            x: hoopWindow.frame.origin.x + rimLocal.x,
            y: hoopWindow.frame.origin.y + rimLocal.y
        )

        physics.spawnBall(from: launchGlobal, to: rimGlobal)
    }

    private func updateShooterFacing() {
        let shooterMidX = shooterWindow.frame.midX
        let hoopMidX = hoopWindow.frame.midX
        shooterView.facingLeft = hoopMidX < shooterMidX
    }

    // MARK: - Screen Helpers & Hot-Plug

    @objc private func screensDidChange() {
        overlayManager.rebuildForScreens()

        if validatedOrigin(shooterWindow.frame.origin, size: shooterSize) == nil {
            shooterWindow.setFrameOrigin(computeDefaultShooterOrigin())
        }
        if validatedOrigin(hoopWindow.frame.origin, size: hoopSize) == nil {
            hoopWindow.setFrameOrigin(computeDefaultHoopOrigin())
        }
        updateShooterFacing()
    }

    private func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                return false
            }
            return CGDisplayIsBuiltin(num) != 0
        }
    }

    private func externalScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                return false
            }
            return CGDisplayIsBuiltin(num) == 0
        }
    }

    private func computeDefaultShooterOrigin() -> CGPoint {
        let screen = builtInScreen() ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        return CGPoint(
            x: vf.minX + vf.width * 0.14,
            y: vf.minY + 18
        )
    }

    private func computeDefaultHoopOrigin() -> CGPoint {
        let screen = externalScreen() ?? NSScreen.main ?? NSScreen.screens[0]
        let vf = screen.visibleFrame
        return CGPoint(
            x: vf.maxX - hoopSize.width - 42,
            y: vf.maxY - hoopSize.height - 46
        )
    }

    private func validatedOrigin(_ origin: CGPoint?, size: CGSize) -> CGPoint? {
        guard let origin = origin else { return nil }
        let rect = CGRect(origin: origin, size: size)
        let isVisible = NSScreen.screens.contains { screen in
            let intersection = screen.frame.intersection(rect)
            return intersection.width >= 40 && intersection.height >= 40
        }
        return isVisible ? origin : nil
    }

    // MARK: - Menu Bar UI

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let img = NSImage(systemSymbolName: "basketball.fill", accessibilityDescription: "KeyHoops") {
                img.isTemplate = true
                button.image = img
                button.imagePosition = .imageLeading
            } else {
                button.title = "🏀"
            }
        }

        let menu = NSMenu()

        scoreMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        scoreMenuItem.isEnabled = false
        menu.addItem(scoreMenuItem)

        modeMenuItem = NSMenuItem(title: "", action: #selector(toggleShootingMode), keyEquivalent: "")
        modeMenuItem.target = self
        menu.addItem(modeMenuItem)

        permissionMenuItem = NSMenuItem(title: "", action: #selector(requestKeyPermission), keyEquivalent: "")
        permissionMenuItem.target = self
        menu.addItem(permissionMenuItem)

        menu.addItem(.separator())

        let testShotItem = NSMenuItem(title: "投一球测试", action: #selector(handleTestShot), keyEquivalent: "t")
        testShotItem.target = self
        menu.addItem(testShotItem)

        let burstItem = NSMenuItem(title: "5 连发测试", action: #selector(handleBurstShot), keyEquivalent: "b")
        burstItem.target = self
        menu.addItem(burstItem)

        menu.addItem(.separator())

        lockMenuItem = NSMenuItem(title: "锁定位置（鼠标穿透）", action: #selector(toggleLock), keyEquivalent: "l")
        lockMenuItem.target = self
        lockMenuItem.state = AppSettings.shared.isLocked ? .on : .off
        menu.addItem(lockMenuItem)

        soundMenuItem = NSMenuItem(title: "进筐刷网音效", action: #selector(toggleSound), keyEquivalent: "m")
        soundMenuItem.target = self
        soundMenuItem.state = AppSettings.shared.soundEnabled ? .on : .off
        menu.addItem(soundMenuItem)

        launchAtLoginMenuItem = NSMenuItem(title: "开机自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginMenuItem.target = self
        launchAtLoginMenuItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(launchAtLoginMenuItem)

        menu.addItem(.separator())

        let resetPosItem = NSMenuItem(title: "恢复默认双屏位置", action: #selector(resetPositions), keyEquivalent: "")
        resetPosItem.target = self
        menu.addItem(resetPosItem)

        let resetScoreItem = NSMenuItem(title: "清零计数", action: #selector(resetScore), keyEquivalent: "")
        resetScoreItem.target = self
        menu.addItem(resetScoreItem)

        menu.addItem(.separator())

        let relaunchItem = NSMenuItem(title: "重启 KeyHoops", action: #selector(relaunchApp), keyEquivalent: "r")
        relaunchItem.target = self
        menu.addItem(relaunchItem)

        let quitItem = NSMenuItem(title: "退出 KeyHoops", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateScoreUI()
        updateModeUI()
    }

    private func updateModeUI() {
        if isShootingEnabled {
            modeMenuItem?.title = "🏀 投篮模式中（⌃⇧E 停止并原地训练）"
        } else {
            modeMenuItem?.title = "🏋️ 原地训练中（⌃⇧S 开启投篮）"
        }
    }

    @objc private func toggleShootingMode() {
        setShootingEnabled(!isShootingEnabled)
    }

    private func updateScoreUI() {
        let score = AppSettings.shared.score
        scoreMenuItem?.title = "累计进球：\(score)"
        if let button = statusItem?.button {
            button.title = " \(score)"
        }
    }

    private func updatePermissionMenuItem(isListening: Bool) {
        if isListening {
            permissionMenuItem?.title = "✓ 全局键盘监听已开启"
            permissionMenuItem?.action = nil
        } else {
            permissionMenuItem?.title = "⚠️ 需要开启「输入监控」权限（点击前往授权）"
            permissionMenuItem?.action = #selector(requestKeyPermission)
        }
    }

    // MARK: - Menu Actions

    @objc private func requestKeyPermission() {
        keyMonitor.requestPermissionAndOpenSettings()
    }

    @objc private func handleTestShot() {
        shootBall()
    }

    @objc private func handleBurstShot() {
        for i in 0..<5 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.14) { [weak self] in
                self?.shootBall()
            }
        }
    }

    @objc private func toggleLock() {
        let newState = !AppSettings.shared.isLocked
        AppSettings.shared.isLocked = newState
        shooterWindow.setLocked(newState)
        hoopWindow.setLocked(newState)
        shooterView.isLocked = newState
        hoopView.isLocked = newState
        lockMenuItem.state = newState ? .on : .off
    }

    @objc private func toggleSound() {
        let newState = !AppSettings.shared.soundEnabled
        AppSettings.shared.soundEnabled = newState
        soundMenuItem.state = newState ? .on : .off
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Failed to toggle launch at login: \(error)")
        }
        launchAtLoginMenuItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
    }

    @objc private func resetPositions() {
        let sOrigin = computeDefaultShooterOrigin()
        let hOrigin = computeDefaultHoopOrigin()
        shooterWindow.setFrameOrigin(sOrigin)
        hoopWindow.setFrameOrigin(hOrigin)
        AppSettings.shared.shooterOrigin = sOrigin
        AppSettings.shared.hoopOrigin = hOrigin
        updateShooterFacing()
    }

    @objc private func resetScore() {
        AppSettings.shared.score = 0
        hoopView.score = 0
        updateScoreUI()
    }

    @objc private func relaunchApp() {
        let appURL = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in
            DispatchQueue.main.async {
                NSApp.terminate(nil)
            }
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
