import XCTest
@testable import UsageCore

final class FirstRunTests: XCTestCase {
    func testWhichStateWhenThereIsNoSignIn() {
        XCTAssertEqual(missingSignInStatus(keychainDenied: false, failure: nil, claudeFolderExists: false).0, .setup)
        XCTAssertEqual(missingSignInStatus(keychainDenied: false, failure: nil, claudeFolderExists: true).0, .signin)
        XCTAssertEqual(missingSignInStatus(keychainDenied: true, failure: nil, claudeFolderExists: false).0, .denied)
        XCTAssertEqual(missingSignInStatus(keychainDenied: true, failure: nil, claudeFolderExists: true).0, .denied)
        let failed = missingSignInStatus(keychainDenied: false, failure: "Keychain read failed (status 1)", claudeFolderExists: true)
        XCTAssertEqual(failed.0, .error)
        XCTAssertEqual(failed.1, "Keychain read failed (status 1)")
    }

    func testTitlesMatchWindows() {
        XCTAssertEqual(emptyScreen(status: .setup, error: "").title, "Set up Claude Code first")
        XCTAssertTrue(emptyScreen(status: .setup, error: "").body.contains("Install Claude Code"))
        XCTAssertEqual(emptyScreen(status: .signin, error: "").title, "Sign in to Claude Code")
        XCTAssertTrue(emptyScreen(status: .signin, error: "").body.contains("/login"))
        XCTAssertEqual(emptyScreen(status: .expired, error: "Sign-in expired").title, "Your sign-in expired")
        XCTAssertEqual(emptyScreen(status: .denied, error: "").title, "Keychain access was denied")
        let offline = emptyScreen(status: .error, error: "Offline")
        XCTAssertEqual(offline.title, "Can't reach Anthropic")
        XCTAssertEqual(offline.body, "Offline")
    }

    func testSignedOutScreensNeverAskForASecretAndSayTerminal() {
        for status in [FetchStatus.setup, .signin, .expired, .denied] {
            let s = emptyScreen(status: status, error: "")
            let text = (s.title + " " + s.body).lowercased()
            for word in ["password", "token", "paste"] { XCTAssertFalse(text.contains(word), "\(status): \(word)") }
            XCTAssertFalse(text.contains("a terminal"), "\(status)")
        }
        for status in [FetchStatus.setup, .signin] {
            XCTAssertTrue(emptyScreen(status: status, error: "").body.contains("desktop app isn't enough"))
        }
    }

    func testButtons() {
        for status in [FetchStatus.setup, .signin, .expired] {
            XCTAssertEqual(emptyScreen(status: status, error: "").buttons, [.checkAgain, .setupGuide], "\(status)")
        }
        XCTAssertEqual(emptyScreen(status: .denied, error: "").buttons, [.checkAgain])
        XCTAssertEqual(emptyScreen(status: .error, error: "Offline").buttons, [.checkAgain])
        XCTAssertEqual(emptyScreen(status: .loading, error: "").buttons, [])
        XCTAssertEqual(setupGuideURL.absoluteString, "https://github.com/aaadnan259/ClaudeUsageWidget#before-you-start")
    }

    func testMenuBarCallToActionOnlyWhenSignedOut() {
        XCTAssertEqual(menuBarCallToAction(.setup), "Set up Claude Code")
        XCTAssertEqual(menuBarCallToAction(.signin), "Sign in to see limits")
        XCTAssertEqual(menuBarCallToAction(.expired), "Sign-in expired")
        XCTAssertEqual(menuBarCallToAction(.denied), "Allow Keychain access")
        for s in [FetchStatus.loading, .ok, .error] { XCTAssertNil(menuBarCallToAction(s)) }
    }

    func testHowSoonToLookAgain() {
        XCTAssertEqual(signInRecheck(.setup), 10)
        XCTAssertEqual(signInRecheck(.signin), 10)
        XCTAssertEqual(signInRecheck(.expired), 15)
        XCTAssertNil(signInRecheck(.denied)) // asking again would prompt again
        XCTAssertNil(signInRecheck(.ok))
    }

    func testOnlyASignInPickupWaitsForTheMinimumGap() {
        XCTAssertEqual(pickupWait(status: .expired, lastRequest: 100, now: 105), 15)
        XCTAssertEqual(pickupWait(status: .signin, lastRequest: 100, now: 130), 0)
        // offline retries start after 10 s: the gap must not stretch them to 20
        XCTAssertEqual(pickupWait(status: .error, lastRequest: 100, now: 110), 0)
        XCTAssertEqual(pickupWait(status: .ok, lastRequest: 100, now: 101), 0)
        XCTAssertEqual(UsageAPI.offlineRetry(1), 10)
    }

    func testReadsAgainOnlyWhenSomethingChanged() {
        var w = SignInWatch()
        XCTAssertTrue(w.shouldRead(stamp: "a", now: 0))
        w.didRead(stamp: "a")
        XCTAssertFalse(w.shouldRead(stamp: "a", now: 100))
        XCTAssertTrue(w.shouldRead(stamp: "b", now: 100))
        w.forget()
        XCTAssertTrue(w.shouldRead(stamp: "a", now: 100))
    }

    func testARejectedSignInIsHeldUntilItChangesRefreshOrThirtyMinutes() {
        var w = SignInWatch()
        w.didRead(stamp: "a")
        w.reject("old", now: 1000)
        XCTAssertTrue(w.isHeld("old", now: 1001))
        XCTAssertFalse(w.isHeld("new", now: 1001))
        XCTAssertFalse(w.shouldRead(stamp: "a", now: 1001))
        XCTAssertTrue(w.shouldRead(stamp: "a", now: 1000 + 1800))
        XCTAssertFalse(w.isHeld("old", now: 1000 + 1800))
        w.reject("old", now: 1000)
        w.allowRetry()
        XCTAssertFalse(w.isHeld("old", now: 1001))
        w.reject("old", now: 1000)
        w.accepted()
        XCTAssertFalse(w.isHeld("old", now: 1001))
    }
}
