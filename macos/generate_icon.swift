import AppKit
import CoreGraphics
import Foundation

/// Gatepass V5 — Glass Transit icon: translucent chromatic optical glass ticket
/// with a subtly detaching perforated stub.
func drawNotchedHalfTicket(
    in ctx: CGContext,
    rect: CGRect,
    corner: CGFloat,
    notchRadius: CGFloat,
    notchOnRight: Bool,
    notchOnLeft: Bool
) -> CGMutablePath {
    let p = CGMutablePath()
    let r = min(corner, min(rect.width, rect.height) * 0.35)
    let nr = notchRadius
    let ny = rect.midY

    p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
    p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: false)
    if notchOnRight {
        p.addLine(to: CGPoint(x: rect.maxX, y: ny - nr))
        p.addArc(center: CGPoint(x: rect.maxX, y: ny), radius: nr, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
    }
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
    p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: false)
    p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
    p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .pi / 2, endAngle: .pi, clockwise: false)
    if notchOnLeft {
        p.addLine(to: CGPoint(x: rect.minX, y: ny + nr))
        p.addArc(center: CGPoint(x: rect.minX, y: ny), radius: nr, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    }
    p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
    p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .pi, endAngle: -.pi / 2, clockwise: false)
    p.closeSubpath()
    return p
}

func renderIcon(size: Int, outputURL: URL) throws {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw NSError(domain: "icon", code: 1)
    }

    // Soft clear atmospheric rounded glass tile (pale frosted sky/botanical optical backdrop)
    let inset = s * 0.098
    let base = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let basePath = CGPath(roundedRect: base, cornerWidth: base.width * 0.225, cornerHeight: base.width * 0.225, transform: nil)

    ctx.saveGState()
    if size >= 64 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.018),
            blur: s * 0.042,
            color: CGColor(red: 0.08, green: 0.14, blue: 0.10, alpha: 0.22)
        )
    }
    ctx.addPath(basePath)
    ctx.setFillColor(CGColor(red: 0.94, green: 0.96, blue: 0.93, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(basePath)
    ctx.clip()

    // Soft chromatic glass light-field gradient (chartreuse-peach-lavender optical refraction)
    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.88, green: 0.93, blue: 0.97, alpha: 1.0), // pale optical blue
            CGColor(red: 0.95, green: 0.96, blue: 0.92, alpha: 1.0), // airy neutral
            CGColor(red: 0.93, green: 0.96, blue: 0.82, alpha: 1.0), // soft chartreuse light
        ] as CFArray,
        locations: [0.0, 0.55, 1.0]
    )!
    ctx.drawLinearGradient(bgGrad, start: CGPoint(x: base.minX, y: base.minY), end: CGPoint(x: base.maxX, y: base.maxY), options: [])

    // Subtle warm peach refraction pool lower-left
    let peach = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.98, green: 0.78, blue: 0.70, alpha: 0.55),
            CGColor(red: 0.98, green: 0.78, blue: 0.70, alpha: 0.0),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        peach,
        startCenter: CGPoint(x: base.minX + base.width * 0.22, y: base.minY + base.height * 0.22),
        startRadius: 0,
        endCenter: CGPoint(x: base.minX + base.width * 0.22, y: base.minY + base.height * 0.22),
        endRadius: base.width * 0.65,
        options: []
    )

    // Back layered lavender/indigo ticket silhouette for spatial transit depth
    ctx.saveGState()
    ctx.translateBy(x: base.midX, y: base.midY)
    ctx.rotate(by: -0.14)
    let backRect = CGRect(x: -base.width * 0.30, y: -base.height * 0.19, width: base.width * 0.56, height: base.height * 0.36)
    let backPath = CGPath(roundedRect: backRect, cornerWidth: backRect.height * 0.20, cornerHeight: backRect.height * 0.20, transform: nil)
    ctx.addPath(backPath)
    ctx.setFillColor(CGColor(red: 0.67, green: 0.69, blue: 0.94, alpha: 0.58))
    ctx.fillPath()
    ctx.addPath(backPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.70))
    ctx.setLineWidth(max(1.0, s * 0.008))
    ctx.strokePath()
    ctx.restoreGState()

    // Foreground chartreuse glass ticket body + slightly detached peach-rose stub
    ctx.saveGState()
    ctx.translateBy(x: base.midX - base.width * 0.02, y: base.midY + base.height * 0.02)
    ctx.rotate(by: 0.08)

    let totalW = base.width * 0.68
    let totalH = base.height * 0.42
    let bodyW = totalW * 0.68
    let stubW = totalW * 0.32
    let leftX = -totalW / 2.0
    let botY = -totalH / 2.0
    let nr = totalH * 0.125
    let corner = totalH * 0.19

    let mainRect = CGRect(x: leftX, y: botY, width: bodyW, height: totalH)
    let mainPath = drawNotchedHalfTicket(in: ctx, rect: mainRect, corner: corner, notchRadius: nr, notchOnRight: true, notchOnLeft: false)

    if size >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.014), blur: s * 0.032, color: CGColor(red: 0.16, green: 0.29, blue: 0.09, alpha: 0.26))
        ctx.addPath(mainPath)
        ctx.setFillColor(CGColor(red: 0.78, green: 0.92, blue: 0.42, alpha: 0.82))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(mainPath)
    ctx.clip()
    let greenGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.65, green: 0.86, blue: 0.36, alpha: 0.88),
            CGColor(red: 0.88, green: 0.97, blue: 0.56, alpha: 0.86),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(greenGrad, start: CGPoint(x: mainRect.minX, y: mainRect.minY), end: CGPoint(x: mainRect.maxX, y: mainRect.maxY), options: [])
    // Minimalist geometric transit bar in deep forest green (#294B17)
    let barW = mainRect.width * 0.52
    let barH = max(2.0, mainRect.height * 0.115)
    let bar = CGPath(roundedRect: CGRect(x: mainRect.minX + mainRect.width * 0.14, y: mainRect.midY + mainRect.height * 0.07, width: barW, height: barH), cornerWidth: barH / 2, cornerHeight: barH / 2, transform: nil)
    ctx.addPath(bar)
    ctx.setFillColor(CGColor(red: 0.161, green: 0.294, blue: 0.090, alpha: 0.92)) // #294B17
    ctx.fillPath()
    let subBar = CGPath(roundedRect: CGRect(x: mainRect.minX + mainRect.width * 0.14, y: mainRect.midY - mainRect.height * 0.19, width: barW * 0.64, height: barH * 0.72), cornerWidth: barH / 2, cornerHeight: barH / 2, transform: nil)
    ctx.addPath(subBar)
    ctx.setFillColor(CGColor(red: 0.161, green: 0.294, blue: 0.090, alpha: 0.45))
    ctx.fillPath()
    ctx.restoreGState()

    // Specular edge rim on ticket body
    ctx.addPath(mainPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.85))
    ctx.setLineWidth(max(1.0, s * 0.011))
    ctx.strokePath()

    // Detached/tilted warm peach-rose stub
    ctx.saveGState()
    let stubOriginX = leftX + bodyW + totalW * 0.045
    let stubRect = CGRect(x: stubOriginX, y: botY - totalH * 0.06, width: stubW, height: totalH)
    ctx.translateBy(x: stubRect.midX, y: stubRect.midY)
    ctx.rotate(by: -0.14)
    ctx.translateBy(x: -stubRect.midX, y: -stubRect.midY)
    let stubPath = drawNotchedHalfTicket(in: ctx, rect: stubRect, corner: corner, notchRadius: nr, notchOnRight: false, notchOnLeft: true)

    if size >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.014), blur: s * 0.030, color: CGColor(red: 0.44, green: 0.17, blue: 0.25, alpha: 0.26))
        ctx.addPath(stubPath)
        ctx.setFillColor(CGColor(red: 0.99, green: 0.76, blue: 0.67, alpha: 0.88))
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(stubPath)
    ctx.clip()
    let stubGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.96, green: 0.66, blue: 0.62, alpha: 0.88),
            CGColor(red: 1.0, green: 0.86, blue: 0.74, alpha: 0.88),
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(stubGrad, start: CGPoint(x: stubRect.minX, y: stubRect.minY), end: CGPoint(x: stubRect.maxX, y: stubRect.maxY), options: [])
    // Minimal north-east arrow dot inside stub (#702C40)
    let dotR = max(1.6, stubRect.width * 0.13)
    ctx.addEllipse(in: CGRect(x: stubRect.midX - dotR, y: stubRect.midY - dotR, width: dotR * 2, height: dotR * 2))
    ctx.setFillColor(CGColor(red: 0.439, green: 0.173, blue: 0.251, alpha: 0.88)) // #702C40
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(stubPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.85))
    ctx.setLineWidth(max(1.0, s * 0.011))
    ctx.strokePath()
    ctx.restoreGState()

    ctx.restoreGState()

    // Outer optical rim
    ctx.addPath(basePath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.75))
    ctx.setLineWidth(max(1.0, s * 0.014))
    ctx.strokePath()
    ctx.restoreGState()

    guard let image = ctx.makeImage() else { throw NSError(domain: "icon", code: 2) }
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "icon", code: 3) }
    try png.write(to: outputURL)
}

let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args.count > 1 ? args[1] : "/tmp/Gatepass.iconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

for (name, px) in [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
] {
    try renderIcon(size: px, outputURL: outDir.appendingPathComponent(name))
}
print("Generated V5 Glass Transit iconset at \(outDir.path)")
