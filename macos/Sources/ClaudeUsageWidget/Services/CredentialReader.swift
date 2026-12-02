import Foundation
import UsageCore

/// Finds Claude Code's existing sign-in. Read-only: the widget never renews, rewrites or
/// deletes it, and never asks for a password itself.
///
/// Where it looks, in order:
/// 1. The login Keychain item Claude Code creates on macOS (generic password, service
///    `Claude Code-credentials`). It's read with Apple's `/usr/bin/security` tool, the same
///    way Claude Code writes it. If macOS shows a Keychain prompt, that's macOS asking, not
///    this app; "Deny" is respected (the widget then waits 30 minutes, or for "Refresh",
///    before asking again).
/// 2. `~/.claude/.credentials.json` (or `$CLAUDE_CONFIG_DIR/.credentials.json`), which
///    Claude Code uses where no Keychain is available.
///
/// The token travels over a pipe: never on a command line, in the log or on disk.
enum CredentialReader {
    static let keychainService = "Claude Code-credentials"

    enum Source: String, Sendable {
        case keychain = "macOS Keychain"
        case file = "credentials file"
        case none = "none"
    }

    struct Result: Sendable {
        var credentials: OAuthCredentials?
        var source: Source
        /// Why nothing usable was found, in words for the user (nil = nothing to report).
        var problem: String?
        /// The user (or policy) refused Keychain access.
        var keychainDenied = false
    }

    static func read(skipKeychain: Bool = false) -> Result {
        // CUW_CREDS_PATH (testing only): a fake credentials file; the Keychain is skipped.
        if let p = ProcessInfo.processInfo.environment["CUW_CREDS_PATH"], !p.isEmpty {
            return readFile(URL(fileURLWithPath: p))
        }
        var denied = false
        var keychainProblem: String?
        if !skipKeychain {
            switch readKeychain() {
            case .found(let data):
                if let c = OAuthCredentials.parse(data) { return Result(credentials: c, source: .keychain) }
                keychainProblem = "The Keychain sign-in has no access token. Run `claude` in Terminal and sign in with /login."
            case .notFound:
                break
            case .denied:
                denied = true
                keychainProblem = "Keychain access was denied"
            case .failed(let why):
                keychainProblem = why
            }
        }
        var r = readFile(Paths.claudeDir.appendingPathComponent(".credentials.json"))
        if r.credentials == nil {
            r.problem = keychainProblem ?? r.problem
            r.keychainDenied = denied
        }
        return r
    }

    private static func readFile(_ url: URL) -> Result {
        guard let data = try? Data(contentsOf: url) else { return Result(credentials: nil, source: .none) }
        guard let c = OAuthCredentials.parse(data) else {
            return Result(credentials: nil, source: .none, problem: "The credentials file has no access token")
        }
        return Result(credentials: c, source: .file)
    }

    enum KeychainOutcome {
        case found(Data)
        case notFound
        case denied
        case failed(String)
    }

    /// `security find-generic-password -s <service> -w` prints the item's secret on stdout.
    /// Exit status 44 = no such item; 51 / 128 = the user cancelled or denied the prompt.
    static func readKeychain() -> KeychainOutcome {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", keychainService, "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice // an unread pipe could fill and block the tool
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return .failed("Couldn't run the Keychain tool") }
        // A Keychain prompt can wait for the user; give up after 2 minutes rather than hang.
        let watchdog = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: watchdog)
        var data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        watchdog.cancel()
        switch p.terminationStatus {
        case 0:
            while let last = data.last, last == 0x0A || last == 0x0D { data.removeLast() }
            return data.isEmpty ? .notFound : .found(data)
        case 44:
            return .notFound
        case 51, 128:
            return .denied
        default:
            if p.terminationReason == .uncaughtSignal { return .failed("The Keychain didn't answer") }
            return .failed("Keychain read failed (status \(p.terminationStatus))")
        }
    }
}
