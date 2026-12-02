import SwiftUI
import UsageCore

/// The menu bar popover: session and weekly at a glance, the pace forecast, freshness,
/// and refresh / settings / quit. Glance and go: nothing here that isn't needed.
struct PopoverView: View {
    @ObservedObject var store: UsageStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openSettings) private var openSettings

    private var m: UsageModel { store.model }
    private var dark: Bool { scheme == .dark }
    private var stale: Bool { m.fresh.state == .stale }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if m.rows.isEmpty {
                emptyState
            } else {
                limits
                if let f = m.forecast { forecast(f) }
            }
            Divider().opacity(0.6)
            footer
        }
        .padding(16)
        .frame(width: 304)
        .background(dark ? Theme.charcoal.opacity(0.55) : Color.clear)
        .onAppear { store.popoverDidOpen() }
        .onDisappear { store.popoverDidClose() }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 7) {
            Sunburst(size: 14)
            Text("Claude usage").font(.system(size: 13, weight: .semibold))
            Spacer()
            if let plan = m.plan {
                Text(plan)
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(.quaternary))
                    .foregroundStyle(.secondary)
            }
            if store.demo {
                Text("Demo").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.brand)
            }
        }
    }

    // MARK: limits

    private var limits: some View {
        let main = m.rows.filter { $0.key == "five_hour" || $0.key == "seven_day" }
        let extra = m.rows.filter { $0.key != "five_hour" && $0.key != "seven_day" }
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(main) { LimitTile(row: $0, stale: stale, dark: dark) }
            }
            ForEach(extra) { LimitBar(row: $0, stale: stale, dark: dark) }
        }
    }

    private func forecast(_ f: Forecast) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(Theme.forecast(f.level, dark: dark)).frame(width: 6, height: 6)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 1 }
            Text(f.text)
                .font(.system(size: 11.5))
                .foregroundStyle(f.level == .muted ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .help("Projected from the last 30 minutes of usage. A projection, not a measurement.")
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(m.status == .loading ? "Connecting…" : "No usage data yet")
                .font(.system(size: 13, weight: .medium))
            if m.status != .loading {
                Text(noDataReason(status: m.status, error: m.error))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: footer

    private var footer: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(stale ? Theme.amber : m.fresh.state == .fresh ? Theme.level(.ok, dark: dark).0 : Color.secondary)
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.fresh.label.isEmpty ? (store.isRefreshing ? "Updating…" : " ") : m.fresh.label)
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                if stale {
                    Text(m.fresh.reason).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.amber)
                }
            }
            Spacer()
            Button { store.refreshNow() } label: {
                Image(systemName: "arrow.clockwise")
                    .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
                    .animation(store.isRefreshing ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                               value: store.isRefreshing)
            }
            .help("Refresh now")
            .accessibilityLabel("Refresh now")
            Button {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            } label: { Image(systemName: "gearshape") }
            .help("Settings")
            .accessibilityLabel("Settings")
            Menu {
                Button("Open Data Folder") { NSWorkspace.shared.open(Paths.dataDir) }
                Divider()
                Button("Quit Claude Usage Widget") { NSApp.terminate(nil) }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("More")
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .buttonStyle(.borderless)
        .font(.system(size: 13))
    }
}

/// One limit as a ring with the % inside, its name, and when it resets.
struct LimitTile: View {
    let row: Row
    let stale: Bool
    let dark: Bool

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Ring(fraction: row.pct / 100, level: row.level, muted: stale || row.pending, dark: dark)
                    .frame(width: 78, height: 78)
                Text(row.pctText)
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stale ? .secondary : .primary)
                    .contentTransition(.numericText())
            }
            VStack(spacing: 2) {
                Text(row.title).font(.system(size: 12, weight: .semibold))
                Text(row.resetLong).font(.system(size: 10.5)).foregroundStyle(.secondary)
                if let peak = row.prevPeak {
                    Text("Last week peaked at \(peak)%").font(.system(size: 10)).foregroundStyle(.tertiary)
                }
            }
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.quaternary.opacity(0.6)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title): \(row.pending ? "updating after reset" : row.pctText) used. \(row.resetLong)\(stale ? ". Last known value" : "")")
    }
}

/// A dedicated per-model weekly limit (only when "Show per-model limits" is on).
struct LimitBar: View {
    let row: Row
    let stale: Bool
    let dark: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(row.title).font(.system(size: 11.5, weight: .medium))
                Spacer()
                Text(row.pctText).font(.system(size: 11.5, weight: .semibold)).monospacedDigit()
            }
            GeometryReader { g in
                let (a, b) = Theme.level(row.level, dark: dark)
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(stale ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(LinearGradient(colors: [a, b], startPoint: .leading, endPoint: .trailing)))
                        .frame(width: g.size.width * min(max(row.pct / 100, 0), 1))
                }
            }
            .frame(height: 5)
        }
    }
}

/// Progress ring: a dim track and a gradient arc from 12 o'clock, with a restrained glow.
struct Ring: View {
    let fraction: Double
    let level: Level
    let muted: Bool
    let dark: Bool
    var lineWidth: CGFloat = 7

    var body: some View {
        let (a, b) = Theme.level(level, dark: dark)
        let f = min(max(fraction, 0), 1)
        ZStack {
            Circle().stroke(Color.primary.opacity(0.10), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: f)
                .stroke(muted ? AnyShapeStyle(Color.secondary.opacity(0.7))
                              : AnyShapeStyle(AngularGradient(colors: [a, b], center: .center,
                                                              startAngle: .degrees(0), endAngle: .degrees(360 * max(f, 0.01)))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: muted || !dark ? .clear : a.opacity(0.35), radius: 4)
        }
        .padding(lineWidth / 2)
        .animation(.easeOut(duration: 0.7), value: f)
        .animation(.easeOut(duration: 0.3), value: muted)
    }
}
