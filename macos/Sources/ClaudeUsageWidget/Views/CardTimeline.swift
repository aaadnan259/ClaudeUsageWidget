import SwiftUI
import UsageCore

/// The current 5-hour window: actual usage as a solid line up to the last fetch, and the
/// projection as a thin dashed muted line, so an estimate never looks like a measurement.
struct TimelineChart: View {
    let t: CardTheme
    let timeline: Timeline
    let fresh: Bool
    let shown: Bool
    let animate: Bool

    private let w: CGFloat = 320, h: CGFloat = 96, top: CGFloat = 8, bottom: CGFloat = 74

    private func x(_ f: Double) -> CGFloat { CGFloat(f) * w }
    private func y(_ pct: Double) -> CGFloat { bottom - (bottom - top) * CGFloat(min(pct, 100)) / 100 }

    var body: some View {
        VStack(spacing: 6) {
            header
            chart
        }
        .frame(width: w)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("5-hour window chart. \(Int(timeline.nowPct.rounded()))% used at the last update.")
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("5-HOUR WINDOW").font(.card(11, .semibold)).foregroundStyle(t.faint)
            Spacer(minLength: 0)
            legend("Actual", dashed: false)
            if timeline.projection != nil { legend("Projected", dashed: true) }
        }
        .frame(height: 15)
    }

    private func legend(_ s: String, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Path { p in p.move(to: CGPoint(x: 0, y: 1.5)); p.addLine(to: CGPoint(x: 14, y: 1.5)) }
                .stroke(dashed ? t.sub : t.ok.b, style: StrokeStyle(lineWidth: dashed ? 1.5 : 2.5, dash: dashed ? [3, 2] : []))
                .frame(width: 14, height: 3)
            Text(s).font(.card(11)).foregroundStyle(t.sub)
        }
        .padding(.leading, 10)
    }

    private var chart: some View {
        let lv = t.level(timeline.level)
        let points = timeline.points.map { CGPoint(x: x($0.t), y: y($0.pct)) }
        let last = CGPoint(x: x(timeline.lastX), y: y(timeline.nowPct))
        let nowX = x(timeline.nowX)
        return ZStack(alignment: .topLeading) {
            Path { p in
                for f in [0.2, 0.4, 0.6, 0.8] {
                    p.move(to: CGPoint(x: x(f), y: top)); p.addLine(to: CGPoint(x: x(f), y: bottom))
                }
            }
            .stroke(t.line, lineWidth: 1)
            segment(CGPoint(x: 0, y: top), CGPoint(x: w, y: top))
                .stroke(t.faint, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            Text("100%").font(.card(10)).foregroundStyle(t.faint).box(0, top - 12, w, 13, .trailing)

            if points.count >= 2 {
                Path { p in
                    p.addLines(points)
                    p.addLine(to: CGPoint(x: points[points.count - 1].x, y: bottom))
                    p.addLine(to: CGPoint(x: 0, y: bottom))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [lv.a.opacity(0.35), lv.a.opacity(0)],
                                     startPoint: UnitPoint(x: 0.5, y: top / h), endPoint: UnitPoint(x: 0.5, y: bottom / h)))
                // the actual line draws in when the card opens
                actual(points).stroke(lv.glow.opacity(0.22), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                    .animation(Card.ease(1.2), value: shown)
                actual(points).stroke(LinearGradient(colors: [lv.a, lv.b], startPoint: .leading, endPoint: .trailing),
                                      style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .animation(Card.ease(1.2), value: shown)
            }
            if let p = timeline.projection {
                let end = CGPoint(x: x(p.t), y: y(p.pct))
                segment(last, end).stroke(t.sub, style: StrokeStyle(lineWidth: 1.6, dash: [4.8, 6.4]))
                if timeline.hit {
                    Circle().stroke(t.sub, lineWidth: 1.4).frame(width: 7, height: 7).position(x: end.x, y: top)
                }
            }
            if nowX - last.x > 3 {
                segment(CGPoint(x: nowX, y: top), CGPoint(x: nowX, y: bottom))
                    .stroke(t.faint, style: StrokeStyle(lineWidth: 1, dash: [1, 3]))
            }
            LastPoint(color: lv.b, fresh: fresh, animate: animate && fresh)
                .position(last)
                .opacity(shown ? 1 : 0)
            axisLabels(nowX)
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }

    @ViewBuilder private func axisLabels(_ nowX: CGFloat) -> some View {
        let ly = bottom + 6
        if nowX > 70 {
            Text(timeline.startLabel).font(.card(10)).foregroundStyle(t.faint).box(0, ly, 100, 13)
        }
        if nowX < w - 70 {
            Text(timeline.endLabel).font(.card(10)).foregroundStyle(t.faint).box(w - 100, ly, 100, 13, .trailing)
        }
        Text("now").font(.card(10)).foregroundStyle(t.sub)
            .box(min(max(nowX, 14), w - 14) - 30, ly, 60, 13, .center)
    }

    private func segment(_ a: CGPoint, _ b: CGPoint) -> Path {
        Path { p in p.move(to: a); p.addLine(to: b) }
    }

    private func actual(_ points: [CGPoint]) -> some Shape {
        Path { $0.addLines(points) }.trim(from: 0, to: shown ? 1 : 0)
    }

    /// The last fetch: a dot, with a halo growing and fading every 1.8 s while fresh.
    private struct LastPoint: View {
        let color: Color
        let fresh: Bool
        let animate: Bool

        var body: some View {
            ZStack {
                if animate {
                    PulsingHalo(color: color).frame(width: 24, height: 24)
                } else if fresh {
                    Circle().fill(color.opacity(0.28)).frame(width: 16, height: 16)
                }
                Circle().fill(fresh ? color : Color.gray).frame(width: 9, height: 9)
            }
            .frame(width: 24, height: 24)
        }
    }
}
