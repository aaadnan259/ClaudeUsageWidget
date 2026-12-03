import XCTest
@testable import UsageCore

final class CardStateTests: XCTestCase {
    private func temp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cuw-state-\(UUID().uuidString).json")
    }

    func testViewDefaultsToRings() {
        XCTAssertEqual(CardState.loadView(from: temp()), "rings")
    }

    func testViewIsSavedAndOtherKeysAreKept() throws {
        let url = temp()
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"alerted": 75, "view": "rings"}"#.utf8).write(to: url)
        CardState.saveView("bars", to: url)
        XCTAssertEqual(CardState.loadView(from: url), "bars")
        let o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(o["alerted"] as? Int, 75)
    }
}
