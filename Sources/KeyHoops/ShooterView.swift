import AppKit
import CoreGraphics

/// Super-cute Q-version (chibi) cartoon basketball shooter with:
/// - Active rhythmic dribbling when idle (hand pumps in sync with bouncing ball)
/// - Authentic shoulder-cocked one-handed jump shot (elbow high "L" pocket -> extension -> goose-neck wrist flick)
/// - Training mode (activated via Shift+E) cycling through 4 cute basketball drills in place:
///   1. Crossover dribble, 2. Jumping jacks warm-up, 3. Finger spin trick, 4. Ball squats & overhead press
final class ShooterView: NSView {
    enum TrainingDrill: Int, CaseIterable {
        case crossover
        case jumpingJacks
        case fingerSpin
        case ballSquats
    }

    var facingLeft: Bool = false {
        didSet {
            if facingLeft != oldValue {
                needsDisplay = true
            }
        }
    }

    var isLocked: Bool = false {
        didSet {
            if isLocked { isHovering = false }
            needsDisplay = true
        }
    }

    var isTraining: Bool = false {
        didSet {
            if isTraining != oldValue {
                if isTraining {
                    shootProgress = 1.0
                    trainingTime = 0
                }
                needsDisplay = true
            }
        }
    }

    private var idleTime: CGFloat = 0
    private var trainingTime: CGFloat = 0
    private var shootProgress: CGFloat = 1.0 // 0.0 -> 1.0 over shot animation
    private let shotDuration: CGFloat = 0.44
    private let drillDuration: CGFloat = 4.6
    private var isHovering: Bool = false
    private var trackingArea: NSTrackingArea?

    override var isOpaque: Bool { false }

    /// Local point (in ShooterView coordinates) where the basketball leaves the elevated shooting hand.
    var localLaunchPoint: CGPoint {
        let x: CGFloat = facingLeft ? (bounds.width * 0.27) : (bounds.width * 0.73)
        let y: CGFloat = bounds.height * 0.83
        return CGPoint(x: x, y: y)
    }

    func triggerShot() {
        guard !isTraining else { return }
        shootProgress = 0.0
        needsDisplay = true
    }

    func stepAnimation(dt: CGFloat) {
        idleTime += dt
        if isTraining {
            trainingTime += dt
        } else if shootProgress < 1.0 {
            shootProgress = min(1.0, shootProgress + dt / shotDuration)
        }
        needsDisplay = true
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

    // MARK: - Main Draw

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        // Subtle drag highlight pill when hovered & unlocked
        if isHovering && !isLocked {
            ctx.saveGState()
            let pill = bounds.insetBy(dx: 5, dy: 5)
            let path = CGPath(roundedRect: pill, cornerWidth: 22, cornerHeight: 22, transform: nil)
            ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.10).cgColor)
            ctx.addPath(path)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor(calibratedWhite: 1.0, alpha: 0.36).cgColor)
            ctx.setLineWidth(1.5)
            ctx.setLineDash(phase: 0, lengths: [5, 4])
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        }

        if isTraining {
            drawTrainingMode(ctx: ctx)
        } else {
            drawNormalMode(ctx: ctx)
        }
    }

    // MARK: - Normal Dribble & Jump-Shot Mode

    private func drawNormalMode(ctx: CGContext) {
        let isShooting = shootProgress < 1.0

        let dribblePeriod: CGFloat = 0.56
        let u = (idleTime / dribblePeriod).truncatingRemainder(dividingBy: 1.0)
        let bounceHeight = max(0, 1.0 - pow(2.0 * u - 1.0, 2.0))

        let jumpArc: CGFloat = isShooting ? sin(shootProgress * .pi) : 0.0
        let jumpOffset: CGFloat = jumpArc * 20.0
        let idleBob: CGFloat = isShooting ? 0.0 : (bounceHeight * 2.8 - 1.4)

        let scaleX: CGFloat
        let scaleY: CGFloat
        if isShooting {
            if shootProgress < 0.22 {
                let p = shootProgress / 0.22
                scaleX = 1.0 - 0.06 * p
                scaleY = 1.0 + 0.07 * p
            } else if shootProgress < 0.78 {
                let p = (shootProgress - 0.22) / 0.56
                scaleX = 0.94 + 0.06 * p
                scaleY = 1.07 - 0.07 * p
            } else {
                let p = sin(((shootProgress - 0.78) / 0.22) * .pi)
                scaleX = 1.0 + 0.06 * p
                scaleY = 1.0 - 0.06 * p
            }
        } else {
            let pump = (1.0 - bounceHeight) * 0.025
            scaleX = 1.0 + pump
            scaleY = 1.0 - pump
        }

        let centerX = bounds.midX - (facingLeft ? -5.0 : 5.0)
        let baseY: CGFloat = 17.0
        let outline = NSColor(calibratedRed: 0.26, green: 0.16, blue: 0.14, alpha: 0.94).cgColor

        drawGroundShadow(ctx: ctx, centerX: centerX, baseY: baseY, jumpArc: jumpArc)

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: baseY + jumpOffset + idleBob)
        if facingLeft {
            ctx.scaleBy(x: -1.0, y: 1.0)
        }
        ctx.scaleBy(x: scaleX, y: scaleY)
        let leanAngle: CGFloat = isShooting ? (-jumpArc * 0.07) : -0.03
        ctx.rotate(by: leanAngle)

        drawHeadbandTails(ctx: ctx, jumpArc: jumpArc, outline: outline)

        // Back guide arm
        drawGuideArm(
            ctx: ctx,
            isShooting: isShooting,
            shootProgress: shootProgress,
            bounceHeight: bounceHeight,
            outline: outline
        )

        let kick: CGFloat = jumpArc * 6.0
        drawCuteLeg(ctx: ctx, hipX: -8.5, footOffsetX: 0, kick: kick, isFront: false, outline: outline)
        drawCuteLeg(ctx: ctx, hipX: 8.5, footOffsetX: 0, kick: kick * 0.65, isFront: true, outline: outline)
        drawTorsoAndShorts(ctx: ctx, outline: outline)
        drawCuteHead(
            ctx: ctx,
            happyEyes: isShooting && shootProgress < 0.55,
            openSmile: isShooting,
            showSweat: false,
            jumpArc: jumpArc,
            outline: outline
        )

        // Idle dribbling basketball
        let dribbleBallX: CGFloat = 29.0
        if !isShooting {
            drawBouncingBall(ctx: ctx, x: dribbleBallX, bounceHeight: bounceHeight, angle: idleTime * 2.2)
        }

        // Front shooting/dribbling arm
        drawShootingArm(
            ctx: ctx,
            isShooting: isShooting,
            shootProgress: shootProgress,
            bounceHeight: bounceHeight,
            dribbleBallX: dribbleBallX,
            outline: outline
        )

        ctx.restoreGState()
    }

    // MARK: - Training Mode (4 Cycling Basketball Drills)

    private func drawTrainingMode(ctx: CGContext) {
        let drillIndex = Int(trainingTime / drillDuration) % TrainingDrill.allCases.count
        let drill = TrainingDrill(rawValue: drillIndex) ?? .crossover
        let t = trainingTime.truncatingRemainder(dividingBy: drillDuration)

        let centerX = bounds.midX
        let baseY: CGFloat = 17.0
        let outline = NSColor(calibratedRed: 0.26, green: 0.16, blue: 0.14, alpha: 0.94).cgColor
        let frontSkin = NSColor(calibratedRed: 1.00, green: 0.85, blue: 0.72, alpha: 1.0)
        let backSkin = NSColor(calibratedRed: 0.93, green: 0.75, blue: 0.61, alpha: 1.0)

        var bodyOffsetX: CGFloat = 0
        var bodyOffsetY: CGFloat = 0
        var jumpArc: CGFloat = 0
        var scaleX: CGFloat = 1.0
        var scaleY: CGFloat = 1.0
        var leanAngle: CGFloat = 0
        var leftFootSpread: CGFloat = 0
        var rightFootSpread: CGFloat = 0
        var legKick: CGFloat = 0

        var backElbow = CGPoint(x: 19, y: 43)
        var backHand = CGPoint(x: 24, y: 50)
        var frontElbow = CGPoint(x: 9, y: 45)
        var frontHand = CGPoint(x: 22, y: 38)

        var happyEyes = false
        var openSmile = false
        var showSweat = false
        var showSparkles = false
        var sparkleCenter = CGPoint.zero

        // Ball state for the current drill
        var ballPos = CGPoint(x: 29, y: 14)
        var ballAngle = trainingTime * 2.0
        var ballSquish: CGFloat = 0
        var drawBallBehindFrontArm = true
        var drawBallShadow = true

        switch drill {
        case .crossover:
            // Drill 1: Energetic left <-> right crossover dribble!
            let cycle = t * 4.4
            let sway = sin(cycle) // -1 (left) to +1 (right)
            // Ball hits floor twice per full left-right cycle (at sway == 0)
            let bounceHeight = abs(sway)
            bodyOffsetX = sway * 5.5
            bodyOffsetY = bounceHeight * 2.5 - 3.5
            leanAngle = -sway * 0.10
            scaleX = 1.03
            scaleY = 0.96
            leftFootSpread = -4.5
            rightFootSpread = 4.5
            showSweat = true

            let ballX = sway * 26.0
            let ballY = 13.7 + bounceHeight * 21.0
            ballPos = CGPoint(x: ballX, y: ballY)
            ballAngle = trainingTime * 6.5 * (sway >= 0 ? 1 : -1)
            ballSquish = bounceHeight < 0.16 ? (1.0 - bounceHeight / 0.16) * 0.18 : 0
            drawBallBehindFrontArm = true

            // Right/front arm catches when sway > 0, left/back arm catches when sway < 0
            let rightActive = max(0, sway)
            let leftActive = max(0, -sway)
            frontElbow = CGPoint(x: 7 + rightActive * 5, y: 44 + rightActive * 5)
            frontHand = CGPoint(x: 16 + rightActive * 11, y: 35 + rightActive * 12)
            backElbow = CGPoint(x: -14 - leftActive * 5, y: 44 + leftActive * 5)
            backHand = CGPoint(x: -18 - leftActive * 9, y: 35 + leftActive * 12)

        case .jumpingJacks:
            // Drill 2: Energetic warm-up jumping jacks! Ball rests neatly on the floor
            let phase = (t * 2.4).truncatingRemainder(dividingBy: 1.0)
            let hop = sin(phase * .pi)
            let openAmt = sin(phase * .pi) // 0 = closed, 1 = arms up & legs wide!
            jumpArc = hop
            bodyOffsetY = hop * 16.0
            scaleX = 1.0 - hop * 0.05
            scaleY = 1.0 + hop * 0.06
            leftFootSpread = -openAmt * 9.0
            rightFootSpread = openAmt * 9.0
            legKick = hop * 4.0
            happyEyes = hop > 0.35
            openSmile = true
            showSweat = true

            // Both arms swing from sides up into a cheerful V overhead!
            frontElbow = lerp(CGPoint(x: -14, y: 38), CGPoint(x: -22, y: 68), openAmt)
            frontHand = lerp(CGPoint(x: -18, y: 26), CGPoint(x: -14, y: 92), openAmt)
            backElbow = lerp(CGPoint(x: 16, y: 38), CGPoint(x: 24, y: 68), openAmt)
            backHand = lerp(CGPoint(x: 20, y: 26), CGPoint(x: 18, y: 92), openAmt)

            // Ball resting peacefully on the floor beside the character
            ballPos = CGPoint(x: 34, y: 13.7 - bodyOffsetY)
            ballAngle = 0.4
            drawBallBehindFrontArm = false

        case .fingerSpin:
            // Drill 3: Proud one-finger basketball spin trick!
            let bob = sin(t * 4.2) * 2.2
            bodyOffsetY = bob
            leanAngle = -0.04 + sin(t * 2.1) * 0.03
            happyEyes = false
            openSmile = true
            showSparkles = true

            // Front arm raised proudly balancing the spinning ball on fingertip
            frontElbow = CGPoint(x: 15, y: 58)
            frontHand = CGPoint(x: 24, y: 80 + sin(t * 6.0) * 1.2)

            // Back arm stylishly out for balance
            backElbow = CGPoint(x: -18, y: 46)
            backHand = CGPoint(x: -25, y: 54 + bob)

            ballPos = CGPoint(x: frontHand.x, y: frontHand.y + 15.5)
            ballAngle = trainingTime * 22.0 // Super fast spin!
            sparkleCenter = ballPos
            drawBallBehindFrontArm = false
            drawBallShadow = false

        case .ballSquats:
            // Drill 4: Two-hand basketball squats & overhead press!
            let cycle = 0.5 - 0.5 * cos(t * 3.1) // 0 = standing press, 1 = deep squat
            let squat = cycle
            let press = 1.0 - cycle

            bodyOffsetY = -squat * 9.0
            scaleX = 1.0 + squat * 0.10 - press * 0.04
            scaleY = 1.0 - squat * 0.11 + press * 0.05
            leftFootSpread = -5.5
            rightFootSpread = 5.5
            showSweat = true
            happyEyes = press > 0.75
            openSmile = press > 0.55

            // Hold ball at chest during squat, press high overhead when standing!
            let ballY = 46.0 + press * 62.0
            let ballX: CGFloat = 14.0 - press * 6.0
            ballPos = CGPoint(x: ballX, y: ballY)
            ballAngle = press * 0.6

            frontElbow = lerp(CGPoint(x: 6, y: 40), CGPoint(x: -8, y: 76), press)
            frontHand = CGPoint(x: ballX - 9, y: ballY - 4)
            backElbow = lerp(CGPoint(x: 20, y: 42), CGPoint(x: 22, y: 76), press)
            backHand = CGPoint(x: ballX + 9, y: ballY - 4)

            drawBallBehindFrontArm = true
            drawBallShadow = false
        }

        drawGroundShadow(ctx: ctx, centerX: centerX + bodyOffsetX, baseY: baseY, jumpArc: jumpArc)

        ctx.saveGState()
        ctx.translateBy(x: centerX + bodyOffsetX, y: baseY + bodyOffsetY)
        if facingLeft {
            ctx.scaleBy(x: -1.0, y: 1.0)
        }
        ctx.scaleBy(x: scaleX, y: scaleY)
        ctx.rotate(by: leanAngle)

        drawHeadbandTails(ctx: ctx, jumpArc: jumpArc, outline: outline)

        // Back arm
        drawLimb(
            ctx: ctx,
            shoulder: CGPoint(x: 10, y: 49),
            elbow: backElbow,
            hand: backHand,
            skin: backSkin,
            hasWristband: false,
            wristFlick: 0,
            isDribbling: drill == .crossover,
            outline: outline
        )

        drawCuteLeg(ctx: ctx, hipX: -8.5, footOffsetX: leftFootSpread, kick: legKick, isFront: false, outline: outline)
        drawCuteLeg(ctx: ctx, hipX: 8.5, footOffsetX: rightFootSpread, kick: legKick, isFront: true, outline: outline)
        drawTorsoAndShorts(ctx: ctx, outline: outline)
        drawCuteHead(
            ctx: ctx,
            happyEyes: happyEyes,
            openSmile: openSmile,
            showSweat: showSweat,
            jumpArc: jumpArc,
            outline: outline
        )

        if drawBallBehindFrontArm {
            drawTrainingBall(ctx: ctx, pos: ballPos, angle: ballAngle, squish: ballSquish, drawShadow: drawBallShadow)
        }

        // Front arm
        drawLimb(
            ctx: ctx,
            shoulder: CGPoint(x: -6, y: 49),
            elbow: frontElbow,
            hand: frontHand,
            skin: frontSkin,
            hasWristband: true,
            wristFlick: 0,
            isDribbling: drill == .crossover,
            outline: outline
        )

        if !drawBallBehindFrontArm {
            drawTrainingBall(ctx: ctx, pos: ballPos, angle: ballAngle, squish: ballSquish, drawShadow: drawBallShadow)
        }

        if showSparkles {
            drawSpinSparkles(ctx: ctx, center: sparkleCenter)
        }

        ctx.restoreGState()
    }

    private func drawTrainingBall(ctx: CGContext, pos: CGPoint, angle: CGFloat, squish: CGFloat, drawShadow: Bool) {
        if drawShadow {
            let heightRatio = max(0, min(1, (pos.y - 13.7) / 24.0))
            let bShadowScale = 1.0 - heightRatio * 0.42
            ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.06, blue: 0.08, alpha: 0.20 * bShadowScale).cgColor)
            ctx.fillEllipse(in: CGRect(
                x: pos.x - 11.5 * bShadowScale,
                y: -3.5 * bShadowScale,
                width: 23.0 * bShadowScale,
                height: 6.5 * bShadowScale
            ))
        }
        ctx.saveGState()
        ctx.translateBy(x: pos.x, y: pos.y)
        ctx.scaleBy(x: 1.0 + squish, y: 1.0 - squish)
        BasketballRenderer.drawBall(in: ctx, center: .zero, radius: 12.2, angle: angle, alpha: 1.0)
        ctx.restoreGState()
    }

    private func drawSpinSparkles(ctx: CGContext, center: CGPoint) {
        let pulse = 0.65 + 0.35 * sin(trainingTime * 9.0)
        let offsets: [(CGPoint, CGFloat)] = [
            (CGPoint(x: -17, y: 11), 4.5 * pulse),
            (CGPoint(x: 17, y: 8), 3.8 * (1.2 - pulse * 0.5)),
            (CGPoint(x: 2, y: 19), 4.2 * pulse)
        ]
        ctx.saveGState()
        ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.92, blue: 0.36, alpha: 0.92).cgColor)
        for (off, sz) in offsets {
            let p = CGPoint(x: center.x + off.x, y: center.y + off.y)
            // 4-point cute star
            ctx.beginPath()
            ctx.move(to: CGPoint(x: p.x, y: p.y + sz))
            ctx.addQuadCurve(to: CGPoint(x: p.x + sz, y: p.y), control: p)
            ctx.addQuadCurve(to: CGPoint(x: p.x, y: p.y - sz), control: p)
            ctx.addQuadCurve(to: CGPoint(x: p.x - sz, y: p.y), control: p)
            ctx.addQuadCurve(to: CGPoint(x: p.x, y: p.y + sz), control: p)
            ctx.closePath()
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // MARK: - Shared Drawing Parts

    private func drawGroundShadow(ctx: CGContext, centerX: CGFloat, baseY: CGFloat, jumpArc: CGFloat) {
        ctx.saveGState()
        let shadowScale = 1.0 - jumpArc * 0.34
        let shadowW: CGFloat = 56.0 * shadowScale
        let shadowH: CGFloat = 11.0 * shadowScale
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.08, blue: 0.10, alpha: 0.22 * shadowScale).cgColor)
        ctx.fillEllipse(in: CGRect(
            x: centerX - shadowW / 2,
            y: baseY - shadowH / 2,
            width: shadowW,
            height: shadowH
        ))
        ctx.restoreGState()
    }

    private func drawBouncingBall(ctx: CGContext, x: CGFloat, bounceHeight: CGFloat, angle: CGFloat) {
        let ballRadius: CGFloat = 12.2
        let ballY = ballRadius + 1.5 + bounceHeight * 23.0
        let squish: CGFloat = bounceHeight < 0.14 ? (1.0 - bounceHeight / 0.14) * 0.18 : 0.0

        let bShadowScale = 1.0 - bounceHeight * 0.42
        ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.06, blue: 0.08, alpha: 0.22 * bShadowScale).cgColor)
        ctx.fillEllipse(in: CGRect(
            x: x - 11.5 * bShadowScale,
            y: -3.5 * bShadowScale,
            width: 23.0 * bShadowScale,
            height: 6.5 * bShadowScale
        ))

        ctx.saveGState()
        ctx.translateBy(x: x, y: ballY)
        ctx.scaleBy(x: 1.0 + squish, y: 1.0 - squish)
        BasketballRenderer.drawBall(in: ctx, center: .zero, radius: ballRadius, angle: angle, alpha: 1.0)
        ctx.restoreGState()
    }

    private func drawTorsoAndShorts(ctx: CGContext, outline: CGColor) {
        // Shorts
        let shortsRect = CGRect(x: -17, y: 18, width: 34, height: 15)
        let shortsPath = CGPath(roundedRect: shortsRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.42, blue: 0.88, alpha: 1.0).cgColor)
        ctx.addPath(shortsPath)
        ctx.fillPath()
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.85).cgColor)
        ctx.fill(CGRect(x: -15, y: 20, width: 30, height: 2.4))
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(2.0)
        ctx.addPath(shortsPath)
        ctx.strokePath()

        // Jersey Torso
        let torsoRect = CGRect(x: -16.5, y: 29, width: 33, height: 28)
        let torsoPath = CGPath(roundedRect: torsoRect, cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.saveGState()
        ctx.addPath(torsoPath)
        ctx.clip()
        drawVerticalGradient(
            in: ctx,
            rect: torsoRect,
            top: NSColor(calibratedRed: 0.28, green: 0.62, blue: 1.00, alpha: 1.0),
            bottom: NSColor(calibratedRed: 0.16, green: 0.42, blue: 0.90, alpha: 1.0)
        )
        ctx.setFillColor(NSColor(calibratedRed: 1.00, green: 0.84, blue: 0.30, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: -16.5, y: 29, width: 4.5, height: 28))
        ctx.fill(CGRect(x: 12.0, y: 29, width: 4.5, height: 28))
        ctx.setStrokeColor(NSColor(calibratedRed: 1.00, green: 0.95, blue: 0.78, alpha: 0.95).cgColor)
        ctx.setLineWidth(2.4)
        ctx.move(to: CGPoint(x: -7, y: 57))
        ctx.addLine(to: CGPoint(x: 2, y: 50))
        ctx.addLine(to: CGPoint(x: 9, y: 57))
        ctx.strokePath()
        ctx.restoreGState()

        ctx.setStrokeColor(outline)
        ctx.setLineWidth(2.0)
        ctx.addPath(torsoPath)
        ctx.strokePath()

        let numAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .heavy),
            .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.76, alpha: 1.0)
        ]
        let numStr = NSAttributedString(string: "23", attributes: numAttrs)
        let numSize = numStr.size()
        numStr.draw(at: CGPoint(x: -numSize.width / 2 + 2.5, y: 34.5))
    }

    // MARK: - Authentic Shoulder-Cocked Shooting Arm & Dribbling Arm

    private func drawShootingArm(
        ctx: CGContext,
        isShooting: Bool,
        shootProgress: CGFloat,
        bounceHeight: CGFloat,
        dribbleBallX: CGFloat,
        outline: CGColor
    ) {
        let shoulder = CGPoint(x: -6, y: 49)

        let dribbleElbow = CGPoint(x: 9, y: 45 + bounceHeight * 7.5)
        let dribbleHand = CGPoint(x: dribbleBallX - 1.5, y: 31 + bounceHeight * 16.5)

        let elbow: CGPoint
        let hand: CGPoint
        var wristFlick: CGFloat = 0

        if !isShooting {
            elbow = dribbleElbow
            hand = dribbleHand
        } else {
            let cockElbow = CGPoint(x: 13, y: 61)
            let cockHand = CGPoint(x: 11, y: 84)

            let releaseElbow = CGPoint(x: 15, y: 74)
            let releaseHand = CGPoint(x: 27, y: 97)

            if shootProgress < 0.18 {
                let t = easeOutCubic(shootProgress / 0.18)
                elbow = lerp(dribbleElbow, cockElbow, t)
                hand = lerp(dribbleHand, cockHand, t)
            } else if shootProgress < 0.56 {
                let t = easeOutCubic((shootProgress - 0.18) / 0.38)
                elbow = lerp(cockElbow, releaseElbow, t)
                hand = lerp(cockHand, releaseHand, t)
                wristFlick = t
            } else if shootProgress < 0.74 {
                elbow = releaseElbow
                hand = releaseHand
                wristFlick = 1.0
            } else {
                let t = easeInOutQuad((shootProgress - 0.74) / 0.26)
                elbow = lerp(releaseElbow, dribbleElbow, t)
                hand = lerp(releaseHand, dribbleHand, t)
                wristFlick = 1.0 - t
            }
        }

        let skin = NSColor(calibratedRed: 1.00, green: 0.85, blue: 0.72, alpha: 1.0)
        drawLimb(
            ctx: ctx,
            shoulder: shoulder,
            elbow: elbow,
            hand: hand,
            skin: skin,
            hasWristband: true,
            wristFlick: wristFlick,
            isDribbling: !isShooting,
            outline: outline
        )
    }

    private func drawGuideArm(
        ctx: CGContext,
        isShooting: Bool,
        shootProgress: CGFloat,
        bounceHeight: CGFloat,
        outline: CGColor
    ) {
        let shoulder = CGPoint(x: 10, y: 49)
        let idleElbow = CGPoint(x: 19, y: 43 + bounceHeight * 2.5)
        let idleHand = CGPoint(x: 24, y: 50 + bounceHeight * 3.0)
        let guideElbow = CGPoint(x: 22, y: 63)
        let guideHand = CGPoint(x: 20, y: 79)

        let elbow: CGPoint
        let hand: CGPoint

        if !isShooting {
            elbow = idleElbow
            hand = idleHand
        } else if shootProgress < 0.22 {
            let t = easeOutCubic(shootProgress / 0.22)
            elbow = lerp(idleElbow, guideElbow, t)
            hand = lerp(idleHand, guideHand, t)
        } else if shootProgress < 0.70 {
            elbow = guideElbow
            hand = guideHand
        } else {
            let t = easeInOutQuad((shootProgress - 0.70) / 0.30)
            elbow = lerp(guideElbow, idleElbow, t)
            hand = lerp(guideHand, idleHand, t)
        }

        let skin = NSColor(calibratedRed: 0.93, green: 0.75, blue: 0.61, alpha: 1.0)
        drawLimb(
            ctx: ctx,
            shoulder: shoulder,
            elbow: elbow,
            hand: hand,
            skin: skin,
            hasWristband: false,
            wristFlick: 0,
            isDribbling: false,
            outline: outline
        )
    }

    private func drawLimb(
        ctx: CGContext,
        shoulder: CGPoint,
        elbow: CGPoint,
        hand: CGPoint,
        skin: NSColor,
        hasWristband: Bool,
        wristFlick: CGFloat,
        isDribbling: Bool,
        outline: CGColor
    ) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        ctx.setStrokeColor(outline)
        ctx.setLineWidth(10.6)
        ctx.move(to: shoulder)
        ctx.addLine(to: elbow)
        ctx.addLine(to: hand)
        ctx.strokePath()

        ctx.setStrokeColor(skin.cgColor)
        ctx.setLineWidth(7.0)
        ctx.move(to: shoulder)
        ctx.addLine(to: elbow)
        ctx.addLine(to: hand)
        ctx.strokePath()

        if hasWristband {
            ctx.setStrokeColor(NSColor(calibratedRed: 0.96, green: 0.28, blue: 0.26, alpha: 1.0).cgColor)
            ctx.setLineWidth(7.2)
            let wristStart = CGPoint(
                x: hand.x - (hand.x - elbow.x) * 0.27,
                y: hand.y - (hand.y - elbow.y) * 0.27
            )
            ctx.move(to: wristStart)
            ctx.addLine(to: hand)
            ctx.strokePath()
        }

        ctx.saveGState()
        ctx.translateBy(x: hand.x, y: hand.y)
        if wristFlick > 0.15 {
            ctx.rotate(by: -0.52 * wristFlick)
            let palmRect = CGRect(x: -4.5, y: -4.5, width: 12.0, height: 8.4)
            let palmPath = CGPath(roundedRect: palmRect, cornerWidth: 4.2, cornerHeight: 4.2, transform: nil)
            ctx.setFillColor(skin.cgColor)
            ctx.addPath(palmPath)
            ctx.fillPath()
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(1.6)
            ctx.addPath(palmPath)
            ctx.strokePath()
        } else if isDribbling {
            ctx.rotate(by: -0.18)
            let palmRect = CGRect(x: -5.5, y: -4.0, width: 11.5, height: 8.2)
            let palmPath = CGPath(roundedRect: palmRect, cornerWidth: 4.0, cornerHeight: 4.0, transform: nil)
            ctx.setFillColor(skin.cgColor)
            ctx.addPath(palmPath)
            ctx.fillPath()
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(1.6)
            ctx.addPath(palmPath)
            ctx.strokePath()
        } else {
            let handRect = CGRect(x: -5.2, y: -5.2, width: 10.4, height: 10.4)
            ctx.setFillColor(skin.cgColor)
            ctx.fillEllipse(in: handRect)
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: handRect)
        }
        ctx.restoreGState()

        ctx.restoreGState()
    }

    // MARK: - Head, Legs & Accessories

    private func drawHeadbandTails(ctx: CGContext, jumpArc: CGFloat, outline: CGColor) {
        let wave = sin(idleTime * 5.2) * 3.5 + jumpArc * 7.0
        ctx.saveGState()
        let red = NSColor(calibratedRed: 0.96, green: 0.28, blue: 0.26, alpha: 1.0).cgColor

        ctx.beginPath()
        ctx.move(to: CGPoint(x: -22, y: 89))
        ctx.addQuadCurve(to: CGPoint(x: -38, y: 86 - wave * 0.6), control: CGPoint(x: -30, y: 94))
        ctx.addLine(to: CGPoint(x: -35, y: 80 - wave * 0.6))
        ctx.addQuadCurve(to: CGPoint(x: -21, y: 84), control: CGPoint(x: -28, y: 86))
        ctx.closePath()
        ctx.setFillColor(red)
        ctx.fillPath()
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.6)
        ctx.strokePath()

        ctx.beginPath()
        ctx.move(to: CGPoint(x: -21, y: 85))
        ctx.addQuadCurve(to: CGPoint(x: -34, y: 74 - wave), control: CGPoint(x: -29, y: 81))
        ctx.addLine(to: CGPoint(x: -29, y: 71 - wave))
        ctx.addQuadCurve(to: CGPoint(x: -19, y: 81), control: CGPoint(x: -25, y: 78))
        ctx.closePath()
        ctx.setFillColor(NSColor(calibratedRed: 0.84, green: 0.20, blue: 0.20, alpha: 1.0).cgColor)
        ctx.fillPath()
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.6)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawCuteLeg(ctx: CGContext, hipX: CGFloat, footOffsetX: CGFloat, kick: CGFloat, isFront: Bool, outline: CGColor) {
        let footX = hipX + footOffsetX + kick * 0.25
        let footY = 10 + kick * 0.45

        ctx.saveGState()
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(10.0)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: hipX, y: 20))
        ctx.addLine(to: CGPoint(x: footX, y: footY))
        ctx.strokePath()

        ctx.setStrokeColor(NSColor(calibratedRed: 1.00, green: 0.84, blue: 0.70, alpha: 1.0).cgColor)
        ctx.setLineWidth(6.6)
        ctx.move(to: CGPoint(x: hipX, y: 20))
        ctx.addLine(to: CGPoint(x: footX, y: footY))
        ctx.strokePath()

        let shoeRect = CGRect(x: footX - 6.5, y: 1.5 + kick * 0.45, width: 18.5, height: 11.0)
        let shoePath = CGPath(roundedRect: shoeRect, cornerWidth: 5.5, cornerHeight: 5.5, transform: nil)
        ctx.saveGState()
        ctx.addPath(shoePath)
        ctx.clip()

        let shoeColor = isFront
            ? NSColor(calibratedRed: 0.96, green: 0.30, blue: 0.28, alpha: 1.0)
            : NSColor(calibratedRed: 0.86, green: 0.24, blue: 0.23, alpha: 1.0)
        ctx.setFillColor(shoeColor.cgColor)
        ctx.fill(shoeRect)

        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: shoeRect.maxX - 8, y: shoeRect.minY + 1, width: 10, height: 8.5))
        ctx.fill(CGRect(x: shoeRect.minX, y: shoeRect.minY, width: shoeRect.width, height: 3.5))
        ctx.restoreGState()

        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.8)
        ctx.addPath(shoePath)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawCuteHead(
        ctx: CGContext,
        happyEyes: Bool,
        openSmile: Bool,
        showSweat: Bool,
        jumpArc: CGFloat,
        outline: CGColor
    ) {
        let headCenter = CGPoint(x: 1, y: 82)
        let headW: CGFloat = 53.0
        let headH: CGFloat = 49.0
        let headRect = CGRect(
            x: headCenter.x - headW / 2,
            y: headCenter.y - headH / 2,
            width: headW,
            height: headH
        )

        let earRect = CGRect(x: headCenter.x - 28.5, y: headCenter.y - 7, width: 11, height: 13)
        ctx.setFillColor(NSColor(calibratedRed: 0.98, green: 0.80, blue: 0.66, alpha: 1.0).cgColor)
        ctx.fillEllipse(in: earRect)
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.9)
        ctx.strokeEllipse(in: earRect)

        ctx.saveGState()
        ctx.addEllipse(in: headRect)
        ctx.clip()

        drawVerticalGradient(
            in: ctx,
            rect: headRect,
            top: NSColor(calibratedRed: 1.00, green: 0.90, blue: 0.80, alpha: 1.0),
            bottom: NSColor(calibratedRed: 0.98, green: 0.79, blue: 0.65, alpha: 1.0)
        )

        let hairColor = NSColor(calibratedRed: 0.25, green: 0.17, blue: 0.15, alpha: 1.0).cgColor
        ctx.setFillColor(hairColor)
        ctx.fillEllipse(in: CGRect(x: headCenter.x - 30, y: headCenter.y + 6, width: 60, height: 28))
        ctx.fillEllipse(in: CGRect(x: headCenter.x - 31, y: headCenter.y - 10, width: 18, height: 32))

        ctx.beginPath()
        ctx.move(to: CGPoint(x: headCenter.x - 24, y: headCenter.y + 12))
        ctx.addQuadCurve(to: CGPoint(x: headCenter.x - 6, y: headCenter.y + 3), control: CGPoint(x: headCenter.x - 16, y: headCenter.y + 2))
        ctx.addQuadCurve(to: CGPoint(x: headCenter.x + 8, y: headCenter.y + 6), control: CGPoint(x: headCenter.x + 1, y: headCenter.y + 1))
        ctx.addQuadCurve(to: CGPoint(x: headCenter.x + 22, y: headCenter.y + 4), control: CGPoint(x: headCenter.x + 16, y: headCenter.y + 1))
        ctx.addLine(to: CGPoint(x: headCenter.x + 28, y: headCenter.y + 24))
        ctx.addLine(to: CGPoint(x: headCenter.x - 28, y: headCenter.y + 24))
        ctx.closePath()
        ctx.fillPath()

        ctx.setStrokeColor(NSColor(calibratedRed: 0.48, green: 0.36, blue: 0.32, alpha: 0.55).cgColor)
        ctx.setLineWidth(3.0)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: headCenter.x - 10, y: headCenter.y + 18))
        ctx.addQuadCurve(to: CGPoint(x: headCenter.x + 12, y: headCenter.y + 16), control: CGPoint(x: headCenter.x + 2, y: headCenter.y + 21))
        ctx.strokePath()

        ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.26, blue: 0.24, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: headCenter.x - 28, y: headCenter.y + 6.5, width: 56, height: 7.5))
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.88).cgColor)
        ctx.fill(CGRect(x: headCenter.x - 28, y: headCenter.y + 9.4, width: 56, height: 1.8))

        ctx.restoreGState()

        ctx.setStrokeColor(outline)
        ctx.setLineWidth(2.1)
        ctx.strokeEllipse(in: headRect)

        // Bouncy ahoge
        let ahogeWiggle = sin(idleTime * 4.5) * 2.5 + jumpArc * 5.0
        ctx.saveGState()
        ctx.beginPath()
        ctx.move(to: CGPoint(x: headCenter.x - 4, y: headCenter.y + 23))
        ctx.addQuadCurve(
            to: CGPoint(x: headCenter.x + 8, y: headCenter.y + 32 + ahogeWiggle * 0.4),
            control: CGPoint(x: headCenter.x - 3, y: headCenter.y + 34 + ahogeWiggle * 0.3)
        )
        ctx.addQuadCurve(
            to: CGPoint(x: headCenter.x + 3, y: headCenter.y + 23),
            control: CGPoint(x: headCenter.x + 6, y: headCenter.y + 27)
        )
        ctx.closePath()
        ctx.setFillColor(NSColor(calibratedRed: 0.25, green: 0.17, blue: 0.15, alpha: 1.0).cgColor)
        ctx.fillPath()
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.7)
        ctx.strokePath()
        ctx.restoreGState()

        // Cute animated workout sweat drop during training
        if showSweat {
            let dropPhase = (trainingTime * 1.6).truncatingRemainder(dividingBy: 1.0)
            let dropY = headCenter.y + 5.0 - dropPhase * 9.0
            let dropAlpha = dropPhase < 0.7 ? 0.9 : max(0, (1.0 - dropPhase) / 0.3)
            let dx = headCenter.x - 16.0
            ctx.saveGState()
            ctx.setAlpha(dropAlpha)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: dx, y: dropY + 5.5))
            ctx.addQuadCurve(to: CGPoint(x: dx + 3.2, y: dropY - 1.5), control: CGPoint(x: dx + 3.5, y: dropY + 1.5))
            ctx.addArc(center: CGPoint(x: dx, y: dropY - 1.5), radius: 3.2, startAngle: 0, endAngle: .pi, clockwise: true)
            ctx.addQuadCurve(to: CGPoint(x: dx, y: dropY + 5.5), control: CGPoint(x: dx - 3.5, y: dropY + 1.5))
            ctx.closePath()
            ctx.setFillColor(NSColor(calibratedRed: 0.42, green: 0.84, blue: 1.0, alpha: 1.0).cgColor)
            ctx.fillPath()
            ctx.setStrokeColor(NSColor(calibratedRed: 0.14, green: 0.46, blue: 0.74, alpha: 0.85).cgColor)
            ctx.setLineWidth(1.1)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Rosy cheek blushes
        ctx.setFillColor(NSColor(calibratedRed: 1.00, green: 0.46, blue: 0.54, alpha: 0.42).cgColor)
        ctx.fillEllipse(in: CGRect(x: headCenter.x - 6.5, y: headCenter.y - 12.5, width: 9.0, height: 5.2))
        ctx.fillEllipse(in: CGRect(x: headCenter.x + 14.0, y: headCenter.y - 12.5, width: 9.0, height: 5.2))

        // Eyes
        let eyeY = headCenter.y - 4.0 + (happyEyes ? 1.5 : 0.0)
        let leftEyeX = headCenter.x + 1.5
        let rightEyeX = headCenter.x + 14.5
        let isBlinking = !happyEyes && (idleTime.truncatingRemainder(dividingBy: 3.9) > 3.78)

        if happyEyes {
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(2.4)
            ctx.setLineCap(.round)
            for ex in [leftEyeX, rightEyeX] {
                ctx.move(to: CGPoint(x: ex - 4.0, y: eyeY - 1.5))
                ctx.addQuadCurve(to: CGPoint(x: ex + 4.0, y: eyeY - 1.5), control: CGPoint(x: ex, y: eyeY + 4.5))
            }
            ctx.strokePath()
        } else if isBlinking {
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(2.1)
            ctx.setLineCap(.round)
            for ex in [leftEyeX, rightEyeX] {
                ctx.move(to: CGPoint(x: ex - 3.6, y: eyeY))
                ctx.addQuadCurve(to: CGPoint(x: ex + 3.6, y: eyeY), control: CGPoint(x: ex, y: eyeY - 2.0))
            }
            ctx.strokePath()
        } else {
            for ex in [leftEyeX, rightEyeX] {
                ctx.setFillColor(NSColor(calibratedRed: 0.18, green: 0.11, blue: 0.10, alpha: 1.0).cgColor)
                ctx.fillEllipse(in: CGRect(x: ex - 3.6, y: eyeY - 4.6, width: 7.2, height: 9.2))
                ctx.setFillColor(NSColor(calibratedRed: 0.56, green: 0.30, blue: 0.18, alpha: 0.65).cgColor)
                ctx.fillEllipse(in: CGRect(x: ex - 2.2, y: eyeY - 3.8, width: 4.4, height: 3.2))
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fillEllipse(in: CGRect(x: ex - 2.0, y: eyeY + 0.8, width: 3.0, height: 3.0))
                ctx.fillEllipse(in: CGRect(x: ex + 0.8, y: eyeY - 2.6, width: 1.5, height: 1.5))
            }
        }

        // Mouth
        let mouthX = headCenter.x + 8.5
        let mouthY = headCenter.y - 12.2
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(1.8)
        ctx.setLineCap(.round)

        if openSmile {
            ctx.beginPath()
            ctx.move(to: CGPoint(x: mouthX - 4.5, y: mouthY + 1.2))
            ctx.addLine(to: CGPoint(x: mouthX + 4.5, y: mouthY + 1.2))
            ctx.addQuadCurve(to: CGPoint(x: mouthX - 4.5, y: mouthY + 1.2), control: CGPoint(x: mouthX, y: mouthY - 7.0))
            ctx.closePath()
            ctx.setFillColor(NSColor(calibratedRed: 0.86, green: 0.30, blue: 0.34, alpha: 1.0).cgColor)
            ctx.fillPath()
            ctx.strokePath()

            ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.56, blue: 0.60, alpha: 1.0).cgColor)
            ctx.fillEllipse(in: CGRect(x: mouthX - 2.2, y: mouthY - 3.6, width: 4.4, height: 2.6))
        } else {
            ctx.move(to: CGPoint(x: mouthX - 4.0, y: mouthY))
            ctx.addQuadCurve(to: CGPoint(x: mouthX, y: mouthY - 0.5), control: CGPoint(x: mouthX - 2.0, y: mouthY - 3.2))
            ctx.addQuadCurve(to: CGPoint(x: mouthX + 4.0, y: mouthY), control: CGPoint(x: mouthX + 2.0, y: mouthY - 3.2))
            ctx.strokePath()
        }
    }

    // MARK: - Math Helpers

    private func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    private func easeOutCubic(_ t: CGFloat) -> CGFloat {
        let clamped = max(0, min(1, t))
        return 1.0 - pow(1.0 - clamped, 3.0)
    }

    private func easeInOutQuad(_ t: CGFloat) -> CGFloat {
        let clamped = max(0, min(1, t))
        return clamped < 0.5 ? 2.0 * clamped * clamped : 1.0 - pow(-2.0 * clamped + 2.0, 2.0) / 2.0
    }

    private func drawVerticalGradient(in ctx: CGContext, rect: CGRect, top: NSColor, bottom: NSColor) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [bottom.cgColor, top.cgColor] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: rect.midX, y: rect.minY),
                end: CGPoint(x: rect.midX, y: rect.maxY),
                options: []
            )
        }
    }
}
