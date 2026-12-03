import SwiftUI
import UsageCore

private func accessibilityText(_ row: Row, stale: Bool) -> String {
    "\(row.title): \(row.pending ? "updating after reset" : row.pctText) used. \(row.resetLong)\(stale ? ". Last known value" : "")"
}

private let peakHelp = "Highest weekly % the widget recorded in your previous weekly window (it only records while it is running)."

/// One limit as a 76-point bar row.
struct BarRow: View {
    let t: CardTheme
    let row: Row
    let stale: Bool
    let shown: Bool

    var body: some View {
        let lv = t.level(row.level)
        let grad = stale ? AnyShapeStyle(t.sub)
            : AnyShapeStyle(LinearGradient(colors: [lv.a, lv.b], startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8)))
        let frac = min(max(row.pct, 2), 100) / 100
        let fill = row.pctInt == nil ? 0 : Card.cw * (shown ? frac : 0)
        ZStack(alignment: .topLeading) {
            RowIcon(key: row.key).fill(grad).box(0, 2, 18, 18)
            Text(row.title).font(.card(15, .bold)).box(34, 0, 180, 20)
            Text(row.prevPeak.map { "\(row.sub) · last week \($0)%" } ?? row.sub)
                .font(.card(11.5)).foregroundStyle(t.sub).lineLimit(1)
                .help(row.prevPeak == nil ? "" : peakHelp)
                .box(34, 20, 200, 15.5)
            Text(row.resetLong).font(.card(11)).foregroundStyle(t.sub).box(0, 29, Card.cw, 14.6, .trailing)
            Group {
                if let p = row.pctInt {
                    CountingText(value: shown ? Double(p) : 0) { Text("\($0)%") }
                        .animation(Card.ease(0.9), value: shown)
                } else {
                    Text("—")
                }
            }
            .font(.card(26, .heavy)).foregroundStyle(grad).box(0, 0, Card.cw, 28, .trailing)
            Capsule().fill(t.track).box(0, 54, Card.cw, 8)
            if row.pctInt != nil {
                if stale {
                    Capsule().fill(t.faint).box(0, 54, fill, 8)
                } else {
                    Capsule().fill(lv.glow.opacity(0.2)).box(-2, 52, fill + 4, 12)
                    Capsule().fill(LinearGradient(colors: [lv.a, lv.b], startPoint: .leading, endPoint: .trailing))
                        .box(0, 54, fill, 8)
                }
            }
        }
        .animation(Card.ease(1.1), value: shown)
        .frame(width: Card.cw, height: 76, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(row, stale: stale))
    }
}

/// One limit as a ring with the % inside, its name, and when it resets (179 tall).
struct RingBox: View {
    let t: CardTheme
    let row: Row
    let stale: Bool
    let shown: Bool
    /// The card is on screen (repeating animations may run).
    let animate: Bool

    var body: some View {
        let lv = t.level(row.level)
        let frac = row.pctInt == nil ? 0 : (shown ? min(max(row.pct, 0), 100) / 100 : 0)
        ZStack(alignment: .topLeading) {
            ring(lv, frac).box(19, 9, 102, 102, .center)
            Group {
                if let p = row.pctInt {
                    CountingText(value: shown ? Double(p) : 0) { n in
                        Text("\(n)").font(.card(27, .bold))
                            + Text("%").font(.card(15, .semibold)).foregroundColor(t.fg.opacity(0.8))
                    }
                    .animation(Card.ease(0.9), value: shown)
                } else {
                    Text("—").font(.card(27, .bold))
                }
            }
            .box(0, 0, 140, 120, .center)
            Text(row.title).font(.card(14, .semibold)).box(0, 128, 140, 19, .center)
            Text(row.resetLong).font(.card(11.5)).foregroundStyle(t.sub).lineLimit(1).box(0, 149, 140, 15, .center)
            if let p = row.prevPeak {
                Text("Last week peaked at \(p)%").font(.card(11)).foregroundStyle(t.faint)
                    .help(peakHelp).box(0, 165, 140, 14, .center)
            }
        }
        .frame(width: 140, height: 179, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(row, stale: stale))
    }

    /// 90% and over pulses: alpha 1 → 0.55 → 1 every 1.6 s.
    @ViewBuilder private func ring(_ lv: CardTheme.Level3, _ frac: Double) -> some View {
        if row.pct >= 90, !stale, animate {
            // padded so the 17-point glow isn't clipped by the hosting view
            Pulsing(content: arcs(lv, frac).padding(10))
                .frame(width: 122, height: 122)
                .padding(-10)
        } else {
            arcs(lv, frac)
        }
    }

    private func arcs(_ lv: CardTheme.Level3, _ frac: Double) -> some View {
        ZStack {
            Circle().stroke(t.track, lineWidth: 11)
            if row.pctInt != nil {
                if stale {
                    arc(frac).stroke(t.faint, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                } else {
                    arc(frac).stroke(lv.glow.opacity(0.28), style: StrokeStyle(lineWidth: 17, lineCap: .round))
                    arc(frac).stroke(
                        // top-left to bottom-right on screen, before the -90° turn below
                        LinearGradient(colors: [lv.a, lv.b], startPoint: .topTrailing, endPoint: .bottomLeading),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round))
                }
            }
        }
        .rotationEffect(.degrees(-90)) // start at 12 o'clock
        .animation(Card.ease(1.1), value: shown)
        .frame(width: 102, height: 102)
    }

    private func arc(_ frac: Double) -> some Shape { Circle().trim(from: 0, to: frac) }
}

/// Per-limit icons (24-unit boxes): stopwatch, bar chart, arrow.
struct RowIcon: Shape {
    let key: String

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 24
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        let style = StrokeStyle(lineWidth: 2.2 * k, lineCap: .round)
        var p = Path()
        switch key {
        case "five_hour":
            p.addEllipse(in: CGRect(origin: pt(4, 5), size: CGSize(width: 16 * k, height: 16 * k)))
            p.move(to: pt(12, 13)); p.addLine(to: pt(15, 10))
            p.move(to: pt(9, 2)); p.addLine(to: pt(15, 2))
            return p.strokedPath(style)
        case "seven_day":
            for (x, y, h) in [(4.0, 13.0, 7.0), (10, 9, 11), (16, 5, 15)] {
                p.addRoundedRect(in: CGRect(origin: pt(x, y), size: CGSize(width: 4 * k, height: h * k)),
                                 cornerSize: CGSize(width: k, height: k))
            }
            return p
        default:
            p.move(to: pt(5, 19)); p.addLine(to: pt(15, 9))
            p.move(to: pt(15, 3)); p.addLine(to: pt(15, 9))
            p.move(to: pt(12, 6)); p.addLine(to: pt(18, 6))
            return p.strokedPath(style)
        }
    }
}

/// The pace forecast: a dot and one line of text.
struct ForecastLine: View {
    let t: CardTheme
    let forecast: Forecast

    var body: some View {
        let muted = forecast.level == .muted
        let lv: CardTheme.Level3 = forecast.level == .crit ? t.crit : forecast.level == .warn ? t.warn : t.ok
        HStack(spacing: 7) {
            Circle().fill(muted ? t.faint : lv.b).frame(width: 7, height: 7)
                .background(Circle().fill(muted ? .clear : lv.glow.opacity(0.3)).frame(width: 12, height: 12))
            Text(forecast.text)
                .font(.card(12.5, muted ? .medium : .semibold))
                .foregroundStyle(muted ? AnyShapeStyle(t.sub)
                                       : AnyShapeStyle(LinearGradient(colors: [lv.a, lv.b], startPoint: .leading, endPoint: .trailing)))
                .lineLimit(1).minimumScaleFactor(0.85)
        }
        .frame(width: Card.cw, height: 18, alignment: .leading)
        .accessibilityElement(children: .combine)
        .help("Projected from the last 30 minutes of usage. A projection, not a measurement.")
    }
}
