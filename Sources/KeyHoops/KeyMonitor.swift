import Foundation
import AppKit
import CoreGraphics

/// Global keyDown listener using a listen-only CGEventTap (with NSEvent global monitor fallback).
/// Supports Control+Shift+E (stop shooting -> training mode) and Control+Shift+S (start/resume shooting).
final class KeyMonitor {
    var onKeyDown: (() -> Void)?
    var onStopShooting: (() -> Void)?
    var onStartShooting: (() -> Void)?
    var onStatusChanged: ((Bool) -> Void)?

    private(set) var isListening: Bool = false

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var nsMonitor: Any?
    private var retryTimer: Timer?

    // macOS ANSI virtual key codes
    private static let keyCodeS: Int64 = 1
    private static let keyCodeE: Int64 = 14

    func start() {
        if tryActivate() {
            stopRetryTimer()
            setListening(true)
        } else {
            setListening(false)
            startRetryTimer()
        }
    }

    func stop() {
        stopRetryTimer()
        tearDown()
        setListening(false)
    }

    /// Prompts macOS permission dialog and opens Privacy & Security -> Input Monitoring.
    func requestPermissionAndOpenSettings() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func setListening(_ value: Bool) {
        if isListening != value {
            isListening = value
            DispatchQueue.main.async { [weak self] in
                self?.onStatusChanged?(value)
            }
        }
    }

    private func startRetryTimer() {
        guard retryTimer == nil else { return }
        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.tryActivate() {
                self.stopRetryTimer()
                self.setListening(true)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        retryTimer = t
    }

    private func stopRetryTimer() {
        retryTimer?.invalidate()
        retryTimer = nil
    }

    private func handleKey(keyCode: Int64, isControlShift: Bool) {
        if isControlShift && keyCode == KeyMonitor.keyCodeE {
            DispatchQueue.main.async { [weak self] in
                self?.onStopShooting?()
            }
            return
        }
        if isControlShift && keyCode == KeyMonitor.keyCodeS {
            DispatchQueue.main.async { [weak self] in
                self?.onStartShooting?()
            }
            return
        }
        DispatchQueue.main.async { [weak self] in
            self?.onKeyDown?()
        }
    }

    private func tryActivate() -> Bool {
        if eventTap != nil || nsMonitor != nil { return true }

        // 1. Primary path: listen-only CGEventTap
        if tryCreateTap() {
            return true
        }

        // 2. Fallback path: AppKit global keyDown monitor when Input Monitoring or Accessibility is granted
        if CGPreflightListenEventAccess() || AXIsProcessTrusted() {
            nsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard !event.isARepeat else { return }
                let mods = event.modifierFlags.intersection([.shift, .command, .control, .option])
                let isControlShift = (mods == [.control, .shift])
                self?.handleKey(keyCode: Int64(event.keyCode), isControlShift: isControlShift)
            }
            if nsMonitor != nil {
                return true
            }
        }

        return false
    }

    private func tryCreateTap() -> Bool {
        let eventMask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<KeyMonitor>.fromOpaque(refcon).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = monitor.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }

            if type == .keyDown {
                let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                if !isRepeat {
                    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                    let flags = event.flags
                    let hasCtrlShift = flags.contains(.maskControl) && flags.contains(.maskShift)
                    let hasOtherMods = !flags.intersection([.maskCommand, .maskAlternate]).isEmpty
                    monitor.handleKey(keyCode: keyCode, isControlShift: hasCtrlShift && !hasOtherMods)
                }
            }

            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: eventMask,
            callback: callback,
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    private func tearDown() {
        if let monitor = nsMonitor {
            NSEvent.removeMonitor(monitor)
            nsMonitor = nil
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
    }
}
