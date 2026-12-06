// Draws Claudial's macOS app icon into an .iconset folder (then: iconutil -c icns <folder>).
// Two variants with the same geometry as assets/make_icon.py (the Windows icons):
// "dark" (Dark Glass, the default) and "light" (Warm Ceramic).
//
// Usage:
//   swift macos/scripts/make_icon.swift dark  build/AppIcon-Dark.iconset
//   swift macos/scripts/make_icon.swift light build/AppIcon-Light.iconset
import AppKit

let args = CommandLine.arguments
let variant = args.count > 1 ? args[1].lowercased() : "dark"
let out = URL(fileURLWithPath: args.count > 2 ? args[2] : "AppIcon-\(variant).iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: a
    )
}

struct Palette {
    var bgTop, bgBot, track, arcStart, arcEnd, spokeTop, spokeBot: UInt32
    var rimColor: CGColor
    var glowColor: UInt32?
}

let palette: Palette = (variant == "light")
    ? Palette(
        bgTop: 0xFBF9F5, bgBot: 0xEEEAE2,
        track: 0xDFDCD4, arcStart: 0x10B981, arcEnd: 0x14B8A6,
        spokeTop: 0xE47945, spokeBot: 0xCC5E2E,
        rimColor: rgb(0xD4CFC6, 1.0),
        glowColor: nil
    )
    : Palette(
        bgTop: 0x24262E, bgBot: 0x111217,
        track: 0x2E323D, arcStart: 0x4ADE80, arcEnd: 0x2DD4BF,
        spokeTop: 0xF59663, spokeBot: 0xE06D3B,
        rimColor: CGColor(gray: 1, alpha: 36.0 / 255.0),
        glowColor: 0x34D399
    )

struct P { var pad, radius, ringR, ringW, spoke, spokeW, glow, border: CGFloat; var spokes: Int }

func params(_ px: Int) -> P {
    if px <= 20 { return P(pad: 0.03, radius: 0.22, ringR: 0.38, ringW: 0.115, spoke: 0.17, spokeW: 0.105, glow: 0, border: 0.03, spokes: 6) }
    if px <= 32 { return P(pad: 0.04, radius: 0.22, ringR: 0.365, ringW: 0.095, spoke: 0.165, spokeW: 0.072, glow: 0, border: 0.02, spokes: 8) }
    if px <= 64 { return P(pad: 0.04, radius: 0.225, ringR: 0.35, ringW: 0.078, spoke: 0.17, spokeW: 0.056, glow: 0.5, border: 0.014, spokes: 8) }
    // macOS HIG grid margin (~10% each side)
    return P(pad: 0.10, radius: 0.225, ringR: 0.285, ringW: 0.058, spoke: 0.145, spokeW: 0.044, glow: 1.0, border: 0.007, spokes: 8)
}

func render(_ px: Int) -> Data {
    let p = params(px)
    let S = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    let c = CGPoint(x: S / 2, y: S / 2)

    let pad = S * p.pad
    let tile = CGRect(x: pad, y: pad, width: S - 2 * pad, height: S - 2 * pad)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: tile.width * p.radius, cornerHeight: tile.width * p.radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()

    // CoreGraphics y points up: minY = bottom, maxY = top
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(palette.bgBot), rgb(palette.bgTop)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])

    let rr = S * p.ringR, rw = S * p.ringW
    let mid = rr - rw / 2

    // Track ring
    ctx.setStrokeColor(rgb(palette.track))
    ctx.setLineWidth(rw)
    ctx.addArc(center: c, radius: mid, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()

    // 260-degree progress arc from 12 o'clock clockwise
    let arcPath = CGMutablePath()
    arcPath.addArc(center: c, radius: mid, startAngle: .pi / 2, endAngle: .pi / 2 - 260 * .pi / 180, clockwise: true)
    let strokedArc = arcPath.copy(strokingWithWidth: rw, lineCap: .round, lineJoin: .round, miterLimit: 1)

    if let glowHex = palette.glowColor, p.glow > 0 {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: S * 0.055, color: rgb(glowHex, 0.42 * p.glow))
        ctx.addPath(strokedArc)
        ctx.setFillColor(rgb(palette.arcStart))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(strokedArc)
    ctx.clip()
    let arcGrad = CGGradient(colorsSpace: cs, colors: [rgb(palette.arcEnd), rgb(palette.arcStart)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(arcGrad, start: CGPoint(x: c.x - rr, y: c.y - rr), end: CGPoint(x: c.x + rr, y: c.y + rr), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // 8-spoke (or 6-spoke at <=20px) warm terracotta spark
    let L = S * p.spoke, sw = S * p.spokeW
    let spokes = CGMutablePath()
    let step = 360.0 / Double(p.spokes)
    for i in 0..<(p.spokes / 2) {
        let a = CGFloat(Double(i) * step) * .pi / 180
        let dx = L * sin(a), dy = L * cos(a)
        spokes.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
        spokes.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
    }
    ctx.saveGState()
    ctx.addPath(spokes.copy(strokingWithWidth: sw, lineCap: .round, lineJoin: .round, miterLimit: 1))
    ctx.clip()
    let orange = CGGradient(colorsSpace: cs, colors: [rgb(palette.spokeBot), rgb(palette.spokeTop)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(orange, start: CGPoint(x: 0, y: c.y - L), end: CGPoint(x: 0, y: c.y + L), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    ctx.restoreGState()

    // Hairline rim highlight
    if p.border > 0 {
        ctx.addPath(tilePath)
        ctx.setStrokeColor(palette.rimColor)
        ctx.setLineWidth(max(1, S * p.border))
        ctx.strokePath()
    }

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try render(pt * scale).write(to: out.appendingPathComponent(name))
    }
}
print("wrote \(out.path) (\(variant))")
