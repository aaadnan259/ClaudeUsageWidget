import SwiftUI
import UsageCore

private let statsHelp = """
Claude Code only, from local logs: input + output + cache-write tokens (cache reads excluded). \
Responses = model responses, including tool steps. Tokens/min = average over the last 10 minutes. \
claude.ai chats are not included here, but do count toward your plan limits above.
"""

/// The heatmap tooltip's text and where the pointer is, handed up to the card so the
/// tooltip can sit anywhere on it.
struct HeatTipContent: Equatable {
    let text: String
    let pointer: CGPoint
}

struct HeatTipKey: PreferenceKey {
    static let defaultValue: HeatTipContent? = nil
    static func reduce(value: inout HeatTipContent?, nextValue: () -> HeatTipContent?) {
        value = value ?? nextValue()
    }
}

/// Draws the tooltip over the whole card, following the pointer.
struct HeatTipLayer: View {
    let tip: HeatTipContent?

    var body: some View {
        GeometryReader { g in
            if let tip {
                let place = { (width: CGFloat) in
                    HeatTip.origin(cursorX: tip.pointer.x, cursorY: tip.pointer.y, width: width,
                                   cardWidth: g.size.width, cardHeight: g.size.height)
                }
                Text(tip.text)
                    .font(.card(11.5)).foregroundStyle(.white).fixedSize()
                    .padding(.horizontal, 8).frame(height: HeatTip.height)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: 0x0A0A0E, opacity: 0.9)))
                    .alignmentGuide(.leading) { d in -place(d.width).x }
                    .alignmentGuide(.top) { d in -place(d.width).y }
                    .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Claude Code activity: three stat tiles and the 4-week heatmap with paging.
struct ActivitySection: View {
    let t: CardTheme
    let stats: ActivityScanner.Stats?
    @State private var week = 0
    @State private var hover: Cell?
    /// The pointer over the grid, in card coordinates (the tooltip follows it).
    @State private var pointer = CGPoint.zero

    private struct Cell: Equatable { let day: Int, hour: Int }

    private let label: CGFloat = 26, gap: CGFloat = 2
    private var cell: CGFloat { (Card.cw - label - gap * 24) / 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(t.line).frame(height: 1).padding(.top, 16)
            Text("CLAUDE CODE ACTIVITY").font(.card(11, .semibold)).foregroundStyle(t.faint)
                .frame(height: 15).padding(.top, 16).padding(.bottom, 10)
            if let s = stats, !s.weeks.isEmpty {
                tiles(s)
                let i = min(week, s.weeks.count - 1)
                heatHeader(s, i).padding(.top, 12).padding(.bottom, 6)
                grid(s, s.weeks[i])
                hours.padding(.top, 4)
            } else {
                Text("Reading logs…").font(.card(11)).foregroundStyle(t.sub)
                    .padding(.leading, 11).frame(width: (Card.cw - 16) / 3, height: 34, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(t.chip))
            }
        }
        .frame(width: Card.cw, alignment: .leading)
    }

    private func tiles(_ s: ActivityScanner.Stats) -> some View {
        let sessions = s.active > 0 ? "\(s.active) active session\(s.active > 1 ? "s" : "")" : "idle"
        return HStack(spacing: 8) {
            tile(Fmt.tokens(s.today), "tokens today", "\(s.msgs) responses")
            tile(Fmt.tokens(s.week), "tokens, 7 days", "")
            tile(Fmt.tokens(s.burn), "tokens/min", sessions)
        }
        .help(statsHelp)
    }

    private func tile(_ value: String, _ name: String, _ second: String) -> some View {
        let w = (Card.cw - 16) / 3
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(t.chip)
            Text(value).font(.card(17, .bold)).box(11, 9, w - 22, 22.6)
            Text(name).font(.card(11)).foregroundStyle(t.sub).lineLimit(1).box(11, 32.6, w - 15, 14.6)
            Text(second).font(.card(11)).foregroundStyle(t.faint).lineLimit(1).minimumScaleFactor(0.85)
                .box(11, 47.2, w - 15, 14.6)
        }
        .frame(width: w, height: 71, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func heatHeader(_ s: ActivityScanner.Stats, _ i: Int) -> some View {
        let wk = s.weeks[i]
        let oldest = s.weeks.lastIndex { $0.total > 0 } ?? 0
        return HStack(spacing: 0) {
            Text(wk.label).font(.card(11, .semibold))
            Text(wk.total <= 0 ? "no activity logged" : "\(Fmt.tokens(wk.total)) tokens")
                .font(.card(11)).foregroundStyle(t.faint).padding(.leading, 8)
            Spacer(minLength: 0)
            PageButton(t: t, glyph: "‹", label: "Earlier week", enabled: i < oldest) { week = i + 1 }
            PageButton(t: t, glyph: "›", label: "Later week", enabled: i > 0) { week = i - 1 }.padding(.leading, 4)
        }
        .frame(height: 20)
    }

    private func grid(_ s: ActivityScanner.Stats, _ wk: ActivityScanner.Week) -> some View {
        // one colour scale across all weeks, so weeks can be compared by eye
        let top = s.weeks.flatMap { $0.heat.flatMap { $0 } }.reduce(1, max)
        let height = 7 * cell + 6 * gap
        return ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                // a margin so glows and the enlarged cell aren't cut off at the edges
                ctx.translateBy(x: 4, y: 4)
                for d in 0..<7 {
                    let y = CGFloat(d) * (cell + gap)
                    for h in 0..<24 {
                        let x = label + CGFloat(h) * (cell + gap)
                        let v = wk.heat[d][h]
                        let k = v > 0 ? pow(v / top, 0.55) : 0
                        let color = v > 0 ? t.ok.a.opacity(0.18 + 0.82 * k) : t.track
                        if k > 0.7 {
                            ctx.fill(rounded(x - 1.5, y - 1.5, cell + 3, 4.5), with: .color(t.ok.glow.opacity(0.35)))
                        }
                        if hover == Cell(day: d, hour: h) {
                            let g = cell * 0.25 // a quarter cell on each side, as on Windows
                            let r = rounded(x - g, y - g, cell + 2 * g, 4)
                            ctx.fill(r, with: .color(color))
                            ctx.stroke(r, with: .color(t.fg), lineWidth: 1)
                        } else {
                            ctx.fill(rounded(x, y, cell, 3), with: .color(color))
                        }
                    }
                }
            }
            .frame(width: Card.cw + 8, height: height + 8)
            .offset(x: -4, y: -4)
            ForEach(0..<7, id: \.self) { d in
                Text(String(wk.dayLabels[d].prefix(2))).font(.card(10)).foregroundStyle(t.faint)
                    .box(0, CGFloat(d) * (cell + gap) - 2, label, cell + 4)
            }
        }
        .frame(width: Card.cw, height: height, alignment: .topLeading)
        .overlay {
            GeometryReader { g in
                Color.clear.contentShape(Rectangle())
                    .onContinuousHover(coordinateSpace: .named(Card.space)) { phase in
                        guard case .active(let at) = phase else { hover = nil; return }
                        let origin = g.frame(in: .named(Card.space)).origin
                        pointer = at
                        hover = cellAt(CGPoint(x: at.x - origin.x, y: at.y - origin.y))
                    }
            }
        }
        .preference(key: HeatTipKey.self, value: tip(wk))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heatmap of tokens by day and hour, \(wk.label)")
    }

    /// The cell under a point in the grid (each takes half the gap around it).
    private func cellAt(_ p: CGPoint) -> Cell? {
        guard p.x >= label - gap / 2, p.y >= -gap / 2 else { return nil }
        let h = Int((p.x - label + gap / 2) / (cell + gap)), d = Int((p.y + gap / 2) / (cell + gap))
        return (0..<24).contains(h) && (0..<7).contains(d) ? Cell(day: d, hour: h) : nil
    }

    private func tip(_ wk: ActivityScanner.Week) -> HeatTipContent? {
        guard let c = hover else { return nil }
        let hh = "\(c.hour % 12 == 0 ? 12 : c.hour % 12) \(c.hour < 12 ? "AM" : "PM")"
        return HeatTipContent(text: "\(wk.dayDates[c.day]) \(hh) · \(Fmt.tokens(wk.heat[c.day][c.hour])) tokens",
                              pointer: pointer)
    }

    private func rounded(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: side, height: side), cornerRadius: r)
    }

    private var hours: some View {
        HStack(spacing: 0) {
            ForEach(["12a", "6a", "12p", "6p"], id: \.self) { s in
                Text(s).font(.card(10)).foregroundStyle(t.faint)
                    .frame(width: (Card.cw - label) / 4, height: 13, alignment: .leading)
            }
        }
        .padding(.leading, label)
    }

    private struct PageButton: View {
        let t: CardTheme
        let glyph: String
        let label: String
        let enabled: Bool
        let action: () -> Void
        @State private var hover = false

        var body: some View {
            Button(action: action) {
                Text(glyph).font(.card(13)).foregroundStyle(enabled && hover ? t.fg : t.sub)
                    .offset(y: -1)
                    .frame(width: 22, height: 20)
                    .background(RoundedRectangle(cornerRadius: 6).fill(t.chip))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.3)
            .onHover { hover = $0 }
            .accessibilityLabel(label)
        }
    }
}
