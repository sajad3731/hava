import AppKit
import CoreGraphics
import Foundation

struct IconSpec {
    let isDark: Bool
}

func renderIcon(size: Int, spec: IconSpec) -> NSBitmapImageRep? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )
    guard let rep, let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else {
        return nil
    }

    let s = CGFloat(size)
    let inset = s * 0.08
    let iconRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = iconRect.width * 0.225

    // macOS squircle-like continuous rounded rect
    let bgPath = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors: [CGColor] = spec.isDark
        ? [
            CGColor(red: 0.05, green: 0.14, blue: 0.18, alpha: 1.0),
            CGColor(red: 0.08, green: 0.26, blue: 0.29, alpha: 1.0),
            CGColor(red: 0.11, green: 0.36, blue: 0.34, alpha: 1.0)
        ]
        : [
            CGColor(red: 0.16, green: 0.56, blue: 0.78, alpha: 1.0),
            CGColor(red: 0.20, green: 0.74, blue: 0.68, alpha: 1.0),
            CGColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 1.0)
        ]
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors as CFArray, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
            end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
            options: []
        )
    }

    // Soft atmospheric glow behind the breeze curves
    let glowColor = spec.isDark
        ? CGColor(red: 0.32, green: 0.88, blue: 0.76, alpha: 0.22)
        : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.32)
    if let glow = CGGradient(colorsSpace: colorSpace, colors: [glowColor, CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray, locations: [0, 1]) {
        let center = CGPoint(x: s * 0.52, y: s * 0.54)
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.46, options: [])
    }

    // Glass rim highlight
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: spec.isDark ? 0.20 : 0.42))
    ctx.setLineWidth(max(1.5, s * 0.015))
    ctx.addPath(bgPath)
    ctx.strokePath()

    // Breeze ribbon curves
    let strokeColor = spec.isDark
        ? CGColor(red: 0.82, green: 0.98, blue: 0.94, alpha: 0.95)
        : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
    ctx.setStrokeColor(strokeColor)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // Upper breeze ribbon with seamless tangent spiral curl
    ctx.setLineWidth(max(2.0, s * 0.064))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: s * 0.24, y: s * 0.66))
    ctx.addCurve(
        to: CGPoint(x: s * 0.64, y: s * 0.72),
        control1: CGPoint(x: s * 0.38, y: s * 0.72),
        control2: CGPoint(x: s * 0.52, y: s * 0.72)
    )
    ctx.addArc(
        center: CGPoint(x: s * 0.64, y: s * 0.65),
        radius: s * 0.070,
        startAngle: .pi / 2,
        endAngle: -.pi * 0.65,
        clockwise: true
    )
    ctx.strokePath()

    // Middle breeze wave
    ctx.setLineWidth(max(2.0, s * 0.062))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: s * 0.22, y: s * 0.46))
    ctx.addCurve(
        to: CGPoint(x: s * 0.78, y: s * 0.48),
        control1: CGPoint(x: s * 0.42, y: s * 0.40),
        control2: CGPoint(x: s * 0.58, y: s * 0.54)
    )
    ctx.strokePath()

    // Lower breeze curve with seamless downward curl
    ctx.setLineWidth(max(1.8, s * 0.056))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: s * 0.28, y: s * 0.31))
    ctx.addCurve(
        to: CGPoint(x: s * 0.58, y: s * 0.31),
        control1: CGPoint(x: s * 0.40, y: s * 0.31),
        control2: CGPoint(x: s * 0.49, y: s * 0.31)
    )
    ctx.addArc(
        center: CGPoint(x: s * 0.58, y: s * 0.255),
        radius: s * 0.055,
        startAngle: .pi / 2,
        endAngle: -.pi * 0.75,
        clockwise: true
    )
    ctx.strokePath()

    ctx.restoreGState()
    return rep
}

func savePNG(_ rep: NSBitmapImageRep, to url: URL) throws {
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    try data.write(to: url, options: .atomic)
}

let args = CommandLine.arguments
let outIconsetDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "build/AppIcon.iconset", isDirectory: true)
let variantsDir = URL(fileURLWithPath: args.count > 2 ? args[2] : "Resources", isDirectory: true)

try FileManager.default.createDirectory(at: outIconsetDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: variantsDir, withIntermediateDirectories: true)

let entries: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for entry in entries {
    if let rep = renderIcon(size: entry.px, spec: IconSpec(isDark: false)) {
        try savePNG(rep, to: outIconsetDir.appendingPathComponent(entry.name))
    }
}

if let light512 = renderIcon(size: 512, spec: IconSpec(isDark: false)) {
    try savePNG(light512, to: variantsDir.appendingPathComponent("AppIcon-Light.png"))
}
if let dark512 = renderIcon(size: 512, spec: IconSpec(isDark: true)) {
    try savePNG(dark512, to: variantsDir.appendingPathComponent("AppIcon-Dark.png"))
}
