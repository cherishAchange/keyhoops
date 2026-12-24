import AppKit

/// Borderless, transparent, non-activating floating panel that stays visible across
/// all Spaces and fullscreen apps without stealing keyboard focus.
final class FloatingWidgetWindow: NSPanel, NSWindowDelegate {
    var onMoved: ((CGPoint) -> Void)?

    init(size: CGSize, origin: CGPoint) {
        let rect = NSRect(origin: origin, size: size)
        super.init(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.isReleasedWhenClosed = false
        self.hidesOnDeactivate = false
        self.isMovableByWindowBackground = true
        self.delegate = self
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setLocked(_ locked: Bool) {
        self.ignoresMouseEvents = locked
        self.isMovableByWindowBackground = !locked
    }

    func windowDidMove(_ notification: Notification) {
        onMoved?(frame.origin)
    }
}
