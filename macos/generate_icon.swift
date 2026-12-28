import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int, outputURL: URL) throws {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "icon", code: 1)
    }

    // macOS standard icon inset (~10% padding) and rounded squircle
    let inset = s * 0.098
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Subtle soft drop shadow for full-size assets
    ctx.saveGState()
    if size >= 64 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.018),
            blur: s * 0.045,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        )
    }
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.14, green: 0.04, blue: 0.06, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for gradient + inner highlight
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let gradColors = [
        CGColor(red: 0.13, green: 0.04, blue: 0.06, alpha: 1.0), // Deep obsidian-crimson base
        CGColor(red: 0.42, green: 0.08, blue: 0.15, alpha: 1.0), // Rich mid crimson
        CGColor(red: 0.61, green: 0.12, blue: 0.21, alpha: 1.0), // Refined deep crimson top
    ] as CFArray
    let gradLocations: [CGFloat] = [0.0, 0.55, 1.0]
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: gradLocations) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.midX, y: rect.minY),
            end: CGPoint(x: rect.midX, y: rect.maxY),
            options: []
        )
    }

    // Subtle radial spotlight from upper-left
    let glowColors = [
        CGColor(red: 1.0, green: 0.85, blue: 0.88, alpha: 0.18),
        CGColor(red: 1.0, green: 0.85, blue: 0.88, alpha: 0.0),
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.maxY - rect.height * 0.20),
            startRadius: 0,
            endCenter: CGPoint(x: rect.minX + rect.width * 0.30, y: rect.maxY - rect.height * 0.20),
            endRadius: rect.width * 0.72,
            options: []
        )
    }

    // Inner hairline border
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Minimalist architectural gate archway + pass bar glyph
    let strokeW = max(1.6, rect.width * 0.076)
    let archW = rect.width * 0.43
    let archH = rect.height * 0.45
    let cx = rect.midX
    let baseY = rect.midY - archH * 0.42
    let topRadius = archW / 2.0
    let archSpringY = baseY + archH - topRadius

    let archPath = CGMutablePath()
    archPath.move(to: CGPoint(x: cx - topRadius, y: baseY))
    archPath.addLine(to: CGPoint(x: cx - topRadius, y: archSpringY))
    archPath.addArc(
        center: CGPoint(x: cx, y: archSpringY),
        radius: topRadius,
        startAngle: .pi,
        endAngle: 0,
        clockwise: true
    )
    archPath.addLine(to: CGPoint(x: cx + topRadius, y: baseY))

    ctx.saveGState()
    if size >= 64 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.010),
            blur: s * 0.025,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        )
    }
    ctx.addPath(archPath)
    ctx.setStrokeColor(CGColor(red: 0.98, green: 0.97, blue: 0.97, alpha: 0.97))
    ctx.setLineWidth(strokeW)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()

    // Subtle rising chevron inside the gate representing an approved pass going out
    let passY = baseY + archH * 0.30
    let armX = archW * 0.16
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: cx - armX, y: passY - armX * 0.32))
    arrow.addLine(to: CGPoint(x: cx, y: passY + armX * 0.85))
    arrow.addLine(to: CGPoint(x: cx + armX, y: passY - armX * 0.32))
    ctx.addPath(arrow)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 0.90, blue: 0.92, alpha: 0.92))
    ctx.setLineWidth(max(1.2, strokeW * 0.68))
    ctx.strokePath()

    // Ground threshold line cleanly below the arch feet
    let groundY = baseY - strokeW * 1.15
    let ground = CGMutablePath()
    ground.move(to: CGPoint(x: cx - archW * 0.64, y: groundY))
    ground.addLine(to: CGPoint(x: cx + archW * 0.64, y: groundY))
    ctx.addPath(ground)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.34))
    ctx.setLineWidth(max(1.0, strokeW * 0.38))
    ctx.strokePath()
    ctx.restoreGState()

    guard let image = ctx.makeImage() else {
        throw NSError(domain: "icon", code: 2)
    }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "icon", code: 3)
    }
    try png.write(to: outputURL)
}

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "/tmp/Gatepass.iconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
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

for (name, px) in specs {
    try renderIcon(size: px, outputURL: outDir.appendingPathComponent(name))
}
print("Generated iconset at \(outDir.path)")
