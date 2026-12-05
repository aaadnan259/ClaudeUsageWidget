import XCTest
@testable import UsageCore

/// Ports of the tests in rust/src/model.rs and rust/src/data/history.rs.
final class ModelTests: XCTestCase {
    let utc = TimeZone(identifier: "UTC")!

    func win(_ pct: Double, resetsIn: Double, now: Double, title: String = "Session") -> UsageWindow {
        UsageWindow(title: title, sub: "", short: "5h", pct: pct, resets: Date(timeIntervalSince1970: now + resetsIn))
    }

    func snap(_ windows: [String: UsageWindow], _ status: FetchStatus, updated: Double?) -> LimitsSnapshot {
        LimitsSnapshot(windows: windows, plan: "Pro", status: status, error: "", updated: updated)
    }

    /// Ten samples a minute apart ending 60 s before `now`, rising `perMin` from `from`.
    func rising(now: Double, resets: Double, from: Double, perMin: Double) -> History {
        let r = formatISO(Date(timeIntervalSince1970: resets))
        return History(samples: (0..<10).map { i in
            Sample(t: now - 600 + Double(i) * 60, w: ["five_hour": .init(pct: from + perMin * Double(i), resets: r)])
        })
    }

    func testForecastTextAndChartAgree() {
        let n = epochNow()
        let resets = n + 3 * 3600
        let h = rising(now: n, resets: resets, from: 40, perMin: 1)
        let m = buildModel(snap(["five_hour": win(49, resetsIn: 3 * 3600, now: n)], .ok, updated: n), history: h, interval: 120, now: n)
        XCTAssertEqual(m.verdict, .hit)
        let tl = try! XCTUnwrap(m.timeline)
        XCTAssertTrue(tl.hit)
        let start = resets - fiveHours
        let chartEta = start + tl.projection!.t * fiveHours - n
        XCTAssertEqual(chartEta, m.eta!, accuracy: 5)
        XCTAssertEqual(m.forecast?.text, "At this pace, limit in \(Fmt.eta(m.eta!))")
    }

    func testWindowThatResetSinceLastFetchIsPending() {
        let n = 1_800_000_000.0
        let m = buildModel(snap(["five_hour": win(80, resetsIn: -60, now: n)], .ok, updated: n - 3600),
                           history: History(), interval: 120, now: n)
        let r = m.rows[0]
        XCTAssertTrue(r.pending)
        XCTAssertNil(r.pctInt)
        XCTAssertEqual(r.pctText, "—")
        XCTAssertEqual(r.resetShort, "updating")
        XCTAssertNil(m.forecast)
        XCTAssertNil(m.timeline)
    }

    func testStalePausesForecastAndProjection() {
        let n = epochNow()
        let h = rising(now: n - 900, resets: n + 3 * 3600, from: 40, perMin: 1)
        let m = buildModel(snap(["five_hour": win(49, resetsIn: 3 * 3600, now: n)], .error, updated: n - 900),
                           history: h, interval: 120, now: n)
        XCTAssertEqual(m.verdict, .stale)
        XCTAssertEqual(m.forecast?.text, "Forecast paused until data refreshes")
        XCTAssertNil(m.timeline?.projection)
        XCTAssertEqual(m.fresh.state, .stale)
    }

    func testFlatUsageHasNoExhaustionTime() {
        let n = epochNow()
        let h = rising(now: n, resets: n + 3 * 3600, from: 40, perMin: 0)
        let m = buildModel(snap(["five_hour": win(40, resetsIn: 3 * 3600, now: n)], .ok, updated: n), history: h, interval: 120, now: n)
        XCTAssertEqual(m.verdict, .steady)
        XCTAssertNil(m.eta)
        XCTAssertEqual(m.timeline?.projection, SeriesPoint(t: 1, pct: 40))
    }

    func testValuesReachModelUnchangedAndOrdered() {
        let n = 1_800_000_000.0
        let m = buildModel(snap(["seven_day": win(22.04, resetsIn: 3 * 86400, now: n, title: "Weekly"),
                                 "five_hour": win(18, resetsIn: 3600, now: n)], .ok, updated: n),
                           history: History(), interval: 120, now: n, tz: utc)
        XCTAssertEqual(m.rows.map(\.key), ["five_hour", "seven_day"])
        XCTAssertEqual(m.rows[1].pct, 22.0)
        XCTAssertEqual(m.rows[1].pctInt, 22)
        XCTAssertEqual(m.rows[0].resetLong, "Resets in 1h 0m")
        XCTAssertEqual(m.intervalLabel, "2 min")
    }

    func testActualLineEndsAtLastFetch() {
        let n = epochNow()
        let h = rising(now: n - 600, resets: n + 3 * 3600, from: 40, perMin: 1)
        let tl = buildTimeline(history: h, five: win(49, resetsIn: 3 * 3600, now: n), eta: nil, updated: n - 600, now: n)!
        XCTAssertLessThan(tl.lastX, tl.nowX)
        XCTAssertEqual(tl.points.last?.t, tl.lastX)
        XCTAssertNil(tl.projection)
    }

    func testNoRowsMeansNoFreshness() {
        let m = buildModel(LimitsSnapshot(status: .signin), history: History(), interval: 120, now: epochNow())
        XCTAssertTrue(m.rows.isEmpty)
        XCTAssertEqual(m.fresh.state, .none)
        XCTAssertTrue(emptyScreen(status: .signin, error: "").body.contains("/login"))
    }

    func testClockFormatting() {
        // 2026-11-26 15:05 UTC is a Thursday
        let d = Date(timeIntervalSince1970: 1_795_705_500)
        XCTAssertEqual(Fmt.clock(d, tz: utc), "3:05 PM")
        XCTAssertEqual(Fmt.dayTime(d, now: d.addingTimeInterval(-3600), tz: utc), "3:05 PM")
        XCTAssertEqual(Fmt.dayTime(d, now: d.addingTimeInterval(-86400), tz: utc), "tomorrow 3:05 PM")
        XCTAssertEqual(Fmt.dayTime(d, now: d.addingTimeInterval(-3 * 86400), tz: utc), "Thu 3:05 PM")
        XCTAssertEqual(Fmt.shortDay(d, now: d.addingTimeInterval(-3 * 86400), tz: utc), "Thu 3PM")
    }

    func testCountdownAcrossDaylightSavingIsAbsolute() {
        // Countdowns are plain elapsed seconds, so a DST change can't skew them;
        // only the wall-clock label follows the zone's offset.
        let ny = TimeZone(identifier: "America/New_York")!
        // 2026-11-01 06:30 UTC = 01:30 EST, after the fall-back at 06:00 UTC
        let reset = Date(timeIntervalSince1970: 1_793_514_600)
        let now = reset.timeIntervalSince1970 - 2 * 3600
        let m = buildModel(snap(["five_hour": UsageWindow(title: "Session", sub: "", short: "5h", pct: 10, resets: reset)], .ok, updated: now),
                           history: History(), interval: 120, now: now, tz: ny)
        XCTAssertEqual(m.rows[0].resetLong, "Resets in 2h 0m")
        XCTAssertEqual(Fmt.clock(reset, tz: ny), "1:30 AM")
    }
}

final class HistoryTests: XCTestCase {
    func sample(_ t: Double, _ key: String, _ pct: Double, resets: Double) -> Sample {
        Sample(t: t, w: [key: .init(pct: pct, resets: formatISO(Date(timeIntervalSince1970: resets)))])
    }

    func testSeriesToleratesResetJitter() {
        let r = 1_800_000_000.0
        let h = History(samples: [sample(1, "five_hour", 1, resets: r), sample(2, "five_hour", 2, resets: r + 20),
                                  sample(3, "five_hour", 3, resets: r - 5 * 3600)])
        XCTAssertEqual(h.series("five_hour", resets: Date(timeIntervalSince1970: r)).count, 2)
    }

    func testPrevPeakOnlyPreviousWindow() {
        let cur = 1_800_000_000.0, d = 86400.0
        let h = History(samples: [
            sample(cur - 20 * d, "seven_day", 95, resets: cur - 14 * d),
            sample(cur - 13 * d, "seven_day", 40, resets: cur - 7 * d),
            sample(cur - 12 * d, "seven_day", 81.6, resets: cur - 7 * d + 20),
            sample(cur - 2 * d, "seven_day", 50, resets: cur),
        ])
        XCTAssertEqual(h.prevWindowPeak("seven_day", resets: Date(timeIntervalSince1970: cur)), 81.6)
        let none = History(samples: [sample(cur - d, "seven_day", 50, resets: cur)])
        XCTAssertNil(none.prevWindowPeak("seven_day", resets: Date(timeIntervalSince1970: cur)))
    }

    func testThinHistoryHasNoEstimate() {
        let n = 1_800_000_000.0
        let h = History(samples: [sample(n - 60, "five_hour", 40, resets: n + 3600)])
        let w = UsageWindow(title: "S", sub: "", short: "5h", pct: 40, resets: Date(timeIntervalSince1970: n + 3600))
        XCTAssertNil(h.etaSeconds("five_hour", window: w, at: n))
    }

    func testAddPersistsSkipsRepeatsAndReloads() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-hist-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("history.jsonl")
        let n = epochNow()
        let w = ["five_hour": UsageWindow(title: "Session", sub: "", short: "5h", pct: 12.344, resets: Date(timeIntervalSince1970: n + 3600))]
        let h = History.load(fileURL: file, now: n)
        h.add(t: n, windows: w)
        h.add(t: n + 60, windows: w) // unchanged within 5 min: skipped
        XCTAssertEqual(h.count, 1)
        // a partial (crashed) line at the end is ignored on reload
        let fh = try FileHandle(forWritingTo: file)
        try fh.seekToEnd()
        try fh.write(contentsOf: Data("{\"t\":1,\"w\":{\"five".utf8))
        try fh.close()
        let again = History.load(fileURL: file, now: n)
        XCTAssertEqual(again.count, 1)
        XCTAssertEqual(again.lastWindows(now: Date(timeIntervalSince1970: n))["five_hour"]?.pct, 12.34)
    }

    func testLastWindowsDropsPassedResets() {
        let n = 1_800_000_000.0
        let h = History(samples: [Sample(t: n - 10, w: [
            "five_hour": .init(pct: 50, resets: formatISO(Date(timeIntervalSince1970: n - 1))),
            "seven_day": .init(pct: 20, resets: formatISO(Date(timeIntervalSince1970: n + 86400))),
        ])])
        let w = h.lastWindows(now: Date(timeIntervalSince1970: n))
        XCTAssertNil(w["five_hour"])
        XCTAssertEqual(w["seven_day"]?.title, "Weekly")
    }

    func testFormatISORoundTrips() {
        for t in [1_795_705_200.0, 1_795_705_200.5, 1_795_705_200.123456] {
            let s = formatISO(Date(timeIntervalSince1970: t))
            XCTAssertTrue(s.hasSuffix("+00:00"))
            XCTAssertEqual(parseISO(s)!.timeIntervalSince1970, t, accuracy: 1e-5)
        }
        XCTAssertEqual(formatISO(Date(timeIntervalSince1970: 1_795_705_200)), "2026-11-26T15:00:00+00:00")
        XCTAssertEqual(formatISO(Date(timeIntervalSince1970: 1_795_705_200.5)), "2026-11-26T15:00:00.500+00:00")
    }
}
