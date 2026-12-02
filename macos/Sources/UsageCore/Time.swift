import Foundation

/// Seconds in the 5-hour session window.
public let fiveHours: Double = 5 * 3600

/// Seconds since the Unix epoch (like Rust's `data::now()`).
public func epochNow() -> Double { Date().timeIntervalSince1970 }

/// ISO-8601 parse; times without an offset are UTC. Accepts a space instead of `T`
/// and any number of fractional digits (the API sends microseconds). Same rules as
/// Rust's `data::parse_iso`.
public func parseISO(_ raw: String?) -> Date? {
    guard let raw else { return nil }
    let s = Array(raw.trimmingCharacters(in: .whitespaces).utf8)
    guard s.count >= 19 else { return nil }
    func digits(_ from: Int, _ len: Int) -> Int? {
        guard from + len <= s.count else { return nil }
        var v = 0
        for i in from..<(from + len) {
            let c = s[i]
            guard c >= 48, c <= 57 else { return nil }
            v = v * 10 + Int(c - 48)
        }
        return v
    }
    func at(_ i: Int, _ ch: Character) -> Bool { i < s.count && s[i] == ch.asciiValue! }
    guard let y = digits(0, 4), at(4, "-"), let mo = digits(5, 2), at(7, "-"), let d = digits(8, 2),
          at(10, "T") || at(10, " ") || at(10, "t"),
          let h = digits(11, 2), at(13, ":"), let mi = digits(14, 2), at(16, ":"), let sec = digits(17, 2)
    else { return nil }
    guard (1...12).contains(mo), (1...31).contains(d), h < 24, mi < 60, sec < 61 else { return nil }
    var i = 19
    var frac = 0.0
    if at(i, ".") {
        i += 1
        var scale = 0.1
        let start = i
        while i < s.count, s[i] >= 48, s[i] <= 57 {
            frac += Double(s[i] - 48) * scale
            scale /= 10
            i += 1
        }
        if i == start { return nil }
    }
    var offset = 0
    if i < s.count {
        if at(i, "Z") || at(i, "z") {
            i += 1
        } else if at(i, "+") || at(i, "-") {
            let sign = at(i, "-") ? -1 : 1
            guard let oh = digits(i + 1, 2) else { return nil }
            var j = i + 3
            if at(j, ":") { j += 1 }
            guard let om = digits(j, 2) else { return nil }
            offset = sign * (oh * 3600 + om * 60)
            i = j + 2
        } else {
            return nil
        }
    }
    guard i == s.count else { return nil }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    guard let base = cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: sec)),
          cal.component(.day, from: base) == d
    else { return nil }
    return Date(timeIntervalSince1970: base.timeIntervalSince1970 + frac - Double(offset))
}

/// RFC 3339 in UTC with "+00:00", fraction only as long as needed (like chrono's AutoSi).
public func formatISO(_ date: Date) -> String {
    let t = date.timeIntervalSince1970
    var whole = t.rounded(.down)
    var micros = Int(((t - whole) * 1_000_000).rounded())
    if micros >= 1_000_000 { whole += 1; micros = 0 }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: whole))
    var out = String(format: "%04d-%02d-%02dT%02d:%02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!)
    if micros != 0 {
        out += micros % 1000 == 0 ? String(format: ".%03d", micros / 1000) : String(format: ".%06d", micros)
    }
    return out + "+00:00"
}

/// Stable id for a limit window: reset times jitter by seconds between polls, so they're
/// compared in 10-minute buckets (ties to even, matching the ids the other apps store).
/// Never compare raw `resets_at` values.
public func resetKey(_ date: Date?) -> String {
    guard let date else { return "" }
    return String(Int64((date.timeIntervalSince1970 / 600).rounded(.toNearestOrEven)))
}
