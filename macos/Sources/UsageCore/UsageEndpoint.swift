import Foundation

extension UsageAPI {
    /// Whether a test override may point the usage request somewhere else: only at this
    /// machine, because the sign-in token is sent there. The same rules as the Windows
    /// app's `is_loopback_url`. Works on bytes, so no Unicode trick can hide an `@`.
    public static func isLoopbackURL(_ s: String) -> Bool {
        let url = Array(s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().utf8)
        guard let scheme = ["http://", "https://"].first(where: { url.starts(with: $0.utf8) }) else { return false }
        let authority = url.dropFirst(scheme.utf8.count).prefix { !"/?#".utf8.contains($0) }
        guard !authority.contains(UInt8(ascii: "@")), !authority.contains(UInt8(ascii: "\\")) else { return false }
        let host: ArraySlice<UInt8>
        if authority.first == UInt8(ascii: "[") {
            guard let close = authority.firstIndex(of: UInt8(ascii: "]")) else { return false }
            host = authority[authority.startIndex...close]
        } else {
            host = authority.prefix { $0 != UInt8(ascii: ":") }
        }
        let rest = authority[host.endIndex...]
        if !rest.isEmpty {
            let port = rest.dropFirst()
            guard rest.first == UInt8(ascii: ":"), !port.isEmpty,
                  port.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
            else { return false }
        }
        return ["127.0.0.1", "localhost", "[::1]"].contains { host.elementsEqual($0.utf8) }
    }

    /// Where to send the usage request, given the `CUW_USAGE_URL` test override (if any).
    /// `ignored` is true when an override was given and refused.
    public static func endpoint(override: String?) -> (url: URL, ignored: Bool) {
        guard let s = override, !s.isEmpty else { return (usageURL, false) }
        guard isLoopbackURL(s), let u = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return (usageURL, true) }
        return (u, false)
    }

    /// The session for usage requests: ephemeral (no cookies, cache or credential
    /// storage), and it never follows a redirect, so the token goes only where it was sent.
    public static func makeSession() -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 30
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpCookieStorage = nil
        cfg.urlCache = nil
        return URLSession(configuration: cfg, delegate: RefuseRedirects(), delegateQueue: nil)
    }
}

/// Answers every redirect with "don't": the 3xx itself becomes the response, which is
/// then handled like any other HTTP error.
final class RefuseRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
