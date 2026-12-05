import CryptoKit
import Foundation

// First run and sign-in problems: which screen to show, what it says, and when to look
// again. The screens match `empty_text` / `empty_buttons` in rust/src/ui/card.rs. The
// widget never asks for credentials and never opens a terminal: the person signs in with
// Claude Code themselves.

/// The status when reading the sign-in found nothing usable.
/// - denied: the person refused the Keychain prompt (macOS only).
/// - failure: the Keychain couldn't be read for another reason.
/// - Otherwise: not set up (no Claude Code folder) or just not signed in.
public func missingSignInStatus(keychainDenied: Bool, failure: String?, claudeFolderExists: Bool) -> (FetchStatus, String) {
    if keychainDenied { return (.denied, "Keychain access was denied") }
    if let failure { return (.error, failure) }
    return (claudeFolderExists ? .signin : .setup, "")
}

public enum EmptyButton: String, Sendable {
    case checkAgain = "Check again"
    case setupGuide = "Setup guide"
}

/// What the card shows when there are no numbers.
public struct EmptyScreen: Equatable, Sendable {
    public var title: String
    public var body: String
    public var buttons: [EmptyButton]
}

public let setupGuideURL = URL(string: "https://github.com/aaadnan259/ClaudeUsageWidget#before-you-start")!

private let desktopNote = "Signing in to the Claude desktop app isn't enough: the widget uses Claude Code's sign-in."

public func emptyScreen(status: FetchStatus, error: String) -> EmptyScreen {
    let help: [EmptyButton] = [.checkAgain, .setupGuide]
    switch status {
    case .setup:
        return EmptyScreen(title: "Set up Claude Code first", body: """
            The widget reads your limits through Claude Code, Anthropic's command-line tool.
            1. Install Claude Code (see Setup guide).
            2. In Terminal, run claude and type /login.
            3. Your limits appear here within seconds.
            \(desktopNote)
            """, buttons: help)
    case .signin:
        return EmptyScreen(title: "Sign in to Claude Code", body: """
            1. Open Terminal and run claude.
            2. Type /login and finish in your browser.
            3. Your limits appear here within seconds, no restart needed.
            \(desktopNote)
            """, buttons: help)
    case .expired:
        return EmptyScreen(title: "Your sign-in expired",
                           body: "Run claude in Terminal: it renews the sign-in, and the widget picks it up by itself. If it asks, type /login.",
                           buttons: help)
    case .denied:
        return EmptyScreen(title: "Keychain access was denied",
                           body: "Click Check again, then choose Always Allow when macOS asks.", buttons: [.checkAgain])
    case .loading:
        return EmptyScreen(title: "Loading…", body: "", buttons: [])
    case .ok, .error:
        return EmptyScreen(title: "Can't reach Anthropic", body: error, buttons: [.checkAgain])
    }
}

/// The menu bar text while signed out with no numbers to show (the Windows pill's titles).
public func menuBarCallToAction(_ status: FetchStatus) -> String? {
    switch status {
    case .setup: return "Set up Claude Code"
    case .signin: return "Sign in to see limits"
    case .expired: return "Sign-in expired"
    case .denied: return "Allow Keychain access"
    case .loading, .ok, .error: return nil
    }
}

/// How often to look for a new sign-in, without sending anything. nil = the normal
/// refresh interval.
public func signInRecheck(_ status: FetchStatus) -> Double? {
    switch status {
    case .setup, .signin: return 10
    case .expired: return 15
    case .loading, .ok, .error, .denied: return nil
    }
}

/// How long to hold a newly found sign-in so requests stay `minGap` apart. Only for a
/// pickup while signed out: offline retries (10 s first) and the others keep their own
/// schedule, as on Windows.
public func pickupWait(status: FetchStatus, lastRequest: Double, now: Double) -> Double {
    guard signInRecheck(status) != nil else { return 0 }
    return max(lastRequest + UsageAPI.minGap - now, 0)
}

/// Decides when the stored sign-in is worth reading again, and keeps a rejected one from
/// being re-sent. `stamp` describes the sources without their secrets (item dates, file
/// time): if it hasn't changed there is nothing new to read, so macOS isn't asked again.
public struct SignInWatch: Sendable {
    private var stamp: String?
    /// SHA-256 of a rejected access token. In memory only, never logged.
    private var rejected: Data?
    private var rejectedUntil: Double = 0

    public init() {}

    /// True if the sources changed since the last read, or a rejected sign-in's hold ran out.
    public func shouldRead(stamp new: String, now: Double) -> Bool {
        stamp != new || (rejected != nil && now >= rejectedUntil)
    }

    public mutating func didRead(stamp new: String) { stamp = new }

    /// Read again next time whatever the stamp says (Check again, wake).
    public mutating func forget() { stamp = nil }

    /// The server refused this sign-in: don't send it again for 30 minutes.
    public mutating func reject(_ accessToken: String, now: Double) {
        rejected = Self.digest(accessToken)
        rejectedUntil = now + 1800
    }

    /// An explicit refresh may retry it, in case the refusal was a server hiccup.
    public mutating func allowRetry() { rejectedUntil = 0 }

    public func isHeld(_ accessToken: String, now: Double) -> Bool {
        rejected == Self.digest(accessToken) && now < rejectedUntil
    }

    public mutating func accepted() {
        rejected = nil
        rejectedUntil = 0
    }

    private static func digest(_ s: String) -> Data { Data(SHA256.hash(data: Data(s.utf8))) }
}
