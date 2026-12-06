import XCTest
@testable import UsageCore

/// Ports of rust/src/data/logs.rs tests, plus credentials and settings parsing.
final class ActivityScannerTests: XCTestCase {
    func line(_ mid: String, _ rid: String, _ inp: Int, _ out: Int, _ ts: String) -> String {
        #"{"timestamp":"\#(ts)","requestId":"\#(rid)","sessionId":"s1","message":{"id":"\#(mid)","usage":{"input_tokens":\#(inp),"output_tokens":\#(out),"cache_creation_input_tokens":100,"cache_read_input_tokens":999999}}}"#
    }

    func testCountsDedupesAndWaitsForCompleteLines() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-logs-\(UUID().uuidString)")
        let proj = dir.appendingPathComponent("proj")
        try FileManager.default.createDirectory(at: proj, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ts = formatISO(Date())
        let p = proj.appendingPathComponent("a.jsonl")
        var text = ""
        text += line("m1", "r1", 10, 20, ts) + "\n"
        text += line("m1", "r1", 10, 20, ts) + "\n" // streamed twice
        text += #"{"type":"user","message":{}}"# + "\n"
        text += "{not json at all \"usage\"}\n"
        text += line("m2", "r2", 1, 2, ts) + "\n"
        text += line("m3", "r3", 5, 5, ts) // partial: no newline yet
        try Data(text.utf8).write(to: p)
        let sc = ActivityScanner()
        sc.scan(root: dir)
        var st = sc.compute()
        XCTAssertEqual(st.msgs, 2)
        XCTAssertEqual(st.today, (10 + 20 + 100) + (1 + 2 + 100)) // cache reads excluded
        XCTAssertEqual(st.active, 1)
        let fh = try FileHandle(forWritingTo: p)
        try fh.seekToEnd()
        try fh.write(contentsOf: Data("\n".utf8))
        try fh.close()
        sc.scan(root: dir)
        st = sc.compute()
        XCTAssertEqual(st.msgs, 3)
        sc.scan(root: dir) // nothing new: no double counting
        XCTAssertEqual(sc.compute().msgs, 3)
    }

    func testLargeLineCountsTheSameAsASmallOne() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-logs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let ts = formatISO(Date())
        let content = String(repeating: #"text with \"usage\" in it. "#, count: 40_000) // about 1 MB
        let big = #"{"timestamp":"\#(ts)","requestId":"r1","sessionId":"s1","message":{"id":"m1","content":[{"type":"text","text":"\#(content)"}],"usage":{"input_tokens":10,"output_tokens":20,"cache_creation_input_tokens":100,"cache_read_input_tokens":999999}}}"#
        XCTAssertGreaterThan(big.utf8.count, 1_000_000)
        // several of them, so lines straddle the scanner's 4 MB read chunks
        let lines = (1...6).map { big.replacingOccurrences(of: #""m1""#, with: "\"m\($0)\"") }
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: dir.appendingPathComponent("a.jsonl"))
        let sc = ActivityScanner()
        sc.scan(root: dir)
        let st = sc.compute()
        XCTAssertEqual(st.msgs, 6)
        XCTAssertEqual(st.today, 6 * 130)
        XCTAssertEqual(st.active, 1)
    }

    func testWrongTypesCountAsMissingWithoutLosingTheLine() {
        let sc = ActivityScanner()
        let ts = formatISO(Date())
        sc.ingest(Data(#"{"timestamp":"\#(ts)","requestId":7,"message":{"id":null,"usage":{"input_tokens":true,"output_tokens":"9","cache_creation_input_tokens":4}}}"#.utf8))
        sc.ingest(Data(#"{"timestamp":"\#(ts)","message":{"id":"m","usage":[1,2]}}"#.utf8)) // no usage object: skipped
        XCTAssertEqual(sc.events.count, 1)
        XCTAssertEqual(sc.events.first?.key.message, "")
        XCTAssertEqual(sc.events.first?.key.request, "")
        XCTAssertNotNil(sc.events.first?.key.content) // neither id: keyed by the line itself
        XCTAssertEqual(sc.events.first?.value.tokens, 4)
    }

    /// Matches the Windows test `lines_without_ids_are_not_merged`.
    func testLinesWithoutIdsAreNotMerged() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-logs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        // noon today, so "5 s earlier" can't fall on yesterday
        let noon = try XCTUnwrap(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        let now = formatISO(noon), earlier = formatISO(noon.addingTimeInterval(-5))
        let same = #"{"timestamp":"\#(now)","message":{"usage":{"input_tokens":7}}}"#
        let other = #"{"timestamp":"\#(earlier)","message":{"usage":{"input_tokens":9}}}"#
        let requestOnly = #"{"timestamp":"\#(now)","requestId":"r9","message":{"usage":{"input_tokens":1,"output_tokens":0,"cache_creation_input_tokens":100}}}"#
        try Data(([same, same, other, requestOnly].joined(separator: "\n") + "\n").utf8)
            .write(to: dir.appendingPathComponent("a.jsonl"))
        let sc = ActivityScanner()
        sc.scan(root: dir, now: noon.timeIntervalSince1970 + 60)
        let st = sc.compute(at: noon.timeIntervalSince1970 + 60)
        XCTAssertEqual(st.msgs, 3)
        XCTAssertEqual(st.today, 7 + 9 + 101)
    }

    func testMissingFolderIsFine() {
        let sc = ActivityScanner()
        sc.scan(root: URL(fileURLWithPath: "/nonexistent/cuw-\(UUID().uuidString)"))
        XCTAssertEqual(sc.compute().msgs, 0)
    }

    func testFourWeeksNewestFirstWithCorrectBuckets() {
        let cal = Calendar.current
        func noon(_ daysAgo: Int) -> Double {
            let d = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
            return cal.date(byAdding: .day, value: -daysAgo, to: d)!.timeIntervalSince1970
        }
        let sc = ActivityScanner()
        for (i, (t, tok)) in [(noon(0), 10.0), (noon(6), 20.0), (noon(7), 300.0), (noon(27), 4000.0), (noon(40), 5.0)].enumerated() {
            sc.events[.init(message: String(i), request: "r")] = .init(t: t, tokens: tok, session: "s")
        }
        let st = sc.compute()
        XCTAssertEqual(st.weeks.map(\.total), [30, 300, 0, 4000])
        XCTAssertEqual(st.weeks[0].label, "Last 7 days")
        XCTAssertEqual(st.weeks[0].heat[6][12], 10)
        XCTAssertEqual(st.weeks[0].heat[0][12], 20)
        XCTAssertEqual(st.weeks[1].heat[6][12], 300)
        XCTAssertEqual(st.week, 30)
        XCTAssertEqual(st.today, 10)
    }
}

final class CredentialsTests: XCTestCase {
    func testParsesClaudeCodeBlobAndRedacts() {
        let blob = #"{"claudeAiOauth":{"accessToken":"sk-ant-oat-SECRET","refreshToken":"rt-SECRET","expiresAt":1800000000000,"subscriptionType":"pro","scopes":["user:inference"]},"mcpOAuth":{}}"#
        let c = OAuthCredentials.parse(Data(blob.utf8))!
        XCTAssertEqual(c.accessToken, "sk-ant-oat-SECRET")
        XCTAssertTrue(c.hasRefreshToken)
        XCTAssertEqual(c.plan, "Pro")
        XCTAssertFalse(c.isExpired(now: 1_799_999_999))
        XCTAssertTrue(c.isExpired(now: 1_800_000_001))
        XCTAssertFalse(String(describing: c).contains("SECRET"))
        XCTAssertFalse(String(reflecting: c).contains("SECRET"))
    }

    func testRejectsMissingOrEmptyToken() {
        XCTAssertNil(OAuthCredentials.parse(Data(#"{"claudeAiOauth":{"accessToken":""}}"#.utf8)))
        XCTAssertNil(OAuthCredentials.parse(Data(#"{"other":1}"#.utf8)))
        XCTAssertNil(OAuthCredentials.parse(Data("not json".utf8)))
    }

    func testNoExpiryMeansNotExpired() {
        XCTAssertFalse(OAuthCredentials(accessToken: "x").isExpired(now: 9e12))
    }
}

final class SettingsTests: XCTestCase {
    func testWrongTypesFallBackToDefaults() {
        let s = AppSettings(json: ["limits_refresh_seconds": true, "alert_on_reset": 1, "theme": "purple",
                                "show_model_limits": true, "menu_bar_shows_weekly": true, "unknown": 5])
        XCTAssertEqual(s.limitsRefreshSeconds, 120)
        XCTAssertTrue(s.alertOnReset)
        XCTAssertEqual(s.theme, .auto) // an unknown value falls back to the default
        XCTAssertEqual(AppSettings().theme, .auto)
        XCTAssertEqual(AppSettings(json: ["theme": "dark"]).theme, .dark) // a saved choice is kept
        XCTAssertTrue(s.showModelLimits)
        XCTAssertTrue(s.menuBarShowsWeekly)
    }

    func testIconThemeDefaultsToDarkAndFallsBack() {
        XCTAssertEqual(AppSettings().iconTheme, .dark)
        XCTAssertEqual(AppSettings(json: ["icon_theme": "light"]).iconTheme, .light)
        for bad in ["purple", "", "Light", true, 2] as [Any] {
            XCTAssertEqual(AppSettings(json: ["icon_theme": bad]).iconTheme, .dark)
        }
        XCTAssertEqual(AppSettings().json["icon_theme"] as? String, "dark")
    }

    func testLegacyDataFolderIsCopiedOnce() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-migrate-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent(Paths.legacyAppName), new = root.appendingPathComponent(Paths.appName)
        XCTAssertFalse(Paths.migrateLegacy(from: old, to: new)) // nothing to copy yet
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data(#"{"theme":"light"}"#.utf8).write(to: old.appendingPathComponent("config.json"))
        try Data("{}".utf8).write(to: old.appendingPathComponent("state.json"))
        try Data("old log".utf8).write(to: old.appendingPathComponent("widget.log"))
        XCTAssertTrue(Paths.migrateLegacy(from: old, to: new))
        XCTAssertEqual(try String(contentsOf: new.appendingPathComponent("config.json"), encoding: .utf8), #"{"theme":"light"}"#)
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.appendingPathComponent("state.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: new.appendingPathComponent("widget.log").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.appendingPathComponent("config.json").path)) // left as it was
        try Data(#"{"theme":"dark"}"#.utf8).write(to: new.appendingPathComponent("config.json"))
        XCTAssertFalse(Paths.migrateLegacy(from: old, to: new)) // never again, never overwrites
        XCTAssertEqual(try String(contentsOf: new.appendingPathComponent("config.json"), encoding: .utf8), #"{"theme":"dark"}"#)
    }

    func testRefreshIntervalHasAFloor() {
        XCTAssertEqual(AppSettings(json: ["limits_refresh_seconds": 5]).limitsRefreshSeconds, 30)
    }

    func testRoundTripWithoutBOM() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-cfg-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var s = AppSettings()
        s.limitsRefreshSeconds = 300
        s.theme = .light
        s.iconTheme = .light
        try s.save(to: url)
        let bytes = try Data(contentsOf: url)
        XCTAssertNotEqual(Array(bytes.prefix(3)), [0xEF, 0xBB, 0xBF])
        XCTAssertEqual(AppSettings.load(from: url), s)
    }
}
