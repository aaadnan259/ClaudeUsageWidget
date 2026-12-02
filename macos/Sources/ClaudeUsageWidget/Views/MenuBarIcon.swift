import AppKit
import UsageCore

/// The menu bar ring: a simplified form of the app icon. The arc is the session %.
///
/// - Normal use: a monochrome template image, so macOS tints it for light and dark menu
///   bars like any system icon.
/// - From 75% (amber) and 90% (red): the arc is coloured, as on Windows.
/// - Stale: a grey ring with a small amber dot, so old numbers never look live.
/// - No data: just the empty track.
enum MenuBarIcon {
    static func image(pct: Double?, level: Level, fresh: FreshState) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let stale = fresh == .stale
        let colored = !stale && pct != nil && level != .ok
        let template = !stale && !colored
        let img = NSImage(size: size, flipped: false) { rect in
            let c = NSPoint(x: rect.midX, y: rect.midY)
            let lw: CGFloat = 2.2
            let r = rect.width / 2 - lw / 2 - 0.5
            let track = NSBezierPath()
            track.appendArc(withCenter: c, radius: r, startAngle: 0, endAngle: 360)
            track.lineWidth = lw
            let ink: NSColor = template ? .black : NSColor(white: 0.55, alpha: 1)
            ink.withAlphaComponent(template ? 0.3 : 0.45).setStroke()
            track.stroke()
            if let pct, pct > 0 {
                let f = min(pct, 100) / 100
                let arc = NSBezierPath()
                // from 12 o'clock, clockwise
                arc.appendArc(withCenter: c, radius: r, startAngle: 90, endAngle: 90 - 360 * f, clockwise: true)
                arc.lineWidth = lw
                arc.lineCapStyle = .round
                let color: NSColor
                switch (template, stale, level) {
                case (true, _, _): color = .black
                case (_, true, _): color = NSColor(white: 0.55, alpha: 1)
                case (_, _, .crit): color = NSColor(srgbRed: 0.94, green: 0.27, blue: 0.27, alpha: 1)
                default: color = NSColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1)
                }
                color.setStroke()
                arc.stroke()
            }
            if stale {
                let d: CGFloat = 5.5
                let dot = NSBezierPath(ovalIn: NSRect(x: rect.maxX - d, y: rect.maxY - d, width: d, height: d))
                NSColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1).setFill()
                dot.fill()
            }
            return true
        }
        img.isTemplate = template
        img.accessibilityDescription = pct.map { "Claude session usage \(Fmt.displayPct($0)) percent" } ?? "Claude usage"
        return img
    }
}
