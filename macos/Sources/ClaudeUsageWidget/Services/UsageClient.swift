import Foundation
import UsageCore

enum FetchError: Error, Equatable {
    case http(Int)
    case connection(String)
    case unexpected(String)
}

/// GETs Anthropic's (undocumented) usage endpoint with Claude Code's OAuth token.
/// An ephemeral session that never follows redirects (see `UsageAPI.makeSession`).
struct UsageClient: Sendable {
    let session = UsageAPI.makeSession()
    let url: URL

    init() {
        // CUW_USAGE_URL (testing only) points the widget at a mock server on this Mac.
        let target = UsageAPI.endpoint(override: ProcessInfo.processInfo.environment["CUW_USAGE_URL"])
        if target.ignored {
            Log.warn("CUW_USAGE_URL ignored: test overrides must point at 127.0.0.1, localhost or [::1]")
        }
        url = target.url
    }

    /// Returns the decoded JSON (JSONSerialization output).
    func fetch(token: String) async -> Result<Any, FetchError> {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(UsageAPI.betaHeader, forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("claude-usage-widget-macos/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return .failure(.unexpected("not an HTTP response")) }
            guard (200..<300).contains(http.statusCode) else { return .failure(.http(http.statusCode)) }
            guard let json = try? JSONSerialization.jsonObject(with: data) else {
                return .failure(.unexpected("response is not JSON"))
            }
            return .success(json)
        } catch let e as URLError {
            return .failure(.connection("\(e.code.rawValue) \(e.localizedDescription)"))
        } catch {
            return .failure(.connection(error.localizedDescription))
        }
    }
}
