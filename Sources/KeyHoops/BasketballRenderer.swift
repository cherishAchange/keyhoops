import AppKit
import CoreGraphics

/// Shared skeuomorphic-cartoon basketball renderer used by both the cross-screen
/// flight overlay and the hoop's mid-layer swish pass.
enum BasketballRenderer {

    static func drawBall(
        in ctx: CGContext,
        center: CGPoint,
        radius: CGFloat,
        angle: CGFloat,
        alpha: CGFloat = 1.0,
        trail: [TrailPoint] = [],
        screenOrigin: CGPoint = .zero
    ) {
        guard alpha > 0.01 else { return }

        ctx.saveGState()

        // 1. Soft motion trail (only during flight)
        if !trail.isEmpty {
            for pt in trail {
                let life = max(0, 1.0 - pt.age / 0.14)
                guard life > 0.02 else { continue }
                let local = CGPoint(x: pt.position.x - screenOrigin.x, y: pt.position.y - screenOrigin.y)
                let tr = radius * (0.35 + 0.48 * life)
                ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.52, blue: 0.14, alpha: 0.28 * life * alpha).cgColor)
                ctx.fillEllipse(in: CGRect(x: local.x - tr, y: local.y - tr, width: tr * 2, height: tr * 2))
            }
        }

        ctx.setAlpha(alpha)

        let ballRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        // 2. Subtle drop shadow for depth
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -2.5),
            blur: 5.0,
            color: NSColor(calibratedWhite: 0.0, alpha: 0.28).cgColor
        )
        ctx.setFillColor(NSColor(calibratedRed: 0.93, green: 0.43, blue: 0.10, alpha: 1.0).cgColor)
        ctx.fillEllipse(in: ballRect)
        ctx.restoreGState()

        // 3. Clip to sphere for shading & rotating seams
        ctx.saveGState()
        ctx.addEllipse(in: ballRect)
        ctx.clip()

        // Radial 3D cartoon orange gradient
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor(calibratedRed: 1.00, green: 0.72, blue: 0.30, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.95, green: 0.44, blue: 0.10, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.68, green: 0.22, blue: 0.04, alpha: 1.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.55, 1.0]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
            let lightCenter = CGPoint(x: center.x - radius * 0.32, y: center.y + radius * 0.34)
            ctx.drawRadialGradient(
                gradient,
                startCenter: lightCenter,
                startRadius: radius * 0.08,
                endCenter: center,
                endRadius: radius * 1.15,
                options: [.drawsAfterEndLocation]
            )
        }

        // 4. Rotating basketball seams
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)

        ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.10, blue: 0.04, alpha: 0.85).cgColor)
        ctx.setLineWidth(max(1.3, radius * 0.105))
        ctx.setLineCap(.round)

        // Horizontal seam
        ctx.move(to: CGPoint(x: -radius, y: 0))
        ctx.addLine(to: CGPoint(x: radius, y: 0))

        // Vertical seam
        ctx.move(to: CGPoint(x: 0, y: -radius))
        ctx.addLine(to: CGPoint(x: 0, y: radius))

        // Left & right curved side ribs
        let ribOffset = radius * 0.88
        let ribRadius = radius * 0.72
        ctx.addEllipse(in: CGRect(x: -ribOffset - ribRadius, y: -ribRadius, width: ribRadius * 2, height: ribRadius * 2))
        ctx.addEllipse(in: CGRect(x: ribOffset - ribRadius, y: -ribRadius, width: ribRadius * 2, height: ribRadius * 2))
        ctx.strokePath()
        ctx.restoreGState()

        // 5. Crisp cartoon specular highlight (does not rotate with seams)
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.34).cgColor)
        let hlRect = CGRect(
            x: center.x - radius * 0.52,
            y: center.y + radius * 0.22,
            width: radius * 0.44,
            height: radius * 0.26
        )
        ctx.saveGState()
        ctx.translateBy(x: hlRect.midX, y: hlRect.midY)
        ctx.rotate(by: .pi / 6)
        ctx.fillEllipse(in: CGRect(x: -hlRect.width / 2, y: -hlRect.height / 2, width: hlRect.width, height: hlRect.height))
        ctx.restoreGState()

        ctx.restoreGState() // end clip

        // 6. Subtle dark cartoon outline
        ctx.setStrokeColor(NSColor(calibratedRed: 0.32, green: 0.13, blue: 0.03, alpha: 0.85).cgColor)
        ctx.setLineWidth(1.3)
        ctx.strokeEllipse(in: ballRect)

        ctx.restoreGState()
    }
}
