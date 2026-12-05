import XCTest
@testable import UsageCore

/// Expected suffixes computed independently: `printf %s "<dir>" | shasum -a 256`.
final class KeychainNamesTests: XCTestCase {
    private let plain = "Claude Code-credentials"

    func testWithoutAConfigDirOnlyThePlainName() {
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: nil), [plain])
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: ""), [plain])
    }

    func testSuffixedNameFirstThenThePlainOne() {
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: "/Users/someone/claude-work"), ["\(plain)-66b5192d", plain])
    }

    func testTheValueIsHashedAsSet() {
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: "/Users/someone/claude-work/").first, "\(plain)-76a13633")
    }

    func testAccentsAreComposedBeforeHashing() {
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: "/Users/someone/cafe\u{301}").first, "\(plain)-67eff86d")
        XCTAssertEqual(ClaudeKeychain.serviceNames(configDir: "/Users/someone/caf\u{e9}").first, "\(plain)-67eff86d")
    }
}
