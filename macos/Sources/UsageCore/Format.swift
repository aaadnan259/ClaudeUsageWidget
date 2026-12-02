import Foundation

/// Text formatting shared by the menu bar, popover and alerts. A port of the `fmt_*`
/// helpers in rust/src/model.rs; shared/fixtures/parity_cases.json checks both.
public enum Fmt {
    public static func tokens(_ n: Double) -> String {
        if n >= 1e9 { return String(format: "%.1fB", n / 1e9) }
        if n >= 1e6 { return String(format: "%.1fM", n / 1e6) }
        if n >= 1e4 { return String(format: "%.0fk", n / 1e3) }
        if n >= 1e3 { return String(format: "%.1fk", n / 1e3) }
        return String(Int64(n))
    }

    /// Countdown: "1h 48m" (popover) or "1h48m" (compact). Never less than 1m.
    public static func duration(_ secs: Double, compact: Bool = false) -> String {
        let s = Int64(max(secs, 0))
        let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
        let sep = compact ? "" : " "
        if d > 0 { return "\(d)d\(sep)\(h)h" }
        if h > 0 { return "\(h)h\(sep)\(m)m" }
        return "\(max(m, 1))m"
    }

    /// Whole-number % for display: round half up, but never show 100% below the limit.
    public static func displayPct(_ p: Double) -> Int {
        let i = Int((p + 0.5).rounded(.down))
        return p < 100 ? min(i, 99) : i
    }

    /// Deliberately coarse time-to-limit, so the estimate doesn't jitter between polls.
    public static func eta(_ secs: Double) -> String {
        let m = max(secs, 0) / 60
        if m < 10 { return "under 10 min" }
        let r5 = Int(5 * (m / 5).rounded(.toNearestOrEven))
        if r5 < 60 { return "~\(r5) min" }
        let step: Double = m < 180 ? 15 : 30
        let mm = Int(step * (m / step).rounded(.toNearestOrEven))
        let (h, rest) = (mm / 60, mm % 60)
        return rest == 0 ? "~\(h)h" : "~\(h)h \(rest)m"
    }

    public static func age(_ secs: Double) -> String {
        let s = Int64(max(secs, 0))
        if s < 60 { return "just now" }
        if s < 3600 { return "\(s / 60)m ago" }
        let h = s / 3600, m = (s / 60) % 60
        return h < 24 ? "\(h)h \(m)m ago" : "\(h / 24)d ago"
    }

    // MARK: - clock times (local time zone unless one is passed, for tests)

    private static func formatter(_ fmt: String, _ tz: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = fmt
        return f
    }

    private static func calendar(_ tz: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c
    }

    /// "3:05 PM"
    public static func clock(_ d: Date, tz: TimeZone = .current) -> String {
        formatter("h:mm a", tz).string(from: d)
    }

    /// "3:05 PM", "tomorrow 3:05 PM" or "Tue 3:05 PM".
    public static func dayTime(_ d: Date, now: Date = Date(), tz: TimeZone = .current) -> String {
        let cal = calendar(tz)
        if cal.isDate(d, inSameDayAs: now) { return clock(d, tz: tz) }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(d, inSameDayAs: tomorrow) {
            return "tomorrow \(clock(d, tz: tz))"
        }
        return "\(formatter("EEE", tz).string(from: d)) \(clock(d, tz: tz))"
    }

    /// "3:05 PM" today, else "Tue 3PM".
    public static func shortDay(_ d: Date, now: Date = Date(), tz: TimeZone = .current) -> String {
        if calendar(tz).isDate(d, inSameDayAs: now) { return clock(d, tz: tz) }
        return formatter("EEE ha", tz).string(from: d)
    }
}
