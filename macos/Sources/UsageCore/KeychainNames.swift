import CryptoKit
import Foundation

/// The names of Claude Code's sign-in item in the login Keychain.
public enum ClaudeKeychain {
    public static let service = "Claude Code-credentials"

    /// Where to look, in order. With `CLAUDE_CONFIG_DIR` set, Claude Code adds
    /// "-" and the first 8 hex characters of SHA-256 over that value: exactly as set
    /// (a trailing slash counts), in composed (NFC) form. Confirmed with Claude Code
    /// 2.1.337 on macOS. The plain name stays as the fallback.
    public static func serviceNames(configDir: String?) -> [String] {
        guard let dir = configDir, !dir.isEmpty else { return [service] }
        let digest = SHA256.hash(data: Data(dir.precomposedStringWithCanonicalMapping.utf8))
        let suffix = digest.prefix(4).map { String(format: "%02x", $0) }.joined()
        return ["\(service)-\(suffix)", service]
    }
}
