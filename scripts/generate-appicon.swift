#!/usr/bin/env swift
import Foundation
import AppKit
import CoreGraphics

/// 使用纯矢量 CoreGraphics 直接生成原生 macOS 超椭圆高对比 X1-C 图标：
/// - `Config/AppIcon.icns`（全尺寸 iconset 矢量直出，零位图二次插值模糊）
/// - `docs/assets/torus-icon.png`（512x512 README 展示图）
let rootDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Torus.iconset")
let outputIcns = rootDir.appendingPathComponent("Config/AppIcon.icns")
let outputPreviewPng = rootDir.appendingPathComponent("docs/assets/torus-icon.png")

try? FileManager.default.removeItem(at: iconsetDir)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

private func makeRGBColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a).cgColor
}

private func hexColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return makeRGBColor(r, g, b, alpha)
}

private func roundedSquirclePath(rect: CGRect, radius: CGFloat) -> CGPath {
    let x = rect.minX
    let y = rect.minY
    let w = rect.width
    let h = rect.height
    let r = min(radius, min(w, h) * 0.5)
    let k: CGFloat = 1.28195
    let ext = min(r * k, min(w, h) * 0.5)

    let path = CGMutablePath()
    path.move(to: CGPoint(x: x + ext, y: y + h))
    path.addLine(to: CGPoint(x: x + w - ext, y: y + h))
    path.addCurve(
        to: CGPoint(x: x + w, y: y + h - ext),
        control1: CGPoint(x: x + w - ext * 0.35, y: y + h),
        control2: CGPoint(x: x + w, y: y + h - ext * 0.35)
    )
    path.addLine(to: CGPoint(x: x + w, y: y + ext))
    path.addCurve(
        to: CGPoint(x: x + w - ext, y: y),
        control1: CGPoint(x: x + w, y: y + ext * 0.35),
        control2: CGPoint(x: x + w - ext * 0.35, y: y)
    )
    path.addLine(to: CGPoint(x: x + ext, y: y))
    path.addCurve(
        to: CGPoint(x: x, y: y + ext),
        control1: CGPoint(x: x + ext * 0.35, y: y),
        control2: CGPoint(x: x, y: y + ext * 0.35)
    )
    path.addLine(to: CGPoint(x: x, y: y + h - ext))
    path.addCurve(
        to: CGPoint(x: x + ext, y: y + h),
        control1: CGPoint(x: x, y: y + h - ext * 0.35),
        control2: CGPoint(x: x + ext * 0.35, y: y + h)
    )
    path.closeSubpath()
    return path
}

private func addHalfBracketPath(
    to path: CGMutablePath,
    isLeft: Bool,
    cx: CGFloat,
    cy: CGFloat,
    halfW: CGFloat,
    halfH: CGFloat,
    gapHalf: CGFloat,
    cornerR: CGFloat
) {
    let dir: CGFloat = isLeft ? -1.0 : 1.0
    let outerX = cx + dir * halfW
    let tipX = cx + dir * gapHalf
    let topY = cy + halfH
    let botY = cy - halfH

    path.move(to: CGPoint(x: tipX, y: topY))
    path.addArc(
        tangent1End: CGPoint(x: outerX, y: topY),
        tangent2End: CGPoint(x: outerX, y: cy),
        radius: cornerR
    )
    path.addArc(
        tangent1End: CGPoint(x: outerX, y: botY),
        tangent2End: CGPoint(x: tipX, y: botY),
        radius: cornerR
    )
    path.addLine(to: CGPoint(x: tipX, y: botY))
}

private func makeSymmetricBracketsStrokePath(
    cx: CGFloat,
    cy: CGFloat,
    halfW: CGFloat,
    halfH: CGFloat,
    topBotGapHalf: CGFloat,
    cornerR: CGFloat,
    lineWidth: CGFloat
) -> CGPath {
    let raw = CGMutablePath()
    addHalfBracketPath(to: raw, isLeft: true, cx: cx, cy: cy, halfW: halfW, halfH: halfH, gapHalf: topBotGapHalf, cornerR: cornerR)
    addHalfBracketPath(to: raw, isLeft: false, cx: cx, cy: cy, halfW: halfW, halfH: halfH, gapHalf: topBotGapHalf, cornerR: cornerR)
    return raw.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
}

private func makeRoundedLightningBoltPath(cx: CGFloat, cy: CGFloat, height: CGFloat) -> CGPath {
    let w = height * 0.72
    let raw = CGMutablePath()
    raw.move(to: CGPoint(x: cx + w * 0.13, y: cy + height * 0.45))
    raw.addLine(to: CGPoint(x: cx - w * 0.44, y: cy - height * 0.04))
    raw.addLine(to: CGPoint(x: cx - w * 0.03, y: cy - height * 0.04))
    raw.addLine(to: CGPoint(x: cx - w * 0.16, y: cy - height * 0.45))
    raw.addLine(to: CGPoint(x: cx + w * 0.44, y: cy + height * 0.04))
    raw.addLine(to: CGPoint(x: cx + w * 0.03, y: cy + height * 0.04))
    raw.closeSubpath()

    let strokePad = raw.copy(strokingWithWidth: 12.0, lineCap: .round, lineJoin: .round, miterLimit: 4)
    if let unified = raw.union(strokePad) as CGPath? {
        return unified
    }
    return raw
}

private func makeWifiArcsStrokePath(cx: CGFloat, dotY: CGFloat, arcSpacing: CGFloat, lineWidth: CGFloat) -> CGPath {
    let angleRad = 44.0 * CGFloat.pi / 180.0
    let startAngle = CGFloat.pi * 0.5 - angleRad
    let endAngle = CGFloat.pi * 0.5 + angleRad

    let arcs = CGMutablePath()
    for i in 1...2 {
        let r = arcSpacing * CGFloat(i)
        let center = CGPoint(x: cx, y: dotY)
        arcs.move(to: CGPoint(x: center.x + r * cos(startAngle), y: center.y + r * sin(startAngle)))
        arcs.addArc(center: center, radius: r, startAngle: startAngle, endAngle: endAngle, clockwise: false)
    }
    return arcs.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
}

private func fillPathWithVerticalGradient(
    in ctx: CGContext,
    path: CGPath,
    topColor: CGColor,
    midColor: CGColor?,
    bottomColor: CGColor
) {
    let bounds = path.boundingBox
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let colors: [CGColor]
    let locs: [CGFloat]
    if let midColor {
        colors = [topColor, midColor, bottomColor]
        locs = [0.0, 0.5, 1.0]
    } else {
        colors = [topColor, bottomColor]
        locs = [0.0, 1.0]
    }
    guard let grad = CGGradient(colorsSpace: srgb, colors: colors as CFArray, locations: locs) else { return }
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: bounds.midX, y: bounds.maxY),
        end: CGPoint(x: bounds.midX, y: bounds.minY),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    ctx.restoreGState()
}

private func drawSculptedGlassGlyph(in ctx: CGContext, path: CGPath) {
    let topColor = hexColor(0xFFFFFF)
    let midColor = hexColor(0xEFF8FF)
    let bottomColor = hexColor(0xCBEAFF)
    let shadowColor = makeRGBColor(0.0, 0.11, 0.56, 0.36)
    let tightShadowColor = makeRGBColor(0.0, 0.08, 0.44, 0.52)
    let innerBevelTint = makeRGBColor(0.22, 0.64, 1.0, 0.44)
    let ridgeColor = makeRGBColor(1, 1, 1, 0.76)
    let rimColor = makeRGBColor(1, 1, 1, 0.94)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -20), blur: 32, color: shadowColor)
    ctx.setFillColor(bottomColor)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -9), blur: 13, color: tightShadowColor)
    ctx.setFillColor(bottomColor)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()

    fillPathWithVerticalGradient(in: ctx, path: path, topColor: topColor, midColor: midColor, bottomColor: bottomColor)

    let bounds = path.boundingBox.insetBy(dx: -44, dy: -44)
    let outerBoundary = CGMutablePath()
    outerBoundary.addRect(bounds)
    outerBoundary.addPath(path)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.setShadow(offset: CGSize(width: -3, height: 6), blur: 10, color: innerBevelTint)
    ctx.setFillColor(makeRGBColor(1, 1, 1, 1))
    ctx.addPath(outerBoundary)
    ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.translateBy(x: 0, y: 3.0)
    ctx.setStrokeColor(ridgeColor)
    ctx.setLineWidth(6.5)
    ctx.addPath(path)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.setStrokeColor(rimColor)
    ctx.setLineWidth(3.2)
    ctx.addPath(path)
    ctx.strokePath()
    ctx.restoreGState()
}

private func drawGlassOrb(in ctx: CGContext, center: CGPoint, radius: CGFloat) {
    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    let orbPath = CGPath(ellipseIn: rect, transform: nil)
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 16, color: makeRGBColor(0.0, 0.10, 0.48, 0.48))
    ctx.setFillColor(hexColor(0xD2EDFF))
    ctx.addPath(orbPath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(orbPath)
    ctx.clip()

    let colors: [CGColor] = [
        makeRGBColor(1.0, 1.0, 1.0, 1.0),
        makeRGBColor(0.89, 0.96, 1.0, 1.0),
        makeRGBColor(0.72, 0.89, 1.0, 1.0)
    ]
    if let grad = CGGradient(colorsSpace: srgb, colors: colors as CFArray, locations: [0.0, 0.56, 1.0]) {
        let lightCenter = CGPoint(x: center.x - radius * 0.28, y: center.y + radius * 0.32)
        ctx.drawRadialGradient(
            grad,
            startCenter: lightCenter,
            startRadius: 0,
            endCenter: center,
            endRadius: radius * 1.12,
            options: [.drawsAfterEndLocation]
        )
    }

    let specRect = CGRect(
        x: center.x - radius * 0.42,
        y: center.y + radius * 0.14,
        width: radius * 0.60,
        height: radius * 0.40
    )
    ctx.setFillColor(makeRGBColor(1, 1, 1, 0.86))
    ctx.fillEllipse(in: specRect)

    ctx.setStrokeColor(makeRGBColor(1, 1, 1, 0.90))
    ctx.setLineWidth(2.4)
    ctx.addPath(orbPath)
    ctx.strokePath()
    ctx.restoreGState()
}

private func drawPolarRadarBackdrop(in ctx: CGContext, bgRect: CGRect) {
    let cx = bgRect.midX
    let cy = bgRect.midY
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    // X1-C 极坐标斜轴雷达弧（2 圈同心信号圆随前景放大 ~14% + 两条 45° 对角斜轴 + 中心避让淡出）
    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for (idx, r) in [CGFloat(266), CGFloat(412)].enumerated() {
        ctx.setStrokeColor(makeRGBColor(0.72, 0.94, 1.0, idx == 0 ? 0.22 : 0.26))
        ctx.setLineWidth(3.2)
        ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }
    ctx.setStrokeColor(makeRGBColor(0.72, 0.94, 1.0, 0.22))
    ctx.setLineWidth(3.0)
    ctx.move(to: CGPoint(x: bgRect.minX, y: bgRect.minY))
    ctx.addLine(to: CGPoint(x: bgRect.maxX, y: bgRect.maxY))
    ctx.move(to: CGPoint(x: bgRect.minX, y: bgRect.maxY))
    ctx.addLine(to: CGPoint(x: bgRect.maxX, y: bgRect.minY))
    ctx.strokePath()

    ctx.setBlendMode(.destinationOut)
    if let clearGrad = CGGradient(
        colorsSpace: srgb,
        colors: [makeRGBColor(1, 1, 1, 0.85), makeRGBColor(1, 1, 1, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        let center = CGPoint(x: cx, y: cy)
        ctx.drawRadialGradient(clearGrad, startCenter: center, startRadius: 0, endCenter: center, endRadius: 190, options: [])
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // 顶部光学柔和反光
    if let topGlow = CGGradient(
        colorsSpace: srgb,
        colors: [makeRGBColor(1, 1, 1, 0.15), makeRGBColor(1, 1, 1, 0.0)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        let center = CGPoint(x: bgRect.midX - 60, y: bgRect.maxY - 40)
        ctx.drawRadialGradient(topGlow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 560, options: [.drawsAfterEndLocation])
    }
}

private func drawSquircleGlassRim(
    in ctx: CGContext,
    bgRect: CGRect,
    squirclePath: CGPath,
    topAlpha: CGFloat,
    bottomAlpha: CGFloat,
    lineWidth: CGFloat
) {
    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let stroked = squirclePath.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 4)
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()
    ctx.addPath(stroked)
    ctx.clip()
    if let grad = CGGradient(
        colorsSpace: srgb,
        colors: [
            makeRGBColor(0.86, 0.98, 1.0, topAlpha),
            makeRGBColor(1, 1, 1, bottomAlpha * 0.75),
            makeRGBColor(1, 1, 1, bottomAlpha)
        ] as CFArray,
        locations: [0.0, 0.42, 1.0]
    ) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: bgRect.midX, y: bgRect.maxY),
            end: CGPoint(x: bgRect.midX, y: bgRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    ctx.restoreGState()
}

func drawIcon(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        fatalError("Missing CGContext")
    }
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let s = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: s, y: s)

    let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let bgRect = CGRect(x: 84, y: 84, width: 856, height: 856)
    let squirclePath = roundedSquirclePath(rect: bgRect, radius: 192)

    // 1. 柔和外投影
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -18),
        blur: 32,
        color: makeRGBColor(0.01, 0.06, 0.26, 0.30)
    )
    ctx.setFillColor(hexColor(0x148EFF))
    ctx.addPath(squirclePath)
    ctx.fillPath()
    ctx.restoreGState()

    // 2. 苹果蓝垂直渐变 + X1-C 极坐标斜轴雷达弧
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let bgColors = [hexColor(0x00A9FF), hexColor(0x148EFF), hexColor(0x2672FF)]
    if let grad = CGGradient(colorsSpace: srgb, colors: bgColors as CFArray, locations: [0.0, 0.50, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: bgRect.midX, y: bgRect.maxY),
            end: CGPoint(x: bgRect.midX, y: bgRect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    drawPolarRadarBackdrop(in: ctx, bgRect: bgRect)
    ctx.restoreGState()

    drawSquircleGlassRim(in: ctx, bgRect: bgRect, squirclePath: squirclePath, topAlpha: 0.72, bottomAlpha: 0.22, lineWidth: 6.5)

    // 3. 四向对称 3D 雕塑纯白玻璃前景（整体放大 ~14%，收紧边缘蓝色留白）
    let cx: CGFloat = 512.0
    let cy: CGFloat = 512.0
    let bracketHalfW: CGFloat = 318.0
    let bracketHalfH: CGFloat = 312.0
    let gapHalf: CGFloat = 182.0
    let cornerR: CGFloat = 116.0
    let bracketLineW: CGFloat = 60.0

    let bracketsPath = makeSymmetricBracketsStrokePath(
        cx: cx,
        cy: cy,
        halfW: bracketHalfW,
        halfH: bracketHalfH,
        topBotGapHalf: gapHalf,
        cornerR: cornerR,
        lineWidth: bracketLineW
    )
    let boltPath = makeRoundedLightningBoltPath(cx: cx, cy: cy + bracketHalfH, height: 150.0)

    let wifiDotCenter = CGPoint(x: cx, y: cy - 122.0)
    let wifiArcsPath = makeWifiArcsStrokePath(cx: cx, dotY: wifiDotCenter.y, arcSpacing: 138.0, lineWidth: 60.0)

    drawSculptedGlassGlyph(in: ctx, path: bracketsPath)
    drawSculptedGlassGlyph(in: ctx, path: wifiArcsPath)
    drawGlassOrb(in: ctx, center: wifiDotCenter, radius: 43.0)
    drawSculptedGlassGlyph(in: ctx, path: boltPath)

    for idx in 0..<4 {
        let offset = (CGFloat(idx) - 1.5) * 72.0
        drawGlassOrb(in: ctx, center: CGPoint(x: cx + offset, y: cy - bracketHalfH), radius: 25.5)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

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
    let rep = drawIcon(pixelSize: px)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(filename)")
    }
    try data.write(to: iconsetDir.appendingPathComponent(filename))
    if filename == "icon_512x512.png" {
        try FileManager.default.createDirectory(
            at: outputPreviewPng.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: outputPreviewPng)
    }
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outputIcns.path]
try proc.run()
proc.waitUntilExit()
try? FileManager.default.removeItem(at: iconsetDir)
guard proc.terminationStatus == 0 else {
    fputs("ERROR: iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
print("Generated \(outputIcns.path) and \(outputPreviewPng.path)")
