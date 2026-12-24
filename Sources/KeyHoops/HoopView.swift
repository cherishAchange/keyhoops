import AppKit
import CoreGraphics

/// Skeuomorphic-cartoon basketball hoop with frosted acrylic backboard, glowing LED scoreboard,
/// spring-physics woven net, floating "+1" popups, and front/back rim depth layering for swishing balls.
final class HoopView: NSView {
    var score: Int = 0 {
        didSet { needsDisplay = true }
    }

    var isLocked: Bool = false {
        didSet {
            if isLocked { isHovering = false }
            needsDisplay = true
        }
    }

    /// Global screen origin of this window so swishing balls can be converted into local view coordinates.
    var windowOriginProvider: (() -> CGPoint)?
    var swishingBalls: [Basketball] = []

    // Spring-damper physics for the woven net
    private var netSway: CGFloat = 0
    private var netSwayVel: CGFloat = 0
    private var netStretch: CGFloat = 0
    private var netStretchVel: CGFloat = 0
    private var scoreFlash: CGFloat = 0

    private var popups: [ScorePopup] = []
    private var isHovering: Bool = false
    private var trackingArea: NSTrackingArea?

    override var isOpaque: Bool { false }

    /// Exact center of the rim opening in HoopView local coordinates.
    var localRimCenter: CGPoint {
        CGPoint(x: bounds.midX, y: 94.0)
    }

    func triggerSwish(incomingVx: CGFloat) {
        let dir: CGFloat = incomingVx >= 0 ? 1.0 : -1.0
        netSwayVel += dir * 135.0 + CGFloat.random(in: -25...25)
        netStretchVel += 120.0
        scoreFlash = 1.0

        let popup = ScorePopup(
            localOrigin: CGPoint(x: localRimCenter.x + CGFloat.random(in: -18...18), y: localRimCenter.y + 18),
            driftX: CGFloat.random(in: -14...14)
        )
        popups.append(popup)
        needsDisplay = true
    }

    func stepAnimation(dt: CGFloat) {
        // Damped harmonic spring for net sway
        let swayK: CGFloat = 140.0
        let swayDamp: CGFloat = 7.5
        netSwayVel += (-swayK * netSway - swayDamp * netSwayVel) * dt
        netSway += netSwayVel * dt

        // Damped harmonic spring for net vertical stretch/expansion
        let stretchK: CGFloat = 170.0
        let stretchDamp: CGFloat = 9.0
        netStretchVel += (-stretchK * netStretch - stretchDamp * netStretchVel) * dt
        netStretch += netStretchVel * dt

        if scoreFlash > 0 {
            scoreFlash = max(0, scoreFlash - dt * 3.0)
        }

        for i in popups.indices.reversed() {
            popups[i].elapsed += dt
            if popups[i].elapsed >= popups[i].duration {
                popups.remove(at: i)
            }
        }

        if !swishingBalls.isEmpty || !popups.isEmpty || abs(netSway) > 0.05 || abs(netSwayVel) > 0.05 || abs(netStretch) > 0.05 || scoreFlash > 0 {
            needsDisplay = true
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard !isLocked else { return }
        isHovering = true
        NSCursor.openHand.set()
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        NSCursor.arrow.set()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        // Subtle drag frame when hovered & unlocked
        if isHovering && !isLocked {
            ctx.saveGState()
            let pill = bounds.insetBy(dx: 5, dy: 5)
            let path = CGPath(roundedRect: pill, cornerWidth: 18, cornerHeight: 18, transform: nil)
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.08).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.35).cgColor)
            ctx.setLineWidth(1.5)
            ctx.setLineDash(phase: 0, lengths: [5, 4])
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        }

        let rimCenter = localRimCenter
        let rimRx: CGFloat = 35.0
        let rimRy: CGFloat = 9.0

        // 1. Acrylic Backboard
        drawBackboard(ctx: ctx)

        // 2. Glowing LED Scoreboard atop backboard
        drawScoreboard(ctx: ctx)

        // 3. Rim Mounting Bracket + Back Half of Rim (BEHIND swishing balls)
        drawBackRim(ctx: ctx, center: rimCenter, rx: rimRx, ry: rimRy)

        // 4. Back strands of the woven net (behind ball)
        drawNet(ctx: ctx, center: rimCenter, rx: rimRx, ry: rimRy, frontLayer: false)

        // 5. Swishing Basketballs (sandwiched between back rim and front rim/net!)
        let winOrigin = windowOriginProvider?() ?? .zero
        for ball in swishingBalls where ball.phase == .swishing {
            let localCenter = CGPoint(
                x: ball.position.x - winOrigin.x,
                y: ball.position.y - winOrigin.y
            )
            let fadeProgress = ball.swishElapsed / Basketball.swishDuration
            let alpha = fadeProgress < 0.62 ? 1.0 : max(0, 1.0 - (fadeProgress - 0.62) / 0.38)
            BasketballRenderer.drawBall(
                in: ctx,
                center: localCenter,
                radius: ball.radius,
                angle: ball.angle,
                alpha: alpha
            )
        }

        // 6. Front Half of Metallic Rim (IN FRONT OF swishing balls)
        drawFrontRim(ctx: ctx, center: rimCenter, rx: rimRx, ry: rimRy)

        // 7. Front woven net strands (IN FRONT OF swishing balls)
        drawNet(ctx: ctx, center: rimCenter, rx: rimRx, ry: rimRy, frontLayer: true)

        // 8. Floating "+1" popups
        drawPopups(ctx: ctx)
    }

    private func drawBackboard(ctx: CGContext) {
        let boardRect = CGRect(x: 18, y: 92, width: bounds.width - 36, height: 108)
        let boardPath = CGPath(roundedRect: boardRect, cornerWidth: 12, cornerHeight: 12, transform: nil)

        // Soft drop shadow
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -4),
            blur: 10,
            color: NSColor(calibratedWhite: 0.0, alpha: 0.32).cgColor
        )
        ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.84).cgColor)
        ctx.addPath(boardPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Frosted acrylic gradient + diagonal glass sheen
        ctx.saveGState()
        ctx.addPath(boardPath)
        ctx.clip()

        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor(calibratedRed: 0.86, green: 0.91, blue: 0.97, alpha: 0.88).cgColor,
            NSColor(calibratedRed: 0.97, green: 0.99, blue: 1.00, alpha: 0.92).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: boardRect.midX, y: boardRect.minY),
                end: CGPoint(x: boardRect.midX, y: boardRect.maxY),
                options: []
            )
        }

        // Diagonal glossy reflection streaks
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.42).cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: boardRect.minX + 18, y: boardRect.minY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 52, y: boardRect.minY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 110, y: boardRect.maxY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 76, y: boardRect.maxY))
        ctx.closePath()
        ctx.fillPath()

        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.22).cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: boardRect.minX + 64, y: boardRect.minY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 78, y: boardRect.minY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 136, y: boardRect.maxY))
        ctx.addLine(to: CGPoint(x: boardRect.minX + 122, y: boardRect.maxY))
        ctx.closePath()
        ctx.fillPath()

        ctx.restoreGState()

        // Outer metallic frame
        ctx.setStrokeColor(NSColor(calibratedRed: 0.25, green: 0.28, blue: 0.34, alpha: 0.92).cgColor)
        ctx.setLineWidth(4.0)
        ctx.addPath(boardPath)
        ctx.strokePath()

        // Inner red perimeter stripe
        let innerBorder = boardRect.insetBy(dx: 7, dy: 7)
        let innerPath = CGPath(roundedRect: innerBorder, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.92, green: 0.24, blue: 0.16, alpha: 0.92).cgColor)
        ctx.setLineWidth(3.0)
        ctx.addPath(innerPath)
        ctx.strokePath()

        // Classic shooter's target square above the rim
        let targetRect = CGRect(x: bounds.midX - 31, y: 103, width: 62, height: 48)
        let targetPath = CGPath(roundedRect: targetRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.setStrokeColor(NSColor(calibratedRed: 0.92, green: 0.24, blue: 0.16, alpha: 0.92).cgColor)
        ctx.setLineWidth(3.2)
        ctx.addPath(targetPath)
        ctx.strokePath()
    }

    private func drawScoreboard(ctx: CGContext) {
        let boxWidth: CGFloat = 128
        let boxHeight: CGFloat = 42
        let boxRect = CGRect(
            x: bounds.midX - boxWidth / 2,
            y: 196,
            width: boxWidth,
            height: boxHeight
        )
        let boxPath = CGPath(roundedRect: boxRect, cornerWidth: 9, cornerHeight: 9, transform: nil)

        // Metallic dark housing with shadow
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -2),
            blur: 6,
            color: NSColor(calibratedWhite: 0.0, alpha: 0.35).cgColor
        )
        ctx.setFillColor(NSColor(calibratedRed: 0.13, green: 0.14, blue: 0.17, alpha: 1.0).cgColor)
        ctx.addPath(boxPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Subtle metallic bezel stroke
        ctx.setStrokeColor(NSColor(calibratedRed: 0.42, green: 0.45, blue: 0.52, alpha: 0.9).cgColor)
        ctx.setLineWidth(2.0)
        ctx.addPath(boxPath)
        ctx.strokePath()

        // Recessed LED glass screen
        let screenRect = boxRect.insetBy(dx: 6, dy: 6)
        let screenPath = CGPath(roundedRect: screenRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(NSColor(calibratedRed: 0.05, green: 0.04, blue: 0.05, alpha: 1.0).cgColor)
        ctx.addPath(screenPath)
        ctx.fillPath()

        // Format score: at least 4 digits with leading zeros (e.g., 0042)
        let formatted = score < 10000 ? String(format: "%04d", score) : "\(score)"
        let ghostText = String(repeating: "8", count: formatted.count)

        let fontSize: CGFloat = formatted.count <= 5 ? 23.0 : (formatted.count == 6 ? 19.0 : 16.0)
        let ledFont = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)

        // Dim unlit ghost segments ("8888")
        let ghostAttrs: [NSAttributedString.Key: Any] = [
            .font: ledFont,
            .foregroundColor: NSColor(calibratedRed: 0.32, green: 0.08, blue: 0.06, alpha: 0.36)
        ]
        let ghostStr = NSAttributedString(string: ghostText, attributes: ghostAttrs)
        let ghostSize = ghostStr.size()
        let textOrigin = CGPoint(
            x: screenRect.midX - ghostSize.width / 2,
            y: screenRect.midY - ghostSize.height / 2 + 0.5
        )
        ghostStr.draw(at: textOrigin)

        // Glowing active LED digits (flashes brighter gold-orange on score)
        ctx.saveGState()
        let glowColor = NSColor(
            calibratedRed: 1.0,
            green: 0.28 + scoreFlash * 0.45,
            blue: 0.10 + scoreFlash * 0.25,
            alpha: 0.85
        )
        ctx.setShadow(offset: .zero, blur: 6.0 + scoreFlash * 5.0, color: glowColor.cgColor)

        let digitColor = NSColor(
            calibratedRed: 1.0,
            green: 0.34 + scoreFlash * 0.48,
            blue: 0.16 + scoreFlash * 0.35,
            alpha: 1.0
        )
        let scoreAttrs: [NSAttributedString.Key: Any] = [
            .font: ledFont,
            .foregroundColor: digitColor
        ]
        let scoreStr = NSAttributedString(string: formatted, attributes: scoreAttrs)
        let scoreSize = scoreStr.size()
        let scoreOrigin = CGPoint(
            x: screenRect.midX - scoreSize.width / 2,
            y: screenRect.midY - scoreSize.height / 2 + 0.5
        )
        scoreStr.draw(at: scoreOrigin)
        ctx.restoreGState()
    }

    private func drawBackRim(ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat) {
        // Mounting bracket plate connecting rim to backboard
        let bracketRect = CGRect(x: center.x - 16, y: center.y + 4, width: 32, height: 14)
        let bracketPath = CGPath(roundedRect: bracketRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.25, blue: 0.08, alpha: 1.0).cgColor)
        ctx.addPath(bracketPath)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.12, blue: 0.03, alpha: 0.9).cgColor)
        ctx.setLineWidth(1.4)
        ctx.addPath(bracketPath)
        ctx.strokePath()

        // Back half of the ellipse (0 to pi in Cocoa coordinates, which is the upper/back arc)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1.0, y: ry / rx)
        ctx.setLineCap(.round)

        // Dark outer outline
        ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.12, blue: 0.02, alpha: 0.95).cgColor)
        ctx.setLineWidth(7.4)
        ctx.addArc(center: .zero, radius: rx, startAngle: 0, endAngle: .pi, clockwise: false)
        ctx.strokePath()

        // Deeper orange back rim fill
        ctx.setStrokeColor(NSColor(calibratedRed: 0.86, green: 0.28, blue: 0.08, alpha: 1.0).cgColor)
        ctx.setLineWidth(5.0)
        ctx.addArc(center: .zero, radius: rx, startAngle: 0, endAngle: .pi, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawFrontRim(ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat) {
        // Front half of the ellipse (pi to 2*pi, the lower/front arc)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1.0, y: ry / rx)
        ctx.setLineCap(.round)

        // Outline
        ctx.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.12, blue: 0.02, alpha: 0.95).cgColor)
        ctx.setLineWidth(7.8)
        ctx.addArc(center: .zero, radius: rx, startAngle: .pi, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        // Bright orange front rim
        ctx.setStrokeColor(NSColor(calibratedRed: 1.00, green: 0.38, blue: 0.10, alpha: 1.0).cgColor)
        ctx.setLineWidth(5.4)
        ctx.addArc(center: .zero, radius: rx, startAngle: .pi, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        // Specular highlight along front edge
        ctx.setStrokeColor(NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.52, alpha: 0.75).cgColor)
        ctx.setLineWidth(1.8)
        ctx.addArc(center: CGPoint(x: 0, y: 1.2), radius: rx - 0.5, startAngle: .pi * 1.15, endAngle: .pi * 1.85, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawNet(ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, frontLayer: Bool) {
        let netHeight: CGFloat = 56.0 + max(-6.0, min(14.0, netStretch * 0.65))
        let sway = max(-22.0, min(22.0, netSway))
        let midExpand = max(-3.0, min(9.0, netStretch * 0.45))

        let topCount = 7
        var topPts: [CGPoint] = []
        var midPts: [CGPoint] = []
        var botPts: [CGPoint] = []

        for i in 0..<topCount {
            let u = CGFloat(i) / CGFloat(topCount - 1) // 0...1
            let theta = frontLayer ? (.pi + u * .pi) : (.pi - u * .pi)
            let tx = center.x + cos(theta) * (rx - 2.0)
            let ty = center.y + sin(theta) * (ry - 1.0)
            topPts.append(CGPoint(x: tx, y: ty))

            // Middle waist narrows slightly, then expands when ball pushes through
            let midX = center.x + (tx - center.x) * 0.74 + sway * 0.45 + (tx < center.x ? -midExpand : midExpand) * 0.5
            let midY = center.y - netHeight * 0.48
            midPts.append(CGPoint(x: midX, y: midY))

            // Bottom rim of net
            let botX = center.x + (tx - center.x) * 0.58 + sway
            let botY = center.y - netHeight
            botPts.append(CGPoint(x: botX, y: botY))
        }

        ctx.saveGState()
        let strandColor = frontLayer
            ? NSColor(calibratedWhite: 0.98, alpha: 0.93).cgColor
            : NSColor(calibratedWhite: 0.76, alpha: 0.55).cgColor

        ctx.setStrokeColor(strandColor)
        ctx.setLineWidth(frontLayer ? 2.1 : 1.5)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if frontLayer {
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: NSColor(calibratedWhite: 0, alpha: 0.25).cgColor)
        }

        // Cross-hatched diamond mesh
        for i in 0..<(topCount - 1) {
            // Top-to-mid diagonals
            ctx.move(to: topPts[i])
            ctx.addLine(to: midPts[i + 1])

            ctx.move(to: topPts[i + 1])
            ctx.addLine(to: midPts[i])

            // Mid-to-bottom diagonals
            ctx.move(to: midPts[i])
            ctx.addLine(to: botPts[i + 1])

            ctx.move(to: midPts[i + 1])
            ctx.addLine(to: botPts[i])
        }

        // Outer silhouette cords
        ctx.move(to: topPts[0])
        ctx.addQuadCurve(to: botPts[0], control: midPts[0])
        ctx.move(to: topPts[topCount - 1])
        ctx.addQuadCurve(to: botPts[topCount - 1], control: midPts[topCount - 1])

        // Bottom scalloped net loops
        for i in 0..<(topCount - 1) {
            let p0 = botPts[i]
            let p1 = botPts[i + 1]
            let ctrl = CGPoint(x: (p0.x + p1.x) * 0.5, y: min(p0.y, p1.y) - 5.0)
            ctx.move(to: p0)
            ctx.addQuadCurve(to: p1, control: ctrl)
        }

        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawPopups(ctx: CGContext) {
        for popup in popups {
            let t = popup.elapsed / popup.duration
            let alpha = t < 0.2 ? (t / 0.2) : max(0, 1.0 - (t - 0.2) / 0.8)
            let rise = t * 44.0
            let scale = 0.85 + min(1.0, t * 4.0) * 0.25

            let pos = CGPoint(
                x: popup.localOrigin.x + popup.driftX * t,
                y: popup.localOrigin.y + rise
            )

            ctx.saveGState()
            ctx.setAlpha(alpha)
            ctx.translateBy(x: pos.x, y: pos.y)
            ctx.scaleBy(x: scale, y: scale)

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 18, weight: .heavy),
                .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.16, alpha: 1.0),
                .strokeColor: NSColor(calibratedRed: 0.42, green: 0.14, blue: 0.02, alpha: 0.95),
                .strokeWidth: -3.5
            ]
            let str = NSAttributedString(string: popup.text, attributes: attrs)
            let size = str.size()
            str.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
            ctx.restoreGState()
        }
    }
}
