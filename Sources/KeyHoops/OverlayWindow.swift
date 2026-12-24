import AppKit
import CoreGraphics

/// Fullscreen transparent, click-through overlay view for a single display.
/// Converts global Cocoa ball coordinates into this screen's local coordinate space.
final class BallOverlayView: NSView {
    var screenOrigin: CGPoint = .zero
    var balls: [Basketball] = []

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        guard !balls.isEmpty else { return }

        let visibleBounds = bounds.insetBy(dx: -80, dy: -80)

        for ball in balls {
            // Only draw flying balls here; swishing balls are drawn inside HoopView
            // so they pass behind the front rim and inside the woven net.
            guard ball.phase == .flying else { continue }

            let localCenter = CGPoint(
                x: ball.position.x - screenOrigin.x,
                y: ball.position.y - screenOrigin.y
            )

            // Skip drawing if completely off this display (with margin for ball radius + trail)
            guard visibleBounds.contains(localCenter) else { continue }

            BasketballRenderer.drawBall(
                in: ctx,
                center: localCenter,
                radius: ball.radius,
                angle: ball.angle,
                alpha: 1.0,
                trail: ball.trail,
                screenOrigin: screenOrigin
            )
        }
    }
}

/// Manages one transparent click-through overlay window per connected display,
/// allowing basketballs to fly seamlessly across macOS separate Spaces / monitors.
final class OverlayManager {
    private var windows: [NSWindow] = []
    private var overlayViews: [BallOverlayView] = []

    func rebuildForScreens() {
        for w in windows {
            w.orderOut(nil)
        }
        windows.removeAll()
        overlayViews.removeAll()

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.setFrame(screen.frame, display: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            // Sit just above the shooter & hoop floating windows while flying
            window.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isReleasedWhenClosed = false

            let view = BallOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            view.screenOrigin = screen.frame.origin
            window.contentView = view
            window.orderFrontRegardless()

            windows.append(window)
            overlayViews.append(view)
        }
    }

    func render(balls: [Basketball]) {
        for view in overlayViews {
            view.balls = balls
            view.needsDisplay = true
        }
    }
}
