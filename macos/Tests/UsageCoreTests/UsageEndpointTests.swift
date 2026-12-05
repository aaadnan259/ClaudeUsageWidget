import XCTest
@testable import UsageCore

/// Copied from the Windows app's `is_loopback_url` test.
final class LoopbackURLTests: XCTestCase {
    func testAcceptsOnlyThisMachine() {
        for s in ["http://127.0.0.1:8765/usage", "https://localhost/x", "HTTP://LOCALHOST:1/", "http://[::1]:9/token",
                  "http://127.0.0.1"] {
            XCTAssertTrue(UsageAPI.isLoopbackURL(s), s)
        }
    }

    func testRejectsEverythingElse() {
        for s in ["https://api.anthropic.com/api/oauth/usage", "http://127.0.0.1.evil.com/", "http://localhost.evil.com/",
                  "http://evil.com/?h=127.0.0.1", "http://127.0.0.1@evil.com/", "http://user:pw@localhost/",
                  "http://evil.com#@127.0.0.1", "http://127.0.0.1:80x/", "http://127.0.0.1:/", "http://[::1].evil.com/",
                  "http://127.0.0.2/", "ftp://127.0.0.1/", "file:///C:/x", "127.0.0.1:8765", "",
                  // not in the Windows list: backslash, an unclosed bracket, an @ with a combining mark
                  "http://localhost\\@evil.com/", "http://[::1/", "http://localhost:1@\u{301}evil.com/"] {
            XCTAssertFalse(UsageAPI.isLoopbackURL(s), s)
        }
    }

    func testRefusedOverrideFallsBackToTheRealEndpoint() {
        let refused = UsageAPI.endpoint(override: "http://evil.com/")
        XCTAssertEqual(refused.url, UsageAPI.usageURL)
        XCTAssertTrue(refused.ignored)
        let none = UsageAPI.endpoint(override: nil)
        XCTAssertEqual(none.url, UsageAPI.usageURL)
        XCTAssertFalse(none.ignored)
        let local = UsageAPI.endpoint(override: " http://127.0.0.1:8765/usage\n")
        XCTAssertEqual(local.url.absoluteString, "http://127.0.0.1:8765/usage")
        XCTAssertFalse(local.ignored)
    }
}
