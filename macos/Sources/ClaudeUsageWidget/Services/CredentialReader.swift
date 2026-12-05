import Foundation
import UsageCore

/// Finds Claude Code's existing sign-in. Read-only: the widget never renews, rewrites or
/// deletes it, and never asks for a password itself.
///
/// Where it looks, in order:
/// 1. The login Keychain item Claude Code creates on macOS (generic password, service
///    `Claude Code-credentials`; with `CLAUDE_CONFIG_DIR` set, the suffixed name first,
///    see `ClaudeKeychain`). It's read with Apple's `/usr/bin/security` tool, the same
///    way Claude Code writes it. If macOS shows a Keychain prompt, that's macOS asking, not
///    this app; "Deny" is respected (the widget then waits 30 minutes, or for "Refresh",
///    before asking again).
/// 2. `~/.claude/.credentials.json` (or `$CLAUDE_CONFIG_DIR/.credentials.json`), which
///    Claude Code uses where no Keychain is available.
///
/// The token travels over a pipe: never on a command line, in the log or on disk.
enum CredentialReader {
    static var keychainServices: [String] {
        ClaudeKeychain.serviceNames(configDir: ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"])
    }

    enum Source: String, Sendable {
        case keychain = "macOS Keychain"
        case file = "credentials file"
        case none = "none"
    }

    struct Result: Sendable {
        var credentials: OAuthCredentials?
        var source: Source
        /// The Keychain item the sign-in came from.
        var service: String?
        /// Why nothing usable was found, in words for the user (nil = nothing to report).
        var problem: String?
        /// The user (or policy) refused Keychain access.
        var keychainDenied = false
        /// The Keychain couldn't be read for some other reason (not a missing item).
        var failure: String?
    }

    /// CUW_NO_KEYCHAIN (testing only): never touch the real Keychain, so a test with a
    /// fake Claude Code folder can't pick up the real sign-in. It only takes access away.
    private static var keychainOff: Bool { ProcessInfo.processInfo.environment["CUW_NO_KEYCHAIN"] != nil }

    /// Whether Claude Code has a folder here at all. A test sign-in file counts, as on Windows.
    static var claudeFolderExists: Bool {
        if let p = ProcessInfo.processInfo.environment["CUW_CREDS_PATH"], !p.isEmpty { return true }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: Paths.claudeDir.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Describes where a sign-in could come from, without reading one: each Keychain
    /// item's modification date (attributes only, which never prompts) and the file's
    /// time and size. Unchanged means there is nothing new to read.
    static func stamp(skipKeychain: Bool) -> String {
        var parts = ["folder \(claudeFolderExists)"]
        let override = ProcessInfo.processInfo.environment["CUW_CREDS_PATH"].flatMap { $0.isEmpty ? nil : $0 }
        if override == nil, !skipKeychain, !keychainOff {
            parts += keychainServices.map { "\($0) \(itemDate(service: $0))" }
        }
        let file = override.map { URL(fileURLWithPath: $0) } ?? Paths.claudeDir.appendingPathComponent(".credentials.json")
        if let a = try? FileManager.default.attributesOfItem(atPath: file.path) {
            parts.append("file \((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0) \(a[.size] ?? 0)")
        } else {
            parts.append("no file")
        }
        return parts.joined(separator: "; ")
    }

    /// `security find-generic-password` without `-w` or `-d`: attributes only.
    private static func itemDate(service: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", service]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return "unavailable" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return "status \(p.terminationStatus)" }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").first { $0.contains("\"mdat\"") }.map(String.init) ?? "present"
    }

    static func read(skipKeychain: Bool = false) -> Result {
        // CUW_CREDS_PATH (testing only): a fake credentials file; the Keychain is skipped.
        if let p = ProcessInfo.processInfo.environment["CUW_CREDS_PATH"], !p.isEmpty {
            return readFile(URL(fileURLWithPath: p))
        }
        var denied = false
        var keychainProblem: String?
        var failure: String?
        if !skipKeychain, !keychainOff {
            // A missing item, or one without a token, moves on to the next name. A refusal
            // or a failure stops there: asking again under another name would prompt twice.
            search: for service in keychainServices {
                switch readKeychain(service: service) {
                case .found(let data):
                    if let c = OAuthCredentials.parse(data) {
                        return Result(credentials: c, source: .keychain, service: service)
                    }
                    keychainProblem = "The Keychain sign-in has no access token. Run `claude` in Terminal and sign in with /login."
                case .notFound:
                    continue
                case .denied:
                    denied = true
                    keychainProblem = "Keychain access was denied"
                    break search
                case .failed(let why):
                    keychainProblem = why
                    failure = why
                    break search
                }
            }
        }
        var r = readFile(Paths.claudeDir.appendingPathComponent(".credentials.json"))
        if r.credentials == nil {
            r.problem = keychainProblem ?? r.problem
            r.keychainDenied = denied
            r.failure = failure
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
    static func readKeychain(service: String) -> KeychainOutcome {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", service, "-w"]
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
