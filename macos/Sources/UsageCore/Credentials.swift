import Foundation

/// Claude Code's OAuth sign-in, as stored by Claude Code itself: a JSON object with a
/// `claudeAiOauth` member. On macOS Claude Code keeps it in the login Keychain; on other
/// systems (and as a fallback) in `~/.claude/.credentials.json`.
///
/// The widget only *reads* it. It never renews or rewrites the sign-in: refresh tokens
/// rotate, and a second writer could leave Claude Code holding a dead token.
public struct OAuthCredentials: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public var accessToken: String
    public var hasRefreshToken: Bool
    /// Milliseconds since the epoch, as Claude Code stores it.
    public var expiresAtMs: Double?
    public var subscriptionType: String?

    public init(accessToken: String, hasRefreshToken: Bool = false, expiresAtMs: Double? = nil, subscriptionType: String? = nil) {
        self.accessToken = accessToken
        self.hasRefreshToken = hasRefreshToken
        self.expiresAtMs = expiresAtMs
        self.subscriptionType = subscriptionType
    }

    /// Parses the credentials blob. Returns nil without an access token.
    public static func parse(_ data: Data) -> OAuthCredentials? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let o = root["claudeAiOauth"] as? [String: Any],
              let at = o["accessToken"] as? String, !at.isEmpty
        else { return nil }
        let rt = (o["refreshToken"] as? String).map { !$0.isEmpty } ?? false
        return OAuthCredentials(accessToken: at, hasRefreshToken: rt,
                                expiresAtMs: UsageAPI.number(o["expiresAt"]),
                                subscriptionType: o["subscriptionType"] as? String)
    }

    public func isExpired(now: Double) -> Bool {
        guard let e = expiresAtMs else { return false }
        return e / 1000 < now
    }

    public var plan: String? { UsageAPI.planName(subscriptionType) }

    // Never print a token, even by accident in a log line or debugger.
    public var description: String { "OAuthCredentials(token: <redacted>, plan: \(plan ?? "?"))" }
    public var debugDescription: String { description }
}
