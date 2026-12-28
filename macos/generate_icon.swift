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

    let inset = s * 0.098
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let squircle = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Subtle elevation shadow
    ctx.saveGState()
    if size >= 64 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.018),
            blur: s * 0.044,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.30)
        )
    }
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1)) // Carbon #141416
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient: Carbon (#141416) -> Crimson (#B51D40)
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let gradColors = [
        CGColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 1.0), // #141416
        CGColor(red: 0.38, green: 0.075, blue: 0.145, alpha: 1.0),
        CGColor(red: 0.710, green: 0.114, blue: 0.251, alpha: 1.0), // #B51D40
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 0.56, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.midX, y: rect.minY),
            end: CGPoint(x: rect.midX, y: rect.maxY),
            options: []
        )
    }

    // Subtle optical top sheen
    let glowColors = [
        CGColor(red: 1.0, green: 0.96, blue: 0.96, alpha: 0.16),
        CGColor(red: 1.0, green: 0.96, blue: 0.96, alpha: 0.0),
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: rect.minX + rect.width * 0.32, y: rect.maxY - rect.height * 0.14),
            startRadius: 0,
            endCenter: CGPoint(x: rect.minX + rect.width * 0.32, y: rect.maxY - rect.height * 0.14),
            endRadius: rect.width * 0.72,
            options: []
        )
    }

    // Inner hairline rim
    ctx.addPath(squircle)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Signature motif: notched Swiss ticket silhouette framing a minimalist doorway arch
    let tw = rect.width * 0.54
    let th = rect.height * 0.62
    let tx = rect.midX - tw / 2.0
    let ty = rect.midY - th / 2.0
    let tr = tw * 0.16
    let nr = tw * 0.115
    let ny = ty + th * 0.34

    let ticket = CGMutablePath()
    ticket.move(to: CGPoint(x: tx + tr, y: ty))
    ticket.addLine(to: CGPoint(x: tx + tw - tr, y: ty))
    ticket.addArc(center: CGPoint(x: tx + tw - tr, y: ty + tr), radius: tr, startAngle: -.pi / 2, endAngle: 0, clockwise: false)
    ticket.addLine(to: CGPoint(x: tx + tw, y: ny - nr))
    ticket.addArc(center: CGPoint(x: tx + tw, y: ny), radius: nr, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
    ticket.addLine(to: CGPoint(x: tx + tw, y: ty + th - tr))
    ticket.addArc(center: CGPoint(x: tx + tw - tr, y: ty + th - tr), radius: tr, startAngle: 0, endAngle: .pi / 2, clockwise: false)
    ticket.addLine(to: CGPoint(x: tx + tr, y: ty + th))
    ticket.addArc(center: CGPoint(x: tx + tr, y: ty + th - tr), radius: tr, startAngle: .pi / 2, endAngle: .pi, clockwise: false)
    ticket.addLine(to: CGPoint(x: tx, y: ny + nr))
    ticket.addArc(center: CGPoint(x: tx, y: ny), radius: nr, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    ticket.addLine(to: CGPoint(x: tx, y: ty + tr))
    ticket.addArc(center: CGPoint(x: tx + tr, y: ty + tr), radius: tr, startAngle: .pi, endAngle: -.pi / 2, clockwise: false)
    ticket.closeSubpath()

    // Paper (#F3F3F0) tactile ticket body
    ctx.saveGState()
    if size >= 64 {
        ctx.setShadow(
            offset: CGSize(width: 0, height: -s * 0.014),
            blur: s * 0.032,
            color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28)
        )
    }
    ctx.addPath(ticket)
    ctx.setFillColor(CGColor(red: 0.953, green: 0.953, blue: 0.941, alpha: 0.98)) // #F3F3F0
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle crimson doorway arch cutout/glyph inside upper ticket body
    let archW = tw * 0.42
    let archH = th * 0.36
    let archBaseY = ny + th * 0.105
    let archR = archW / 2.0
    let archSpringY = archBaseY + archH - archR

    let arch = CGMutablePath()
    arch.move(to: CGPoint(x: rect.midX - archR, y: archBaseY))
    arch.addLine(to: CGPoint(x: rect.midX - archR, y: archSpringY))
    arch.addArc(
        center: CGPoint(x: rect.midX, y: archSpringY),
        radius: archR,
        startAngle: .pi,
        endAngle: 0,
        clockwise: true
    )
    arch.addLine(to: CGPoint(x: rect.midX + archR, y: archBaseY))
    arch.closeSubpath()

    ctx.saveGState()
    ctx.addPath(arch)
    ctx.setFillColor(CGColor(red: 0.710, green: 0.114, blue: 0.251, alpha: 1.0)) // #B51D40
    ctx.fillPath()

    // Perforation line aligned cleanly with the notches
    ctx.setStrokeColor(CGColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 0.22))
    ctx.setLineWidth(max(1.0, s * 0.013))
    ctx.setLineCap(.round)
    let dash = max(2.0, s * 0.025)
    ctx.setLineDash(phase: 0, lengths: [dash, dash * 1.4])
    ctx.move(to: CGPoint(x: tx + nr + tw * 0.06, y: ny))
    ctx.addLine(to: CGPoint(x: tx + tw - nr - tw * 0.06, y: ny))
    ctx.strokePath()

    // Minimalist geometric Swiss bar in lower stub
    ctx.setLineDash(phase: 0, lengths: [])
    let stubY = ty + th * 0.14
    let stubBarW = tw * 0.42
    let stubBarH = max(1.8, th * 0.048)
    let stubBar = CGPath(
        roundedRect: CGRect(x: rect.midX - stubBarW / 2.0, y: stubY, width: stubBarW, height: stubBarH),
        cornerWidth: stubBarH / 2.0,
        cornerHeight: stubBarH / 2.0,
        transform: nil
    )
    ctx.addPath(stubBar)
    ctx.setFillColor(CGColor(red: 0.078, green: 0.078, blue: 0.086, alpha: 0.22))
    ctx.fillPath()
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
