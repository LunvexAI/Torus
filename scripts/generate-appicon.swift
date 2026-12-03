#!/usr/bin/env swift
import Foundation
import AppKit

/// 生成原生 macOS Squircle 风格 Torus 应用图标 (Config/AppIcon.icns)
let rootDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetDir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Torus.iconset")
let outputIcns = rootDir.appendingPathComponent("Config/AppIcon.icns")

try? FileManager.default.removeItem(at: iconsetDir)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func drawIcon(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("Missing CGContext") }

    let s = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: s, y: s)

    // 1. Squircle 背景渐变（中性深石墨底座，匹配 Bento Cockpit 视觉体系）
    let bgRect = CGRect(x: 84, y: 84, width: 856, height: 856)
    let squircle = CGPath(roundedRect: bgRect, cornerWidth: 192, cornerHeight: 192, transform: nil)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [
            NSColor(calibratedRed: 0.118, green: 0.133, blue: 0.165, alpha: 1.0).cgColor,
            NSColor(calibratedRed: 0.067, green: 0.075, blue: 0.094, alpha: 1.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 940), end: CGPoint(x: 512, y: 84), options: [])
    ctx.restoreGState()

    // 外边缘微高光倒角
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    ctx.setLineWidth(6)
    ctx.addPath(squircle)
    ctx.strokePath()

    // 注意：NSBitmapImageRep CGContext 默认为 Y 轴向上 (0 = bottom, 1024 = top)
    let center = CGPoint(x: 512, y: 512)
    let radius: CGFloat = 290
    let pineBright = NSColor(calibratedRed: 0.204, green: 0.827, blue: 0.600, alpha: 1.0) // #34D399
    let pineDeep = NSColor(calibratedRed: 0.020, green: 0.588, blue: 0.412, alpha: 1.0)   // #059669

    // 2. 对称 OmniRing 连续上弧（Y-up 下左端 215° 顺时针经顶部 90° 至右端 -35°）
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(44)
    ctx.setLineCap(.round)
    ctx.beginPath()
    ctx.addArc(center: center, radius: radius, startAngle: 215 * .pi / 180, endAngle: -35 * .pi / 180, clockwise: true)
    ctx.strokePath()

    // 渐变活跃上弧（clip stroke 后绘制冷杉翠绿渐变）
    ctx.saveGState()
    ctx.beginPath()
    ctx.addArc(center: center, radius: radius, startAngle: 215 * .pi / 180, endAngle: -35 * .pi / 180, clockwise: true)
    ctx.setLineWidth(44)
    ctx.setLineCap(.round)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let arcGrad = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [pineDeep.cgColor, pineBright.cgColor] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(arcGrad, start: CGPoint(x: 220, y: 760), end: CGPoint(x: 804, y: 340), options: [])
    ctx.restoreGState()

    // 3. 中心对称 Wi-Fi 留白标志（Y-up 坐标）
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.setLineCap(.round)
    let wifiPivot = CGPoint(x: 512, y: 428)
    for (r, lw) in [(168.0, 38.0), (108.0, 36.0)] as [(CGFloat, CGFloat)] {
        ctx.beginPath()
        ctx.addArc(center: wifiPivot, radius: r, startAngle: 135 * .pi / 180, endAngle: 45 * .pi / 180, clockwise: true)
        ctx.setLineWidth(lw)
        ctx.strokePath()
    }
    ctx.setFillColor(pineBright.cgColor)
    ctx.fillEllipse(in: CGRect(x: 512 - 26, y: 458 - 26, width: 52, height: 52))

    // 4. 底部 4 颗镜像对称微圆点（Y-up: 正下为 270°，对称角 [241.5, 260.5, 279.5, 298.5]）
    let dotAngles: [CGFloat] = [241.5, 260.5, 279.5, 298.5]
    for (idx, degAngle) in dotAngles.enumerated() {
        let rad = degAngle * .pi / 180
        let dx = center.x + radius * cos(rad)
        let dy = center.y + radius * sin(rad)
        let dotR: CGFloat = 25
        ctx.setFillColor(idx < 3 ? NSColor.white.withAlphaComponent(0.95).cgColor : NSColor.white.withAlphaComponent(0.28).cgColor)
        ctx.fillEllipse(in: CGRect(x: dx - dotR, y: dy - dotR, width: dotR * 2, height: dotR * 2))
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
print("Generated \(outputIcns.path)")
