// Draws the macOS app icon into an .iconset folder (then: iconutil -c icns <folder>).
//
// The design is the one chosen for the app (git cc55ab7, assets/make_icon.py): a charcoal
// rounded square, a six-spoke orange asterisk, and a teal progress ring (~300°) over a dim
// track, with a faint glow at large sizes. Each size is drawn on its own with bolder
// strokes when small, so 16/32 px stay crisp.
//
// Usage: swift macos/scripts/make_icon.swift <out.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

struct P { var pad, radius, ringR, ringW, spoke, spokeW, glow, track, border: CGFloat }

func params(_ px: Int) -> P {
    if px <= 20 { return P(pad: 0.02, radius: 0.20, ringR: 0.40, ringW: 0.12, spoke: 0.155, spokeW: 0.12, glow: 0, track: 0.30, border: 0) }
    if px <= 32 { return P(pad: 0.03, radius: 0.21, ringR: 0.38, ringW: 0.10, spoke: 0.165, spokeW: 0.095, glow: 0, track: 0.26, border: 0) }
    if px <= 64 { return P(pad: 0.04, radius: 0.22, ringR: 0.34, ringW: 0.085, spoke: 0.175, spokeW: 0.075, glow: 0.5, track: 0.22, border: 0.012) }
    // macOS icons leave a margin around the tile (Apple's grid: ~10% each side)
    return P(pad: 0.10, radius: 0.225, ringR: 0.27, ringW: 0.060, spoke: 0.16, spokeW: 0.054, glow: 1.0, track: 0.18, border: 0.006)
}

func render(_ px: Int) -> Data {
    let p = params(px)
    let S = CGFloat(px)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    let c = CGPoint(x: S / 2, y: S / 2)

    // tile with a subtle vertical gradient (CoreGraphics' y axis points up)
    let pad = S * p.pad
    let tile = CGRect(x: pad, y: pad, width: S - 2 * pad, height: S - 2 * pad)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: tile.width * p.radius, cornerHeight: tile.width * p.radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x0B0B0E), rgb(0x1C1C22)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])

    let rr = S * p.ringR, rw = S * p.ringW
    let mid = rr - rw / 2 // stroke centre line
    func drawMarks(glow: Bool) {
        // track
        if !glow {
            ctx.setStrokeColor(rgb(0x35D6B0, p.track))
            ctx.setLineWidth(rw)
            ctx.addArc(center: c, radius: mid, startAngle: 0, endAngle: .pi * 2, clockwise: false)
            ctx.strokePath()
        }
        // teal arc: from 12 o'clock clockwise through 300°
        ctx.setStrokeColor(rgb(0x35D6B0))
        ctx.setLineWidth(rw)
        ctx.setLineCap(.round)
        ctx.addArc(center: c, radius: mid, startAngle: .pi / 2, endAngle: .pi / 2 - 300 * .pi / 180, clockwise: true)
        ctx.strokePath()
        // asterisk: three strokes through the centre, orange gradient top to bottom
        let L = S * p.spoke, sw = S * p.spokeW
        let spokes = CGMutablePath()
        for deg in [0.0, 60, 120] {
            let a = CGFloat(deg) * .pi / 180
            let dx = L * sin(a), dy = L * cos(a)
            spokes.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
            spokes.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
        }
        ctx.saveGState()
        ctx.addPath(spokes.copy(strokingWithWidth: sw, lineCap: .round, lineJoin: .round, miterLimit: 1))
        ctx.clip()
        let orange = CGGradient(colorsSpace: cs, colors: [rgb(0xDC622E), rgb(0xF28F55)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(orange, start: CGPoint(x: 0, y: c.y - L), end: CGPoint(x: 0, y: c.y + L), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    if p.glow > 0 {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: S * 0.07, color: rgb(0x35D6B0, 0.45 * p.glow))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawMarks(glow: true)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }
    drawMarks(glow: false)
    ctx.restoreGState()

    // hairline highlight so the dark tile reads on a dark Dock
    if p.border > 0 {
        ctx.addPath(tilePath)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 30.0 / 255))
        ctx.setLineWidth(max(1, S * p.border))
        ctx.strokePath()
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

// iconset names: icon_<pt>x<pt>[@2x].png
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try render(pt * scale).write(to: out.appendingPathComponent(name))
    }
}
print("wrote \(out.path)")
