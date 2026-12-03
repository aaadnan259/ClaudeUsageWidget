import Foundation

/// Claude Code activity from its local transcripts (`~/.claude/projects/**/*.jsonl`).
/// A port of rust/src/data/logs.rs with the same counting rules:
///   - only appended bytes are read on each scan (per-file offsets);
///   - a line without a trailing newline is kept back until it's complete;
///   - streamed repeats are de-duplicated by (message.id, requestId);
///   - tokens = input + output + cache writes (cache reads excluded).
public final class ActivityScanner: @unchecked Sendable {
    public static let weeks = 4
    public static let keepDays = Double(weeks * 7 + 1) // Claude Code deletes transcripts after ~30 days
    private static let chunk = 4 << 20

    public struct EventKey: Hashable, Sendable {
        public var message: String
        public var request: String

        public init(message: String, request: String) {
            self.message = message
            self.request = request
        }
    }

    public struct Event: Equatable, Sendable {
        public var t: Double
        public var tokens: Double
        public var session: String

        public init(t: Double, tokens: Double, session: String) {
            self.t = t
            self.tokens = tokens
            self.session = session
        }
    }

    private var offsets: [String: UInt64] = [:]
    private var partial: [String: Data] = [:]
    public var events: [EventKey: Event] = [:]

    public init() {}

    /// Reads whatever was appended since the last scan. Missing or unreadable folders and
    /// files are skipped silently.
    public func scan(root: URL, now: Double = epochNow()) {
        let cutoff = now - Self.keepDays * 86400
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys,
                                                      options: [.skipsPackageDescendants], errorHandler: { _, _ in true })
        else { return }
        for case let url as URL in en where url.pathExtension == "jsonl" {
            guard let rv = try? url.resourceValues(forKeys: Set(keys)), rv.isRegularFile == true else { continue }
            let path = url.path
            let size = UInt64(rv.fileSize ?? 0)
            let mtime = rv.contentModificationDate?.timeIntervalSince1970 ?? 0
            if offsets[path] == nil, mtime < cutoff { continue }
            var off = offsets[path] ?? 0
            if size < off { // truncated or replaced: read it again
                off = 0
                partial[path] = nil
            }
            if size == off { continue }
            guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? fh.close() }
            do { try fh.seek(toOffset: off) } catch { continue }
            var buf = partial.removeValue(forKey: path) ?? Data()
            while let data = try? fh.read(upToCount: Self.chunk), !data.isEmpty {
                off += UInt64(data.count)
                buf.append(data)
                // complete lines only; keep the tail for later
                if let lastNL = buf.lastIndex(of: UInt8(ascii: "\n")) {
                    let complete = buf[buf.startIndex...lastNL]
                    for line in complete.split(separator: UInt8(ascii: "\n")) { ingest(Data(line)) }
                    buf = Data(buf[buf.index(after: lastNL)...])
                }
            }
            offsets[path] = off
            if !buf.isEmpty { partial[path] = buf }
        }
        events = events.filter { $0.value.t >= cutoff }
    }

    private static let usageMarker = Data("\"usage\"".utf8)

    func ingest(_ line: Data) {
        guard line.count >= 10, line.range(of: Self.usageMarker) != nil,
              let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let msg = o["message"] as? [String: Any],
              let u = msg["usage"] as? [String: Any],
              let ts = parseISO(o["timestamp"] as? String)
        else { return }
        let tokens = (UsageAPI.number(u["input_tokens"]) ?? 0) + (UsageAPI.number(u["output_tokens"]) ?? 0)
            + (UsageAPI.number(u["cache_creation_input_tokens"]) ?? 0)
        let key = EventKey(message: msg["id"] as? String ?? "", request: o["requestId"] as? String ?? "")
        let t = (ts.timeIntervalSince1970 * 1000).rounded(.down) / 1000
        events[key] = Event(t: t, tokens: tokens, session: o["sessionId"] as? String ?? "")
    }

    public struct Week: Equatable, Sendable {
        /// 7 days (oldest first) × 24 hours of tokens.
        public var heat: [[Double]]
        public var dayLabels: [String]
        public var dayDates: [String]
        public var label: String
        public var total: Double
    }

    public struct Stats: Equatable, Sendable {
        public var today: Double
        public var msgs: Int
        public var week: Double
        /// Tokens per minute over the last 10 minutes.
        public var burn: Double
        public var active: Int
        /// Newest first.
        public var weeks: [Week]
        /// Time of the newest response in the logs.
        public var lastEvent: Double
    }

    public func compute(at: Double = epochNow(), calendar: Calendar = .current) -> Stats {
        let nd = Self.weeks * 7
        let today0 = calendar.startOfDay(for: Date(timeIntervalSince1970: at))
        // calendar days, oldest first; the last 7 are "this week" (today and the 6 before)
        let days: [Date] = (0..<nd).reversed().map { calendar.date(byAdding: .day, value: -$0, to: today0) ?? today0 }
        let starts = days.map(\.timeIntervalSince1970)
        var dheat = Array(repeating: Array(repeating: 0.0, count: 24), count: nd)
        var today = 0.0, msgs = 0, week = 0.0, burn = 0.0
        var active = Set<String>()
        for e in events.values {
            if e.t >= starts[0] {
                var di = 0
                while di + 1 < nd, starts[di + 1] <= e.t { di += 1 }
                let hour = calendar.component(.hour, from: Date(timeIntervalSince1970: e.t.rounded(.down)))
                dheat[di][hour] += e.tokens
                if di >= nd - 7 { week += e.tokens }
            }
            if e.t >= starts[nd - 1] {
                today += e.tokens
                msgs += 1
            }
            if e.t >= at - 600 { burn += e.tokens }
            if e.t >= at - 300, !e.session.isEmpty { active.insert(e.session) }
        }
        func fmt(_ f: String) -> DateFormatter {
            let d = DateFormatter()
            d.locale = Locale(identifier: "en_US_POSIX")
            d.timeZone = calendar.timeZone
            d.dateFormat = f
            return d
        }
        let dayName = fmt("EEE"), dayDate = fmt("EEE MMM d"), monthDay = fmt("MMM d")
        var weeks: [Week] = []
        for w in 0..<Self.weeks {
            let lo = nd - 7 * (w + 1)
            let blk = Array(days[lo..<(lo + 7)])
            let heat = Array(dheat[lo..<(lo + 7)])
            weeks.append(Week(
                heat: heat,
                dayLabels: blk.map { dayName.string(from: $0) },
                dayDates: blk.map { dayDate.string(from: $0) },
                label: w == 0 ? "Last 7 days" : "\(monthDay.string(from: blk[0])) – \(monthDay.string(from: blk[6]))",
                total: heat.reduce(0.0) { $0 + $1.reduce(0.0, +) }))
        }
        let last = events.values.map(\.t).max() ?? 0
        return Stats(today: today, msgs: msgs, week: week, burn: burn / 10, active: active.count, weeks: weeks, lastEvent: last)
    }
}
