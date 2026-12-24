import AppKit
import CoreGraphics
import Foundation

// Standalone script to render a crisp 1024x1024 macOS squircle skeuomorphic-cartoon App Icon
// for KeyHoops (mini acrylic backboard + glowing hoop + flying basketball!)

let size: CGFloat = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: Int(size),
    height: Int(size),
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

// 1. macOS Big Sur / Sequoia style rounded-rect icon canvas (with subtle outer margin ~100px)
let iconInset: CGFloat = 100
let iconRect = CGRect(x: iconInset, y: iconInset, width: size - iconInset * 2, height: size - iconInset * 2)
let iconCorner: CGFloat = 185
let iconPath = CGPath(roundedRect: iconRect, cornerWidth: iconCorner, cornerHeight: iconCorner, transform: nil)

// Outer soft drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 36, color: CGColor(red: 0.05, green: 0.08, blue: 0.16, alpha: 0.42))
ctx.setFillColor(CGColor(red: 0.12, green: 0.18, blue: 0.34, alpha: 1.0))
ctx.addPath(iconPath)
ctx.fillPath()
ctx.restoreGState()

// Clip to icon squircle
ctx.saveGState()
ctx.addPath(iconPath)
ctx.clip()

// 2. Rich court-night sky gradient background (deep royal blue -> vibrant twilight blue)
let bgColors = [
    CGColor(red: 0.09, green: 0.14, blue: 0.30, alpha: 1.0),
    CGColor(red: 0.16, green: 0.31, blue: 0.62, alpha: 1.0),
    CGColor(red: 0.23, green: 0.48, blue: 0.85, alpha: 1.0)
] as CFArray
if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: size * 0.5, y: iconRect.minY),
        end: CGPoint(x: size * 0.5, y: iconRect.maxY),
        options: []
    )
}

// Subtle warm spotlight glow behind hoop
let glowColors = [
    CGColor(red: 1.0, green: 0.66, blue: 0.25, alpha: 0.34),
    CGColor(red: 1.0, green: 0.55, blue: 0.18, alpha: 0.0)
] as CFArray
if let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        glowGrad,
        startCenter: CGPoint(x: 560, y: 600),
        startRadius: 40,
        endCenter: CGPoint(x: 560, y: 600),
        endRadius: 420,
        options: []
    )
}

// 3. Stylized Backboard in upper-right
let boardRect = CGRect(x: 410, y: 490, width: 390, height: 270)
let boardPath = CGPath(roundedRect: boardRect, cornerWidth: 32, cornerHeight: 32, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
ctx.setFillColor(CGColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 0.92))
ctx.addPath(boardPath)
ctx.fillPath()
ctx.restoreGState()

// Glossy diagonal glass sheen on backboard
ctx.saveGState()
ctx.addPath(boardPath)
ctx.clip()
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
ctx.beginPath()
ctx.move(to: CGPoint(x: 455, y: 490))
ctx.addLine(to: CGPoint(x: 535, y: 490))
ctx.addLine(to: CGPoint(x: 680, y: 760))
ctx.addLine(to: CGPoint(x: 600, y: 760))
ctx.closePath()
ctx.fillPath()
ctx.restoreGState()

// Board metallic frame & red inner square
ctx.setStrokeColor(CGColor(red: 0.22, green: 0.26, blue: 0.34, alpha: 0.95))
ctx.setLineWidth(14)
ctx.addPath(boardPath)
ctx.strokePath()

let redInner = boardRect.insetBy(dx: 22, dy: 22)
ctx.setStrokeColor(CGColor(red: 0.93, green: 0.25, blue: 0.16, alpha: 0.95))
ctx.setLineWidth(10)
ctx.addPath(CGPath(roundedRect: redInner, cornerWidth: 16, cornerHeight: 16, transform: nil))
ctx.strokePath()

let targetBox = CGRect(x: 530, y: 522, width: 150, height: 118)
ctx.setStrokeColor(CGColor(red: 0.93, green: 0.25, blue: 0.16, alpha: 0.95))
ctx.setLineWidth(11)
ctx.addPath(CGPath(roundedRect: targetBox, cornerWidth: 10, cornerHeight: 10, transform: nil))
ctx.strokePath()

// 4. Dotted golden flight trajectory arc sweeping from bottom-left into hoop!
ctx.saveGState()
ctx.setStrokeColor(CGColor(red: 1.0, green: 0.78, blue: 0.32, alpha: 0.85))
ctx.setLineWidth(16)
ctx.setLineCap(.round)
ctx.setLineDash(phase: 0, lengths: [12, 34])
ctx.move(to: CGPoint(x: 200, y: 240))
ctx.addQuadCurve(to: CGPoint(x: 590, y: 530), control: CGPoint(x: 350, y: 760))
ctx.strokePath()
ctx.restoreGState()

// 5. Woven white net below rim
let rimCenter = CGPoint(x: 605, y: 492)
let rimRx: CGFloat = 105
let rimRy: CGFloat = 24
let netH: CGFloat = 155
let topCount = 7
var topPts: [CGPoint] = []
var midPts: [CGPoint] = []
var botPts: [CGPoint] = []
for i in 0..<topCount {
    let u = CGFloat(i) / CGFloat(topCount - 1)
    let theta = CGFloat.pi + u * CGFloat.pi
    let tx = rimCenter.x + cos(theta) * (rimRx - 6)
    let ty = rimCenter.y + sin(theta) * (rimRy - 3)
    topPts.append(CGPoint(x: tx, y: ty))
    midPts.append(CGPoint(x: rimCenter.x + (tx - rimCenter.x) * 0.72, y: rimCenter.y - netH * 0.48))
    botPts.append(CGPoint(x: rimCenter.x + (tx - rimCenter.x) * 0.56, y: rimCenter.y - netH))
}

ctx.saveGState()
ctx.setStrokeColor(CGColor(red: 0.98, green: 0.98, blue: 1.0, alpha: 0.92))
ctx.setLineWidth(9)
ctx.setLineCap(.round)
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 8, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
for i in 0..<(topCount - 1) {
    ctx.move(to: topPts[i]); ctx.addLine(to: midPts[i + 1])
    ctx.move(to: topPts[i + 1]); ctx.addLine(to: midPts[i])
    ctx.move(to: midPts[i]); ctx.addLine(to: botPts[i + 1])
    ctx.move(to: midPts[i + 1]); ctx.addLine(to: botPts[i])
}
ctx.move(to: topPts[0]); ctx.addQuadCurve(to: botPts[0], control: midPts[0])
ctx.move(to: topPts[topCount - 1]); ctx.addQuadCurve(to: botPts[topCount - 1], control: midPts[topCount - 1])
ctx.strokePath()
ctx.restoreGState()

// 6. Orange metallic rim
ctx.saveGState()
ctx.translateBy(x: rimCenter.x, y: rimCenter.y)
ctx.scaleBy(x: 1.0, y: rimRy / rimRx)
ctx.setStrokeColor(CGColor(red: 0.46, green: 0.12, blue: 0.02, alpha: 0.95))
ctx.setLineWidth(28)
ctx.strokeEllipse(in: CGRect(x: -rimRx, y: -rimRx, width: rimRx * 2, height: rimRx * 2))
ctx.setStrokeColor(CGColor(red: 1.0, green: 0.39, blue: 0.10, alpha: 1.0))
ctx.setLineWidth(18)
ctx.strokeEllipse(in: CGRect(x: -rimRx, y: -rimRx, width: rimRx * 2, height: rimRx * 2))
ctx.restoreGState()

// 7. Big Hero Skeuomorphic Cartoon Basketball soaring in front-left!
let ballCenter = CGPoint(x: 370, y: 485)
let ballR: CGFloat = 152
let ballRect = CGRect(x: ballCenter.x - ballR, y: ballCenter.y - ballR, width: ballR * 2, height: ballR * 2)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.42))
ctx.setFillColor(CGColor(red: 0.95, green: 0.44, blue: 0.10, alpha: 1.0))
ctx.fillEllipse(in: ballRect)
ctx.restoreGState()

ctx.saveGState()
ctx.addEllipse(in: ballRect)
ctx.clip()

let ballColors = [
    CGColor(red: 1.00, green: 0.76, blue: 0.34, alpha: 1.0),
    CGColor(red: 0.96, green: 0.44, blue: 0.10, alpha: 1.0),
    CGColor(red: 0.66, green: 0.20, blue: 0.03, alpha: 1.0)
] as CFArray
if let bGrad = CGGradient(colorsSpace: colorSpace, colors: ballColors, locations: [0.0, 0.52, 1.0]) {
    ctx.drawRadialGradient(
        bGrad,
        startCenter: CGPoint(x: ballCenter.x - ballR * 0.32, y: ballCenter.y + ballR * 0.34),
        startRadius: ballR * 0.08,
        endCenter: ballCenter,
        endRadius: ballR * 1.15,
        options: [.drawsAfterEndLocation]
    )
}

// Rotating basketball seams
ctx.saveGState()
ctx.translateBy(x: ballCenter.x, y: ballCenter.y)
ctx.rotate(by: -0.35)
ctx.setStrokeColor(CGColor(red: 0.24, green: 0.09, blue: 0.03, alpha: 0.88))
ctx.setLineWidth(14)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: -ballR, y: 0)); ctx.addLine(to: CGPoint(x: ballR, y: 0))
ctx.move(to: CGPoint(x: 0, y: -ballR)); ctx.addLine(to: CGPoint(x: 0, y: ballR))
let ribOff = ballR * 0.88
let ribR = ballR * 0.72
ctx.addEllipse(in: CGRect(x: -ribOff - ribR, y: -ribR, width: ribR * 2, height: ribR * 2))
ctx.addEllipse(in: CGRect(x: ribOff - ribR, y: -ribR, width: ribR * 2, height: ribR * 2))
ctx.strokePath()
ctx.restoreGState()

// Glossy highlight on basketball
ctx.saveGState()
ctx.translateBy(x: ballCenter.x - ballR * 0.36, y: ballCenter.y + ballR * 0.38)
ctx.rotate(by: .pi / 5)
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.36))
ctx.fillEllipse(in: CGRect(x: -ballR * 0.26, y: -ballR * 0.14, width: ballR * 0.52, height: ballR * 0.28))
ctx.restoreGState()

ctx.restoreGState() // end ball clip

// Ball outline
ctx.setStrokeColor(CGColor(red: 0.30, green: 0.11, blue: 0.02, alpha: 0.90))
ctx.setLineWidth(10)
ctx.strokeEllipse(in: ballRect)

// 8. Cute miniature keycap badge in bottom-left ("⌘") hinting keyboard-driven hoops!
let keyRect = CGRect(x: 175, y: 175, width: 158, height: 142)
let keyPath = CGPath(roundedRect: keyRect, cornerWidth: 32, cornerHeight: 32, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 18, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
ctx.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.99, alpha: 0.96))
ctx.addPath(keyPath)
ctx.fillPath()
ctx.restoreGState()

ctx.setStrokeColor(CGColor(red: 0.78, green: 0.82, blue: 0.90, alpha: 1.0))
ctx.setLineWidth(8)
ctx.addPath(keyPath)
ctx.strokePath()

// Inner keycap top surface
let keyTop = CGRect(x: 190, y: 198, width: 128, height: 106)
let keyTopPath = CGPath(roundedRect: keyTop, cornerWidth: 22, cornerHeight: 22, transform: nil)
ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
ctx.addPath(keyTopPath)
ctx.fillPath()

// Draw "K" / "⌘" on keycap using NSGraphicsContext
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
let keyAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 64, weight: .bold),
    .foregroundColor: NSColor(calibratedRed: 0.16, green: 0.25, blue: 0.48, alpha: 1.0)
]
let keyStr = NSAttributedString(string: "⌘", attributes: keyAttrs)
let kSize = keyStr.size()
keyStr.draw(at: CGPoint(x: keyTop.midX - kSize.width / 2, y: keyTop.midY - kSize.height / 2 + 2))
NSGraphicsContext.restoreGraphicsState()

// Subtle inner glass rim highlight around the whole macOS icon
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.26))
ctx.setLineWidth(6)
ctx.addPath(iconPath)
ctx.strokePath()

ctx.restoreGState() // end icon clip

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to make image")
}

let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon_1024.png"
try pngData.write(to: URL(fileURLWithPath: outPath))
print("Generated icon PNG at \(outPath)")
