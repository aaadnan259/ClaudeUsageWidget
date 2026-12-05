import Foundation
import UsageCore

/// `ClaudeUsageWidget --diagnose`: the Phase 1 proof. Answers, in a terminal:
///   1. Can the existing Claude Code sign-in be found, and where?
///   2. Is it expired?
///   3. Does the usage endpoint accept it, and which windows does it return?
/// It never prints a token. It sends exactly one request to the usage endpoint.
enum Diagnostics {
    static func run() -> Int32 {
        final class Box: @unchecked Sendable { var code: Int32 = 0 }
        let box = Box()
        let sem = DispatchSemaphore(value: 0)
        Task.detached {
            box.code = await runAsync()
            sem.signal()
        }
        sem.wait()
        return box.code
    }

    private static func line(_ s: String) {
        print(s)
        fflush(stdout)
    }

    private static func runAsync() async -> Int32 {
        line("Claude Usage Widget \(AppInfo.version) diagnostics")
        line("Data folder: \(Paths.dataDir.path)")
        line("Claude Code folder: \(Paths.claudeDir.path)")
        line("Launch at login: \(LoginItem.blocker ?? LoginItem.state.rawValue)")
        line("")
        line("1. Sign-in")
        if let p = ProcessInfo.processInfo.environment["CUW_CREDS_PATH"], !p.isEmpty {
            line("   Test override CUW_CREDS_PATH: reading \(p) (the Keychain is skipped).")
        } else {
            let names = CredentialReader.keychainServices.map { "\"\($0)\"" }.joined(separator: ", then ")
            line("   Looking in the login Keychain (service \(names)). If macOS asks, that's the Keychain asking.")
        }
        let r = CredentialReader.read()
        guard let c = r.credentials else {
            line("   Not found. \(r.problem ?? "No Keychain item and no ~/.claude/.credentials.json.")")
            line("   Fix: run `claude` in Terminal and sign in with /login, then try again.")
            return 2
        }
        line("   Found in: \(r.source.rawValue)\(r.service.map { " (\"\($0)\")" } ?? "")")
        line("   Plan: \(c.plan ?? "unknown")")
        line("   Refresh token present: \(c.hasRefreshToken ? "yes" : "no") (the widget never uses it)")
        let now = epochNow()
        if let e = c.expiresAtMs {
            let left = e / 1000 - now
            line(left > 0 ? "   Access token valid for another \(Fmt.duration(left))"
                          : "   Access token EXPIRED \(Fmt.duration(-left)) ago. Run `claude` once to renew it.")
            if left <= 0 { return 3 }
        } else {
            line("   Access token has no expiry time")
        }
        line("")
        let client = UsageClient()
        line("2. Usage endpoint (\(client.url.absoluteString), one request)")
        switch await client.fetch(token: c.accessToken) {
        case .success(let json):
            let windows = UsageAPI.parse(json, showModelLimits: true)
            if windows.isEmpty {
                let keys = (json as? [String: Any]).map { $0.keys.sorted().joined(separator: ", ") } ?? "not an object"
                line("   Answered, but with no known usage windows. Keys: \(keys)")
                return 4
            }
            for key in windows.keys.sorted() {
                let w = windows[key]!
                let reset = w.resets.map { "resets \(Fmt.dayTime($0)) (in \(Fmt.duration($0.timeIntervalSince1970 - now)))" } ?? "no reset time"
                line("   \(w.title.padding(toLength: 8, withPad: " ", startingAt: 0)) \(String(format: "%5.1f", w.pct))%  \(reset)")
            }
            line("")
            line("OK: the widget can read your usage.")
            return 0
        case .failure(.http(let status)):
            line("   HTTP \(status): \(UsageAPI.httpStatus(status).1)")
            return 5
        case .failure(.connection(let e)):
            line("   Connection failed: \(e)")
            return 6
        case .failure(.unexpected(let e)):
            line("   Unexpected response: \(e)")
            return 7
        }
    }
}
