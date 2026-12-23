import AppKit
import CoreGraphics
import Foundation
import SwiftUI

let outputArg = CommandLine.arguments.count >= 2 ? CommandLine.arguments[1] : "Resources"
let outputDirURL = URL(fileURLWithPath: outputArg, isDirectory: true)

let fm = FileManager.default
try fm.createDirectory(at: outputDirURL, withIntermediateDirectories: true)

func makeContinuousSquirclePath(in rect: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

func makeRoundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawRadialGlow(
    in ctx: CGContext,
    colorSpace: CGColorSpace,
    center: CGPoint,
    radius: CGFloat,
    innerColor: CGColor,
    outerColor: CGColor
) {
    let colors = [innerColor, outerColor] as CFArray
    let locs: [CGFloat] = [0.0, 1.0]
    guard let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locs) else { return }
    ctx.drawRadialGradient(
        grad,
        startCenter: center,
        startRadius: 0,
        endCenter: center,
        endRadius: radius,
        options: [.drawsAfterEndLocation]
    )
}

func drawGradientStroke(
    in ctx: CGContext,
    colorSpace: CGColorSpace,
    path: CGPath,
    lineWidth: CGFloat,
    colors: [CGColor],
    locations: [CGFloat],
    start: CGPoint,
    end: CGPoint
) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(lineWidth)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    if let grad = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations) {
        ctx.drawLinearGradient(grad, start: start, end: end, options: [])
    }
    ctx.restoreGState()
}

func makeSparklePath(center: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    for i in 0..<8 {
        let angle = CGFloat(i) * (.pi / 4.0) - (.pi / 2.0)
        let r = (i % 2 == 0) ? outerRadius : innerRadius
        let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        if i == 0 {
            path.move(to: pt)
        } else {
            let prevAngle = CGFloat(i - 1) * (.pi / 4.0) - (.pi / 2.0)
            let midAngle = (angle + prevAngle) / 2.0
            let ctrlR = innerRadius * 0.65
            let ctrl = CGPoint(x: center.x + cos(midAngle) * ctrlR, y: center.y + sin(midAngle) * ctrlR)
            path.addQuadCurve(to: pt, control: ctrl)
        }
    }
    // Close smoothly back to first point
    let lastAngle = 7.0 * (.pi / 4.0) - (.pi / 2.0)
    let midAngle = lastAngle + (.pi / 8.0)
    let ctrlR = innerRadius * 0.65
    let ctrl = CGPoint(x: center.x + cos(midAngle) * ctrlR, y: center.y + sin(midAngle) * ctrlR)
    path.addQuadCurve(to: CGPoint(x: center.x, y: center.y - outerRadius), control: ctrl)
    path.closeSubpath()
    return path
}

func renderMasterIcon(size: Int) -> CGImage {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Could not create CGContext")
    }

    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))

    // Apple macOS icon grid: 824x824 centered inside 1024x1024 canvas
    let inset = s * (100.0 / 1024.0)
    let iconRect = CGRect(x: inset, y: inset, width: s - inset * 2.0, height: s - inset * 2.0)
    let cornerRadius = iconRect.width * (185.0 / 824.0)
    let squircle = makeContinuousSquirclePath(in: iconRect, radius: cornerRadius)

    // 1. Soft Apple-style outer drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * (12.0 / 1024.0)),
        blur: s * (24.0 / 1024.0),
        color: CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.34)
    )
    ctx.setFillColor(CGColor(red: 0.04, green: 0.08, blue: 0.19, alpha: 1.0))
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. Clip everything inside the squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Deep sapphire-to-midnight-teal atmospheric gradient (#0A1530 -> #0E2754 -> #072B44)
    let bgColors = [
        CGColor(red: 0.039, green: 0.082, blue: 0.188, alpha: 1.0),
        CGColor(red: 0.055, green: 0.153, blue: 0.329, alpha: 1.0),
        CGColor(red: 0.027, green: 0.169, blue: 0.267, alpha: 1.0)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
            end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // 3. Soft radial caustic light blooms
    drawRadialGlow(
        in: ctx, colorSpace: colorSpace,
        center: CGPoint(x: iconRect.minX + iconRect.width * 0.18, y: iconRect.maxY - iconRect.height * 0.16),
        radius: iconRect.width * 0.62,
        innerColor: CGColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 0.42), // #38BDF8
        outerColor: CGColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 0.0)
    )
    drawRadialGlow(
        in: ctx, colorSpace: colorSpace,
        center: CGPoint(x: iconRect.maxX - iconRect.width * 0.16, y: iconRect.minY + iconRect.height * 0.20),
        radius: iconRect.width * 0.60,
        innerColor: CGColor(red: 0.388, green: 0.400, blue: 0.945, alpha: 0.42), // #6366F1
        outerColor: CGColor(red: 0.388, green: 0.400, blue: 0.945, alpha: 0.0)
    )
    drawRadialGlow(
        in: ctx, colorSpace: colorSpace,
        center: CGPoint(x: iconRect.midX, y: iconRect.midY + iconRect.height * 0.04),
        radius: iconRect.width * 0.48,
        innerColor: CGColor(red: 0.26, green: 0.86, blue: 0.95, alpha: 0.26),
        outerColor: CGColor(red: 0.26, green: 0.86, blue: 0.95, alpha: 0.0)
    )

    // 4. Recessed back frosted-glass display pane (offset upper-right)
    let backW = s * (430.0 / 1024.0)
    let backH = s * (290.0 / 1024.0)
    let backRect = CGRect(
        x: iconRect.midX - backW / 2.0 + s * (54.0 / 1024.0),
        y: iconRect.midY - backH / 2.0 + s * (56.0 / 1024.0),
        width: backW,
        height: backH
    )
    let backPath = makeRoundedRectPath(backRect, radius: s * (30.0 / 1024.0))

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * (8.0 / 1024.0)),
        blur: s * (20.0 / 1024.0),
        color: CGColor(red: 0.22, green: 0.74, blue: 0.97, alpha: 0.22)
    )
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08))
    ctx.addPath(backPath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(backPath)
    ctx.clip()
    let backFillColors = [
        CGColor(red: 0.88, green: 0.96, blue: 1.0, alpha: 0.24),
        CGColor(red: 0.35, green: 0.78, blue: 0.98, alpha: 0.12),
        CGColor(red: 0.38, green: 0.42, blue: 0.96, alpha: 0.07)
    ] as CFArray
    if let backGrad = CGGradient(colorsSpace: colorSpace, colors: backFillColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            backGrad,
            start: CGPoint(x: backRect.minX, y: backRect.maxY),
            end: CGPoint(x: backRect.maxX, y: backRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    drawGradientStroke(
        in: ctx, colorSpace: colorSpace, path: backPath, lineWidth: s * (2.5 / 1024.0),
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.65),
            CGColor(red: 0.55, green: 0.88, blue: 1.0, alpha: 0.24),
            CGColor(red: 0.72, green: 0.80, blue: 1.0, alpha: 0.10)
        ],
        locations: [0.0, 0.55, 1.0],
        start: CGPoint(x: backRect.minX, y: backRect.maxY),
        end: CGPoint(x: backRect.maxX, y: backRect.minY)
    )

    // 5. Minimalist frosted-glass Studio Display stand (drawn under front display)
    let frontW = s * (488.0 / 1024.0)
    let frontH = s * (332.0 / 1024.0)
    let frontRect = CGRect(
        x: iconRect.midX - frontW / 2.0 - s * (28.0 / 1024.0),
        y: iconRect.midY - frontH / 2.0 - s * (4.0 / 1024.0),
        width: frontW,
        height: frontH
    )

    // Tapered neck
    let neckTopW = s * (58.0 / 1024.0)
    let neckBotW = s * (92.0 / 1024.0)
    let neckTopY = frontRect.minY + s * (16.0 / 1024.0)
    let neckBotY = frontRect.minY - s * (70.0 / 1024.0)
    let neckPath = CGMutablePath()
    neckPath.move(to: CGPoint(x: frontRect.midX - neckTopW / 2.0, y: neckTopY))
    neckPath.addLine(to: CGPoint(x: frontRect.midX + neckTopW / 2.0, y: neckTopY))
    neckPath.addLine(to: CGPoint(x: frontRect.midX + neckBotW / 2.0, y: neckBotY))
    neckPath.addLine(to: CGPoint(x: frontRect.midX - neckBotW / 2.0, y: neckBotY))
    neckPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * (6.0 / 1024.0)),
        blur: s * (14.0 / 1024.0),
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35)
    )
    ctx.addPath(neckPath)
    ctx.clip()
    let neckColors = [
        CGColor(red: 0.65, green: 0.85, blue: 0.98, alpha: 0.25),
        CGColor(red: 0.95, green: 0.98, blue: 1.0, alpha: 0.52),
        CGColor(red: 0.55, green: 0.78, blue: 0.96, alpha: 0.30)
    ] as CFArray
    if let neckGrad = CGGradient(colorsSpace: colorSpace, colors: neckColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            neckGrad,
            start: CGPoint(x: frontRect.midX, y: neckTopY),
            end: CGPoint(x: frontRect.midX, y: neckBotY),
            options: []
        )
    }
    ctx.restoreGState()

    // Base glass pill
    let baseW = s * (164.0 / 1024.0)
    let baseH = s * (20.0 / 1024.0)
    let baseRect = CGRect(
        x: frontRect.midX - baseW / 2.0,
        y: neckBotY - baseH * 0.45,
        width: baseW,
        height: baseH
    )
    let basePath = makeRoundedRectPath(baseRect, radius: baseH / 2.0)

    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * (6.0 / 1024.0)),
        blur: s * (14.0 / 1024.0),
        color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38)
    )
    ctx.setFillColor(CGColor(red: 0.85, green: 0.95, blue: 1.0, alpha: 0.42))
    ctx.addPath(basePath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(basePath)
    ctx.clip()
    let baseColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.72),
        CGColor(red: 0.62, green: 0.88, blue: 1.0, alpha: 0.42),
        CGColor(red: 0.42, green: 0.62, blue: 0.92, alpha: 0.32)
    ] as CFArray
    if let baseGrad = CGGradient(colorsSpace: colorSpace, colors: baseColors, locations: [0.0, 0.45, 1.0]) {
        ctx.drawLinearGradient(
            baseGrad,
            start: CGPoint(x: baseRect.midX, y: baseRect.maxY),
            end: CGPoint(x: baseRect.midX, y: baseRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    drawGradientStroke(
        in: ctx, colorSpace: colorSpace, path: basePath, lineWidth: s * (2.0 / 1024.0),
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.82),
            CGColor(red: 0.6, green: 0.88, blue: 1.0, alpha: 0.30)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: baseRect.midX, y: baseRect.maxY),
        end: CGPoint(x: baseRect.midX, y: baseRect.minY)
    )

    // 6. Front frosted-glass Studio Display
    let frontRadius = s * (34.0 / 1024.0)
    let frontPath = makeRoundedRectPath(frontRect, radius: frontRadius)

    // Drop shadow separating front display from recessed back pane
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -s * (16.0 / 1024.0)),
        blur: s * (28.0 / 1024.0),
        color: CGColor(red: 0.0, green: 0.02, blue: 0.08, alpha: 0.46)
    )
    ctx.setFillColor(CGColor(red: 0.72, green: 0.88, blue: 1.0, alpha: 0.22))
    ctx.addPath(frontPath)
    ctx.fillPath()
    ctx.restoreGState()

    // Outer glass bezel sheen
    ctx.saveGState()
    ctx.addPath(frontPath)
    ctx.clip()
    let bezelColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.36),
        CGColor(red: 0.45, green: 0.82, blue: 1.0, alpha: 0.16),
        CGColor(red: 0.40, green: 0.45, blue: 0.94, alpha: 0.18)
    ] as CFArray
    if let bezelGrad = CGGradient(colorsSpace: colorSpace, colors: bezelColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            bezelGrad,
            start: CGPoint(x: frontRect.minX, y: frontRect.maxY),
            end: CGPoint(x: frontRect.maxX, y: frontRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Screen interior
    let bezelInset = s * (16.0 / 1024.0)
    let screenRect = frontRect.insetBy(dx: bezelInset, dy: bezelInset)
    let screenPath = makeRoundedRectPath(screenRect, radius: frontRadius - bezelInset * 0.72)

    ctx.saveGState()
    ctx.addPath(screenPath)
    ctx.clip()

    // Deep sapphire-teal screen gradient (#0A1E42 -> #14487A)
    let screenColors = [
        CGColor(red: 0.039, green: 0.118, blue: 0.259, alpha: 0.98),
        CGColor(red: 0.065, green: 0.220, blue: 0.420, alpha: 0.98),
        CGColor(red: 0.078, green: 0.282, blue: 0.478, alpha: 0.98)
    ] as CFArray
    if let screenGrad = CGGradient(colorsSpace: colorSpace, colors: screenColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            screenGrad,
            start: CGPoint(x: screenRect.minX, y: screenRect.maxY),
            end: CGPoint(x: screenRect.maxX, y: screenRect.minY),
            options: []
        )
    }

    // Diagonal Pro Display-style luminous prism wave
    let wave = CGMutablePath()
    wave.move(to: CGPoint(x: screenRect.minX - s * 0.02, y: screenRect.minY + screenRect.height * 0.14))
    wave.addCurve(
        to: CGPoint(x: screenRect.maxX + s * 0.02, y: screenRect.minY + screenRect.height * 0.72),
        control1: CGPoint(x: screenRect.minX + screenRect.width * 0.34, y: screenRect.minY + screenRect.height * 0.82),
        control2: CGPoint(x: screenRect.minX + screenRect.width * 0.62, y: screenRect.minY + screenRect.height * 0.16)
    )
    wave.addLine(to: CGPoint(x: screenRect.maxX + s * 0.02, y: screenRect.minY - s * 0.02))
    wave.addLine(to: CGPoint(x: screenRect.minX - s * 0.02, y: screenRect.minY - s * 0.02))
    wave.closeSubpath()

    ctx.saveGState()
    ctx.addPath(wave)
    ctx.clip()
    let waveColors = [
        CGColor(red: 0.18, green: 0.78, blue: 0.99, alpha: 0.72),
        CGColor(red: 0.25, green: 0.52, blue: 0.98, alpha: 0.62),
        CGColor(red: 0.56, green: 0.36, blue: 0.96, alpha: 0.68)
    ] as CFArray
    if let waveGrad = CGGradient(colorsSpace: colorSpace, colors: waveColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            waveGrad,
            start: CGPoint(x: screenRect.minX, y: screenRect.maxY * 0.92),
            end: CGPoint(x: screenRect.maxX, y: screenRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Second translucent ribbon crest for Liquid Glass depth
    let wave2 = CGMutablePath()
    wave2.move(to: CGPoint(x: screenRect.minX - s * 0.02, y: screenRect.minY + screenRect.height * 0.04))
    wave2.addCurve(
        to: CGPoint(x: screenRect.maxX + s * 0.02, y: screenRect.minY + screenRect.height * 0.44),
        control1: CGPoint(x: screenRect.minX + screenRect.width * 0.28, y: screenRect.minY + screenRect.height * 0.56),
        control2: CGPoint(x: screenRect.minX + screenRect.width * 0.68, y: screenRect.minY + screenRect.height * 0.06)
    )
    wave2.addLine(to: CGPoint(x: screenRect.maxX + s * 0.02, y: screenRect.minY - s * 0.02))
    wave2.addLine(to: CGPoint(x: screenRect.minX - s * 0.02, y: screenRect.minY - s * 0.02))
    wave2.closeSubpath()

    ctx.saveGState()
    ctx.addPath(wave2)
    ctx.clip()
    let wave2Colors = [
        CGColor(red: 0.45, green: 0.94, blue: 1.0, alpha: 0.52),
        CGColor(red: 0.36, green: 0.62, blue: 1.0, alpha: 0.30),
        CGColor(red: 0.80, green: 0.48, blue: 1.0, alpha: 0.42)
    ] as CFArray
    if let wave2Grad = CGGradient(colorsSpace: colorSpace, colors: wave2Colors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawLinearGradient(
            wave2Grad,
            start: CGPoint(x: screenRect.minX, y: screenRect.minY + screenRect.height * 0.45),
            end: CGPoint(x: screenRect.maxX, y: screenRect.minY),
            options: []
        )
    }
    ctx.restoreGState()

    // Upper-left glass reflection sheen
    let sheen = CGMutablePath()
    sheen.move(to: CGPoint(x: screenRect.minX, y: screenRect.maxY))
    sheen.addLine(to: CGPoint(x: screenRect.minX + screenRect.width * 0.62, y: screenRect.maxY))
    sheen.addLine(to: CGPoint(x: screenRect.minX + screenRect.width * 0.14, y: screenRect.minY))
    sheen.addLine(to: CGPoint(x: screenRect.minX, y: screenRect.minY))
    sheen.closeSubpath()

    ctx.saveGState()
    ctx.addPath(sheen)
    ctx.clip()
    let sheenColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.02)
    ] as CFArray
    if let sheenGrad = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: screenRect.minX, y: screenRect.maxY),
            end: CGPoint(x: screenRect.minX + screenRect.width * 0.55, y: screenRect.midY),
            options: []
        )
    }
    ctx.restoreGState()

    // Minimalist 4-point optical HiDPI prism sparkle accent inside screen
    let mainSparkleCenter = CGPoint(x: screenRect.minX + screenRect.width * 0.66, y: screenRect.minY + screenRect.height * 0.64)
    let mainSparkle = makeSparklePath(
        center: mainSparkleCenter,
        outerRadius: s * (42.0 / 1024.0),
        innerRadius: s * (12.0 / 1024.0)
    )
    drawRadialGlow(
        in: ctx, colorSpace: colorSpace,
        center: mainSparkleCenter,
        radius: s * (78.0 / 1024.0),
        innerColor: CGColor(red: 0.78, green: 0.96, blue: 1.0, alpha: 0.55),
        outerColor: CGColor(red: 0.78, green: 0.96, blue: 1.0, alpha: 0.0)
    )
    ctx.saveGState()
    ctx.addPath(mainSparkle)
    ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.94))
    ctx.fillPath()
    ctx.restoreGState()

    let smallSparkleCenter = CGPoint(x: screenRect.minX + screenRect.width * 0.54, y: screenRect.minY + screenRect.height * 0.74)
    let smallSparkle = makeSparklePath(
        center: smallSparkleCenter,
        outerRadius: s * (16.0 / 1024.0),
        innerRadius: s * (5.0 / 1024.0)
    )
    ctx.saveGState()
    ctx.addPath(smallSparkle)
    ctx.setFillColor(CGColor(red: 0.85, green: 0.97, blue: 1.0, alpha: 0.85))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.restoreGState() // end screen clip

    // Subtle inner screen border
    drawGradientStroke(
        in: ctx, colorSpace: colorSpace, path: screenPath, lineWidth: s * (1.8 / 1024.0),
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.25),
            CGColor(red: 0.55, green: 0.88, blue: 1.0, alpha: 0.14)
        ],
        locations: [0.0, 1.0],
        start: CGPoint(x: screenRect.minX, y: screenRect.maxY),
        end: CGPoint(x: screenRect.maxX, y: screenRect.minY)
    )

    // Bright top-lit specular glass rim around the front display bezel
    drawGradientStroke(
        in: ctx, colorSpace: colorSpace, path: frontPath, lineWidth: s * (4.0 / 1024.0),
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.92),
            CGColor(red: 0.58, green: 0.90, blue: 1.0, alpha: 0.52),
            CGColor(red: 0.56, green: 0.62, blue: 0.98, alpha: 0.34),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.45)
        ],
        locations: [0.0, 0.38, 0.72, 1.0],
        start: CGPoint(x: frontRect.minX, y: frontRect.maxY),
        end: CGPoint(x: frontRect.maxX, y: frontRect.minY)
    )

    // 7. Crisp inner specular rim highlight around the Apple squircle
    let rimInset = max(1.0, s * (1.5 / 1024.0))
    let innerRect = iconRect.insetBy(dx: rimInset, dy: rimInset)
    let innerSquircle = makeContinuousSquirclePath(in: innerRect, radius: cornerRadius - rimInset)
    drawGradientStroke(
        in: ctx, colorSpace: colorSpace, path: innerSquircle, lineWidth: max(1.0, s * (3.0 / 1024.0)),
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.62),
            CGColor(red: 0.62, green: 0.90, blue: 1.0, alpha: 0.22),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08),
            CGColor(red: 0.48, green: 0.76, blue: 1.0, alpha: 0.26)
        ],
        locations: [0.0, 0.36, 0.72, 1.0],
        start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
        end: CGPoint(x: iconRect.maxX, y: iconRect.minY)
    )

    ctx.restoreGState() // end squircle clip

    guard let result = ctx.makeImage() else {
        fatalError("Could not render master icon image")
    }
    return result
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "build-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try data.write(to: url, options: .atomic)
}

func resize(_ master: CGImage, to pixels: Int) -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Could not create resize CGContext")
    }
    ctx.interpolationQuality = .high
    ctx.draw(master, in: CGRect(x: 0, y: 0, width: CGFloat(pixels), height: CGFloat(pixels)))
    guard let img = ctx.makeImage() else {
        fatalError("Could not resize image")
    }
    return img
}

let master = renderMasterIcon(size: 1024)
let previewURL = outputDirURL.appendingPathComponent("AppIcon-512.png")
try writePNG(resize(master, to: 512), to: previewURL)

let tempIconset = fm.temporaryDirectory.appendingPathComponent("MacDisplay-\(UUID().uuidString).iconset", isDirectory: true)
try fm.createDirectory(at: tempIconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: tempIconset) }

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in entries {
    let img = px == 1024 ? master : resize(master, to: px)
    try writePNG(img, to: tempIconset.appendingPathComponent(filename))
}

let icnsURL = outputDirURL.appendingPathComponent("AppIcon.icns")
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", tempIconset.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fputs("iconutil failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}

print("Generated: \(icnsURL.path)")
print("Preview:   \(previewURL.path)")
