import XCTest
@testable import UsageCore

/// V1_AUDIT section E: files changing under the scanner, many projects, and the heatmap
/// across time zones, daylight-saving changes and a dataset with known answers.
final class ScannerRobustnessTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("cuw-robust-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    // MARK: helpers

    private func line(_ id: String, _ tokens: Int, _ t: Date, session: String = "s1") -> String {
        #"{"timestamp":"\#(formatISO(t))","requestId":"r-\#(id)","sessionId":"\#(session)","message":{"id":"m-\#(id)","usage":{"input_tokens":\#(tokens)}}}"# + "\n"
    }

    private func write(_ text: String, to url: URL, atomically: Bool = false) throws {
        try Data(text.utf8).write(to: url, options: atomically ? .atomic : [])
    }

    private func append(_ data: Data, to url: URL) throws {
        let fh = try FileHandle(forWritingTo: url)
        defer { try? fh.close() }
        try fh.seekToEnd()
        try fh.write(contentsOf: data)
    }

    private func calendar(_ zone: String) throws -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return c
    }

    private func date(_ c: Calendar, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)))
    }

    private func total(_ sc: ActivityScanner) -> Double { sc.events.values.reduce(0) { $0 + $1.tokens } }

    // MARK: files changing under the scanner

    func testTruncatedFileIsReadAgainAndItsHalfLineDropped() throws {
        let p = dir.appendingPathComponent("a.jsonl")
        let now = Date()
        let half = String(line("half", 1000, now).prefix(60))
        try write(line("1", 1, now) + line("2", 2, now) + half, to: p)
        let sc = ActivityScanner()
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), 3)
        try write(line("3", 4, now), to: p) // shorter than before
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), 7) // what was counted stays; the new line isn't glued to the old half
        sc.scan(root: dir)
        XCTAssertEqual(sc.events.count, 3)
    }

    func testReplacedByALongerFileIsReadFromTheStart() throws {
        let p = dir.appendingPathComponent("a.jsonl")
        let now = Date()
        try write(line("1", 1, now), to: p)
        let sc = ActivityScanner()
        sc.scan(root: dir)
        // another file under the same name (a rename over it), longer than what was read
        try write(line("2", 2, now) + line("3", 4, now) + line("1", 1, now), to: p, atomically: true)
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), 7)
        XCTAssertEqual(sc.events.count, 3)
    }

    func testDeletedFileKeepsWhatWasCountedAndANewOneIsRead() throws {
        let p = dir.appendingPathComponent("a.jsonl")
        try write(line("1", 1, Date()), to: p)
        let sc = ActivityScanner()
        sc.scan(root: dir)
        try FileManager.default.removeItem(at: p)
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), 1)
        try write(line("2", 2, Date()), to: p)
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), 3)
    }

    func testScanningWhileAnotherThreadWrites() throws {
        let p = dir.appendingPathComponent("a.jsonl")
        try write("", to: p)
        let now = Date(), count = 600
        let text = Data((0..<count).map { line("\($0)", 1, now) }.joined().utf8)
        let done = expectation(description: "writer")
        let lock = NSLock()
        var finished = false, halfway = false
        let scanned = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            var at = 0, step = 0
            while at < text.count {
                step += 1
                let n = min(1 + (step * 97) % 400, text.count - at) // pieces that split lines anywhere
                try? self.append(text.subdata(in: at..<(at + n)), to: p)
                at += n
                if at >= text.count / 2, !halfway { // at least one scan sees a half-written file
                    lock.lock(); halfway = true; lock.unlock()
                    _ = scanned.wait(timeout: .now() + 20)
                }
                if step % 8 == 0 { usleep(500) }
            }
            lock.lock(); finished = true; lock.unlock()
            done.fulfill()
        }
        let sc = ActivityScanner()
        var seen = 0, sawPartial = false, released = false
        while true {
            lock.lock(); let stop = finished, waiting = halfway; lock.unlock()
            sc.scan(root: dir)
            if waiting, !released {
                sawPartial = sc.events.count > 0 && sc.events.count < count
                released = true
                scanned.signal()
            }
            XCTAssertGreaterThanOrEqual(sc.events.count, seen)
            seen = sc.events.count
            if stop { break }
        }
        wait(for: [done], timeout: 30)
        XCTAssertEqual(sc.events.count, count)
        XCTAssertEqual(total(sc), Double(count))
        XCTAssertTrue(sawPartial)
    }

    // MARK: many projects

    func testManyProjectsNestedFoldersAndCopiedHistory() throws {
        let now = Date()
        let shared = line("shared", 1_000_000, now) // a resumed session copies earlier lines into a new file
        for p in 0..<200 {
            let proj = dir.appendingPathComponent("-Users-me-project-\(p)")
            let sub = proj.appendingPathComponent("session/subagents")
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try write(line("\(p)-a", 1, now) + shared, to: proj.appendingPathComponent("one.jsonl"))
            try write(line("\(p)-b", 10, now), to: proj.appendingPathComponent("two.jsonl"))
            try write(line("\(p)-c", 100, now), to: sub.appendingPathComponent("agent.jsonl"))
            try write(line("\(p)-ignored", 5000, now), to: proj.appendingPathComponent("notes.json"))
        }
        let sc = ActivityScanner()
        sc.scan(root: dir)
        XCTAssertEqual(sc.events.count, 200 * 3 + 1)
        XCTAssertEqual(total(sc), Double(200 * 111 + 1_000_000))
        sc.scan(root: dir)
        XCTAssertEqual(total(sc), Double(200 * 111 + 1_000_000))
    }

    // MARK: the heatmap

    func testDayAndHourFollowTheTimeZone() throws {
        let utc = try calendar("UTC")
        let sc = ActivityScanner()
        let late = try date(utc, 3, 1, 23, 30)
        sc.events[.init(message: "a", request: "r")] = .init(t: late.timeIntervalSince1970, tokens: 5, session: "")
        let at = try date(utc, 3, 2, 12).timeIntervalSince1970
        for (zone, day, hour) in [("UTC", 5, 23), ("Asia/Kathmandu", 6, 5), ("America/Los_Angeles", 5, 15),
                                  ("Pacific/Kiritimati", 5, 13)] {
            // Kiritimati is UTC+14: both the event and "now" are a day later there
            let st = sc.compute(at: at, calendar: try calendar(zone))
            XCTAssertEqual(st.weeks[0].heat[day][hour], 5, zone)
            XCTAssertEqual(st.today, day == 6 ? 5 : 0, zone)
        }
    }

    func testMidnightSplitsDays() throws {
        let c = try calendar("Europe/Berlin")
        let midnight = try date(c, 6, 15, 0).timeIntervalSince1970
        let sc = ActivityScanner()
        sc.events[.init(message: "before", request: "r")] = .init(t: midnight - 0.001, tokens: 1, session: "")
        sc.events[.init(message: "at", request: "r")] = .init(t: midnight, tokens: 2, session: "")
        let st = sc.compute(at: midnight + 3600, calendar: c)
        XCTAssertEqual(st.weeks[0].heat[5][23], 1)
        XCTAssertEqual(st.weeks[0].heat[6][0], 2)
        XCTAssertEqual(st.today, 2)
        XCTAssertEqual(st.week, 3)
    }

    func testDaylightSavingChanges() throws {
        let c = try calendar("America/New_York")
        let sc = ActivityScanner()
        func add(_ id: String, _ t: Double, _ tokens: Double) {
            sc.events[.init(message: id, request: "r")] = .init(t: t, tokens: tokens, session: "")
        }
        // spring forward, 8 March: 1:59 is followed by 3:00
        let before = try date(c, 3, 8, 1, 30).timeIntervalSince1970
        add("a", before, 1)
        add("b", before + 3600, 2)
        var st = sc.compute(at: try date(c, 3, 10, 12).timeIntervalSince1970, calendar: c)
        XCTAssertEqual(st.weeks[0].heat[4][1], 1)
        XCTAssertEqual(st.weeks[0].heat[4][2], 0)
        XCTAssertEqual(st.weeks[0].heat[4][3], 2)
        XCTAssertEqual(st.weeks[0].dayDates[4], "Sun Mar 8")
        // fall back, 1 November: 1:00–1:59 happens twice, both in the 1 AM cell
        sc.events = [:]
        let first = try date(c, 11, 1, 0, 30).timeIntervalSince1970 + 3600
        add("c", first, 4)
        add("d", first + 3600, 8)
        add("e", try date(c, 10, 31, 23, 30).timeIntervalSince1970, 16)
        add("f", try date(c, 11, 2, 0, 30).timeIntervalSince1970, 32)
        st = sc.compute(at: try date(c, 11, 3, 12).timeIntervalSince1970, calendar: c)
        XCTAssertEqual(st.weeks[0].heat[4][1], 12)
        XCTAssertEqual(st.weeks[0].heat[3][23], 16)
        XCTAssertEqual(st.weeks[0].heat[5][0], 32)
    }

    /// In some zones the clocks skip midnight itself, so that day starts at 1 AM.
    func testDaylightSavingThatSkipsMidnight() throws {
        for (zone, month, day) in [("America/Havana", 3, 8), ("America/Santiago", 9, 6)] {
            let c = try calendar(zone)
            let changeDay = c.startOfDay(for: try date(c, month, day, 12))
            XCTAssertEqual(c.component(.hour, from: changeDay), 1, "\(zone): expected a skipped midnight")
            let sc = ActivityScanner()
            // half past midnight on the day before, and on the day after
            for (id, d, tokens) in [("before", day - 1, 1.0), ("after", day + 1, 2.0)] {
                let t = try date(c, month, d, 0, 30).timeIntervalSince1970
                sc.events[.init(message: id, request: "r")] = .init(t: t, tokens: tokens, session: "")
            }
            // seen on the day of the change, and a few days later
            var st = sc.compute(at: try date(c, month, day, 12).timeIntervalSince1970, calendar: c)
            XCTAssertEqual(st.weeks[0].heat[5][0], 1, "\(zone), on the day")
            st = sc.compute(at: try date(c, month, day + 3, 12).timeIntervalSince1970, calendar: c)
            XCTAssertEqual(st.weeks[0].heat[2][0], 1, "\(zone), later")
            XCTAssertEqual(st.weeks[0].heat[4][0], 2, "\(zone), later")
        }
    }

    /// Four weeks of made-up transcripts read from disk, against answers worked out from
    /// the same table rather than from the scanner.
    func testFourWeeksFromFilesMatchAKnownDataset() throws {
        let c = try calendar("America/New_York")
        let now = try date(c, 3, 20, 22) // the four weeks include the spring change
        var expected = Array(repeating: Array(repeating: Array(repeating: 0.0, count: 24), count: 7), count: 4)
        var files = Array(repeating: "", count: 5)
        var n = 0, todayCount = 0
        for ago in 0..<28 where ago % 9 != 4 { // some days have nothing
            let day = try XCTUnwrap(c.date(byAdding: .day, value: -ago, to: c.startOfDay(for: now)))
            for hour in [0, 7, 13, 21] where (ago + hour) % 5 != 0 {
                n += 1
                let t = try XCTUnwrap(c.date(bySettingHour: hour, minute: (n * 13) % 60, second: 0, of: day))
                files[n % files.count] += line("\(n)", n, t)
                expected[ago / 7][6 - ago % 7][hour] += Double(n)
                if ago == 0 { todayCount += 1 }
            }
        }
        for (i, text) in files.enumerated() {
            try write(text, to: dir.appendingPathComponent("\(i).jsonl"))
        }
        let sc = ActivityScanner()
        sc.scan(root: dir, now: now.timeIntervalSince1970)
        let st = sc.compute(at: now.timeIntervalSince1970, calendar: c)
        XCTAssertEqual(sc.events.count, n)
        for w in 0..<4 {
            XCTAssertEqual(st.weeks[w].heat, expected[w], "week \(w)")
            XCTAssertEqual(st.weeks[w].total, expected[w].joined().reduce(0, +), "week \(w)")
        }
        XCTAssertEqual(st.weeks.map(\.label), ["Last 7 days", "Mar 7 – Mar 13", "Feb 28 – Mar 6", "Feb 21 – Feb 27"])
        XCTAssertEqual(st.weeks[0].dayDates.first, "Sat Mar 14")
        XCTAssertEqual(st.weeks[0].dayDates.last, "Fri Mar 20")
        XCTAssertEqual(st.week, st.weeks[0].total)
        XCTAssertEqual(st.today, expected[0][6].reduce(0, +))
        XCTAssertEqual(st.msgs, todayCount)
    }
}
