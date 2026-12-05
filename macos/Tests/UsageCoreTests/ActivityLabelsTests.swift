import XCTest
@testable import UsageCore

final class ActivityLabelsTests: XCTestCase {
    /// Matches the Windows test `activity_is_labelled_as_this_pc_not_the_account`.
    func testActivityIsLabelledAsThisMacNotTheAccount() {
        XCTAssertTrue(ActivityLabels.heading.contains("THIS MAC"))
        XCTAssertTrue(ActivityLabels.note.contains("estimate") && ActivityLabels.note.contains("claude.ai"))
        // the tip explains the split, and never presents local counts as Anthropic's
        XCTAssertTrue(ActivityLabels.tip.contains("not Anthropic's figures"))
        XCTAssertTrue(ActivityLabels.tip.contains("whole account"))
        for text in [ActivityLabels.heading, ActivityLabels.note, ActivityLabels.tip] {
            let lower = text.lowercased()
            for word in ["billing", "quota", "cost"] { XCTAssertFalse(lower.contains(word), "\(word): \(text)") }
        }
    }
}
