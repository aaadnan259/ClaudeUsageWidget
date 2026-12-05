import Foundation

/// One plan-limit window as shown to the user.
public struct UsageWindow: Equatable, Sendable {
    public var title: String
    public var sub: String
    public var short: String
    public var pct: Double
    public var resets: Date?

    public init(title: String, sub: String, short: String, pct: Double, resets: Date?) {
        self.title = title
        self.sub = sub
        self.short = short
        self.pct = pct
        self.resets = resets
    }
}

/// Display names for the windows the app knows.
public func limitMeta(_ key: String) -> (title: String, sub: String, short: String)? {
    switch key {
    case "five_hour": return ("Session", "5h sliding window", "5h")
    case "seven_day": return ("Weekly", "All models", "Wk")
    default: return nil
    }
}

public enum FetchStatus: String, Sendable {
    /// `setup`: Claude Code was never set up here. `denied`: Keychain access refused (macOS).
    case loading, ok, error, signin, expired, setup, denied
}

/// What the fetcher last knew.
public struct LimitsSnapshot: Equatable, Sendable {
    public var windows: [String: UsageWindow]
    public var plan: String?
    public var status: FetchStatus
    public var error: String
    /// Epoch seconds of the last successful fetch.
    public var updated: Double?

    public init(windows: [String: UsageWindow] = [:], plan: String? = nil, status: FetchStatus = .loading,
                error: String = "", updated: Double? = nil) {
        self.windows = windows
        self.plan = plan
        self.status = status
        self.error = error
        self.updated = updated
    }
}

/// Parsing and retry policy for Anthropic's usage endpoint. The endpoint is undocumented
/// (it's what Claude Code's `/usage` shows), so parsing is defensive: unknown keys are
/// skipped, and a response with no known window is an error, never "0%".
public enum UsageAPI {
    public static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    public static let betaHeader = "oauth-2025-04-20"
    /// Least time between two polls when something asks for an early refresh.
    public static let minGap: Double = 20

    /// `json` is the output of JSONSerialization.
    public static func parse(_ json: Any, showModelLimits: Bool) -> [String: UsageWindow] {
        guard let obj = json as? [String: Any] else { return [:] }
        var out: [String: UsageWindow] = [:]
        for (key, val) in obj {
            guard let v = val as? [String: Any], let pct = number(v["utilization"]) else { continue }
            let title: String, sub: String, short: String
            if let m = limitMeta(key) {
                title = m.title
                sub = m.sub
                short = m.short
            } else if showModelLimits, key.hasPrefix("seven_day_") {
                let rest = key.dropFirst("seven_day_".count)
                title = rest.split(separator: "_").map { w in w.prefix(1).uppercased() + w.dropFirst().lowercased() }.joined(separator: " ")
                sub = "Dedicated weekly limit"
                short = String(title.prefix(2))
            } else {
                continue
            }
            out[key] = UsageWindow(title: title, sub: sub, short: short, pct: pct, resets: parseISO(v["resets_at"] as? String))
        }
        return out
    }

    /// A JSON number, but not a JSON boolean (NSNumber bridges both).
    static func number(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }

    /// Status shown for an HTTP error from the usage endpoint.
    public static func httpStatus(_ code: Int) -> (FetchStatus, String) {
        switch code {
        case 401: return (.expired, "Sign-in expired")
        // 403 can also be a network or firewall block, so don't claim the sign-in expired.
        case 403: return (.error, "Access denied (HTTP 403)")
        case 429: return (.error, "Rate-limited, retrying")
        default: return (.error, "HTTP \(code)")
        }
    }

    /// Extra wait after a 429: 120 s, then doubling, capped at 15 minutes.
    public static func nextBackoff(_ prev: Double) -> Double {
        min(max(prev * 2, 120), 900)
    }

    /// Wait after a failed connection: retry quickly rather than staying grey for a whole interval.
    public static func offlineRetry(_ fails: Int) -> Double {
        switch fails {
        case ...0: return 0
        case 1: return 10
        case 2: return 20
        case 3: return 40
        default: return 80
        }
    }

    /// "pro" -> "Pro"
    public static func planName(_ subscriptionType: String?) -> String? {
        guard let s = subscriptionType, !s.isEmpty else { return nil }
        return s.prefix(1).uppercased() + s.dropFirst().lowercased()
    }
}
