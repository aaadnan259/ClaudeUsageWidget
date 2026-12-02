import Foundation

// The view model: pure functions from fetched data to what the menu bar and popover show.
// A direct port of rust/src/model.rs, including every honesty rule:
//   - one freshness() rule decides fresh / stale / none;
//   - a window whose reset passed after the last fetch is "pending" ("—", not a stale %);
//   - the forecast is paused whenever the data is stale;
//   - actual data ends at the last fetch, and the projection is separate.

public enum Level: String, Sendable {
    case ok, warn, crit
}

public func level(_ pct: Double) -> Level {
    pct >= 90 ? .crit : pct >= 75 ? .warn : .ok
}

public enum FreshState: String, Sendable {
    case fresh, stale, none
}

public struct Fresh: Equatable, Sendable {
    public var state: FreshState
    public var label: String
    public var reason: String
}

/// fresh = the last fetch succeeded recently; stale = showing last-known values;
/// none = nothing to show.
public func freshness(status: FetchStatus, error: String, updated: Double?, hasRows: Bool,
                      interval: Double, now: Double) -> Fresh {
    guard hasRows else { return Fresh(state: .none, label: "", reason: "") }
    let age = updated.map { now - $0 }
    let ageText = age.map { "Updated \(Fmt.age($0))" } ?? "Not updated yet"
    if status == .ok, let age, age <= 2 * interval + 60 {
        return Fresh(state: .fresh, label: ageText, reason: "")
    }
    var reason: String
    switch status {
    case .expired: reason = "Sign-in expired"
    case .signin: reason = "Not signed in"
    default: reason = error.isEmpty ? "Not updated recently" : error
    }
    if reason == "Starting" { reason = "Connecting" }
    let label = age != nil ? "Last \(ageText.lowercased())" : ageText
    return Fresh(state: .stale, label: label, reason: reason)
}

public enum Verdict: String, Sendable {
    case reached, unknown, steady, hit
    case aroundReset = "around_reset"
    case under, stale
}

/// etaNow: seconds from now to 100% (nil = not enough data, infinity = flat).
/// left: seconds until reset. A ±10% band around the reset stops flip-flopping.
public func forecastVerdict(pct: Double, etaNow: Double?, left: Double?) -> Verdict {
    if pct >= 100 { return .reached }
    guard let eta = etaNow else { return .unknown }
    if eta.isInfinite { return .steady }
    guard let left, left > 0 else { return .unknown }
    let ratio = eta / left
    return ratio < 0.9 ? .hit : ratio <= 1.1 ? .aroundReset : .under
}

public struct Row: Equatable, Sendable, Identifiable {
    public var id: String { key }
    public var key: String
    public var title: String
    public var sub: String
    public var short: String
    /// 0 while pending.
    public var pct: Double
    /// nil while pending.
    public var pctInt: Int?
    public var level: Level
    public var pending: Bool
    public var resetShort: String
    public var resetLong: String
    public var prevPeak: Int?

    /// "57%" or "—" while a reset is pending.
    public var pctText: String { pctInt.map { "\($0)%" } ?? "—" }
}

public enum ForecastLevel: String, Sendable {
    case ok, warn, crit, muted
}

public struct Forecast: Equatable, Sendable {
    public var text: String
    public var level: ForecastLevel
}

public struct Timeline: Equatable, Sendable {
    /// (x 0...1 across the 5-hour window, pct). Actual data only; ends at the last fetch.
    public var points: [SeriesPoint]
    public var lastX: Double
    public var nowX: Double
    public var nowPct: Double
    /// Projected end point (x, pct), drawn separately (dashed) from the actual line.
    public var projection: SeriesPoint?
    public var hit: Bool
    public var startLabel: String
    public var endLabel: String
    public var level: Level
}

public struct UsageModel: Equatable, Sendable {
    public var status: FetchStatus
    public var error: String
    public var plan: String?
    public var rows: [Row]
    public var fresh: Fresh
    public var forecast: Forecast?
    public var timeline: Timeline?
    public var verdict: Verdict?
    /// Seconds from now to 100% (finite estimates only).
    public var eta: Double?
    public var intervalLabel: String

    public func row(_ key: String) -> Row? { rows.first { $0.key == key } }
}

private func clamp01(_ x: Double) -> Double {
    (min(max(x, 0), 1) * 10000).rounded() / 10000
}

/// Chart for the current 5-hour window. The projection starts at the last fetch and uses
/// the forecast's estimate, so where it meets 100% matches the text.
public func buildTimeline(history: History, five: UsageWindow, eta: Double?, updated: Double, now: Double,
                          tz: TimeZone = .current) -> Timeline? {
    guard let resets = five.resets else { return nil }
    let end = resets.timeIntervalSince1970
    let start = end - fiveHours
    var pts = [SeriesPoint(t: 0, pct: 0)]
    for p in history.series("five_hour", resets: resets) where start <= p.t && p.t < updated {
        pts.append(SeriesPoint(t: clamp01((p.t - start) / fiveHours), pct: p.pct))
    }
    let lastX = clamp01((updated - start) / fiveHours)
    pts.append(SeriesPoint(t: lastX, pct: five.pct))
    pts.sort { ($0.t, $0.pct) < ($1.t, $1.pct) }
    var proj: SeriesPoint?
    var hit = false
    if let eta, five.pct < 100 {
        if eta.isInfinite {
            proj = SeriesPoint(t: 1, pct: five.pct)
        } else {
            let hitX = lastX + eta / fiveHours
            if hitX <= 1 {
                proj = SeriesPoint(t: (hitX * 10000).rounded() / 10000, pct: 100)
                hit = true
            } else {
                let slope = (100 - five.pct) / (hitX - lastX)
                proj = SeriesPoint(t: 1, pct: ((five.pct + slope * (1 - lastX)) * 10).rounded() / 10)
            }
        }
    }
    return Timeline(points: pts, lastX: lastX, nowX: clamp01((now - start) / fiveHours), nowPct: five.pct,
                    projection: proj, hit: hit,
                    startLabel: Fmt.clock(Date(timeIntervalSince1970: start), tz: tz),
                    endLabel: Fmt.clock(resets, tz: tz), level: level(five.pct))
}

public func buildModel(_ lim: LimitsSnapshot, history: History, interval: Double, now: Double,
                       tz: TimeZone = .current) -> UsageModel {
    let updated = lim.updated
    let nowDate = Date(timeIntervalSince1970: now)
    var order = ["five_hour", "seven_day"]
    order += lim.windows.keys.filter { $0 != "five_hour" && $0 != "seven_day" }.sorted()
    var rows: [Row] = []
    for key in order {
        guard let w = lim.windows[key] else { continue }
        let left = w.resets.map { $0.timeIntervalSince1970 - now }
        // Data fetched before this window's reset no longer describes the current window.
        var pending = false
        if let r = w.resets, let left, left <= 0 {
            pending = updated.map { $0 < r.timeIntervalSince1970 } ?? true
        }
        let resetShort: String, resetLong: String
        if pending {
            resetShort = "updating"
            resetLong = "Reset · updating"
        } else if let r = w.resets {
            if key == "five_hour" {
                resetShort = Fmt.duration(left ?? 0, compact: true)
                resetLong = "Resets in \(Fmt.duration(left ?? 0))"
            } else {
                resetShort = Fmt.shortDay(r, now: nowDate, tz: tz)
                resetLong = "Resets \(Fmt.dayTime(r, now: nowDate, tz: tz))"
            }
        } else {
            resetShort = ""
            resetLong = ""
        }
        var prevPeak: Int?
        if key == "seven_day", w.resets != nil, !pending {
            prevPeak = history.prevWindowPeak(key, resets: w.resets).map(Fmt.displayPct)
        }
        rows.append(Row(key: key, title: w.title, sub: w.sub, short: w.short,
                        pct: pending ? 0 : (w.pct * 10).rounded() / 10,
                        pctInt: pending ? nil : Fmt.displayPct(w.pct),
                        level: pending ? .ok : level(w.pct),
                        pending: pending, resetShort: resetShort, resetLong: resetLong, prevPeak: prevPeak))
    }

    let fresh = freshness(status: lim.status, error: lim.error, updated: updated, hasRows: !rows.isEmpty,
                          interval: interval, now: now)
    var forecast: Forecast?, timeline: Timeline?, etaNow: Double?, verdict: Verdict?
    if let five = lim.windows["five_hour"], let row = rows.first(where: { $0.key == "five_hour" }), !row.pending {
        let eta = history.etaSeconds("five_hour", window: five, at: now)
        let age = updated.map { now - $0 } ?? 0
        // The estimate is measured from the last sample.
        etaNow = eta.map { $0.isFinite ? $0 - age : $0 }
        let left = five.resets.map { $0.timeIntervalSince1970 - now }
        let v: Verdict
        if fresh.state == .stale {
            forecast = Forecast(text: "Forecast paused until data refreshes", level: .muted)
            v = .stale
        } else {
            v = forecastVerdict(pct: five.pct, etaNow: etaNow, left: left)
            switch v {
            case .reached:
                forecast = Forecast(text: "Limit reached · resets in \(Fmt.duration(left ?? 0))", level: .crit)
            case .hit:
                let e = etaNow ?? 0
                forecast = Forecast(text: "At this pace, limit in \(Fmt.eta(e))", level: e < 1800 ? .crit : .warn)
            case .unknown:
                forecast = Forecast(text: "Not enough recent activity to estimate", level: .muted)
            case .steady:
                forecast = Forecast(text: "Steady · no current pace toward the limit", level: .muted)
            case .aroundReset:
                forecast = Forecast(text: "At this pace, you'll reach the limit around reset time", level: .warn)
            case .under, .stale:
                forecast = Forecast(text: "At this pace, you'll stay under the limit until reset", level: .ok)
            }
        }
        verdict = v
        if five.resets != nil {
            timeline = buildTimeline(history: history, five: five, eta: v == .stale ? nil : eta,
                                     updated: updated ?? now, now: now, tz: tz)
        }
    }
    let iv = Int(interval)
    return UsageModel(status: lim.status, error: lim.error, plan: lim.plan, rows: rows, fresh: fresh,
                      forecast: forecast, timeline: timeline, verdict: verdict,
                      eta: etaNow.flatMap { $0.isFinite ? $0.rounded() : nil },
                      intervalLabel: iv < 120 ? "\(iv)s" : "\(iv / 60) min")
}

/// Why there are no numbers to show yet, with what the user can do about it.
public func noDataReason(status: FetchStatus, error: String) -> String {
    switch status {
    case .loading: return "Connecting…"
    case .signin: return "Not signed in. Run `claude` in Terminal, then /login."
    case .expired: return "Sign-in expired. Open Claude Code (run `claude`) to renew it."
    default: return error.isEmpty ? "No data yet" : error
    }
}
