import CryptoKit
import Foundation

/// Claude Code activity from its local transcripts (`~/.claude/projects/**/*.jsonl`).
/// A port of rust/src/data/logs.rs with the same counting rules:
///   - only appended bytes are read on each scan (per-file offsets); a file that got shorter,
///     or another file under the same name, is read from the start;
///   - a line without a trailing newline is kept back until it's complete;
///   - streamed repeats are de-duplicated by (message.id, requestId); a line with neither
///     is keyed by its content, so only an exact repeat counts once;
///   - tokens = input + output + cache writes (cache reads excluded).
public final class ActivityScanner: @unchecked Sendable {
    public static let weeks = 4
    public static let keepDays = Double(weeks * 7 + 1) // Claude Code deletes transcripts after ~30 days
    private static let chunk = 4 << 20

    public struct EventKey: Hashable, Sendable {
        public var message: String
        public var request: String
        /// A hash of the raw line, only when it has neither id. Kept in memory only.
        public var content: Data?

        public init(message: String, request: String, content: Data? = nil) {
            self.message = message
            self.request = request
            self.content = content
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
    private var inodes: [String: UInt64] = [:]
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
            let inode = Self.inode(path)
            // truncated, or replaced by another file (which can be just as long): read it again
            if size < off || (off > 0 && inodes[path] != inode) {
                off = 0
                offsets[path] = 0
                partial[path] = nil
            }
            inodes[path] = inode
            if size == off { continue }
            guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? fh.close() }
            do { try fh.seek(toOffset: off) } catch { continue }
            var buf = partial.removeValue(forKey: path) ?? Data()
            var more = true
            while more {
                // a pool per chunk: what reading and parsing autorelease is freed as we go,
                // not at the end of a scan over hundreds of megabytes
                more = autoreleasepool {
                    guard let data = try? fh.read(upToCount: Self.chunk), !data.isEmpty else { return false }
                    off += UInt64(data.count)
                    buf.append(data)
                    // complete lines only; keep the tail for later
                    if let lastNL = buf.lastIndex(of: UInt8(ascii: "\n")) {
                        let complete = buf[buf.startIndex...lastNL]
                        for line in complete.split(separator: UInt8(ascii: "\n")) { ingest(line) } // slices: no copy per line
                        buf = Data(buf[buf.index(after: lastNL)...])
                    }
                    return true
                }
            }
            offsets[path] = off
            if !buf.isEmpty { partial[path] = buf }
        }
        events = events.filter { $0.value.t >= cutoff }
    }

    private static func inode(_ path: String) -> UInt64 {
        var s = stat()
        return stat(path, &s) == 0 ? UInt64(s.st_ino) : 0
    }

    private static let usageMarker = Data("\"usage\"".utf8)

    /// Only the fields that are counted: the rest of a transcript line (the message
    /// content, often large) is never turned into objects. A field of the wrong type
    /// reads as missing rather than losing the line.
    private struct Line: Decodable {
        var timestamp: String?
        var requestId: String?
        var sessionId: String?
        var message: Message?

        struct Message: Decodable {
            var id: String?
            var usage: Usage?

            enum CodingKeys: String, CodingKey { case id, usage }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                id = try? c.decode(String.self, forKey: .id)
                usage = try? c.decode(Usage.self, forKey: .usage)
            }
        }

        struct Usage: Decodable {
            var tokens: Double

            enum CodingKeys: String, CodingKey {
                case input = "input_tokens", output = "output_tokens", cacheWrite = "cache_creation_input_tokens"
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                // a JSON true isn't a number: decoding it as Double fails, so it counts as 0
                tokens = [CodingKeys.input, .output, .cacheWrite]
                    .reduce(0) { $0 + ((try? c.decode(Double.self, forKey: $1)) ?? 0) }
            }
        }

        enum CodingKeys: String, CodingKey { case timestamp, requestId, sessionId, message }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            timestamp = try? c.decode(String.self, forKey: .timestamp)
            requestId = try? c.decode(String.self, forKey: .requestId)
            sessionId = try? c.decode(String.self, forKey: .sessionId)
            message = try? c.decode(Message.self, forKey: .message)
        }
    }

    private let decoder = JSONDecoder()

    func ingest(_ line: Data) {
        guard line.count >= 10, line.range(of: Self.usageMarker) != nil,
              let o = try? decoder.decode(Line.self, from: line),
              let msg = o.message,
              let usage = msg.usage,
              let ts = parseISO(o.timestamp)
        else { return }
        let message = msg.id ?? "", request = o.requestId ?? ""
        let content = message.isEmpty && request.isEmpty ? Data(SHA256.hash(data: line)) : nil
        let key = EventKey(message: message, request: request, content: content)
        let t = (ts.timeIntervalSince1970 * 1000).rounded(.down) / 1000
        events[key] = Event(t: t, tokens: usage.tokens, session: o.sessionId ?? "")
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
        // startOfDay again: where the clocks skip midnight, a day starts at 1 AM, and counting
        // back from such a day would otherwise start every earlier day at 1 AM too
        let days: [Date] = (0..<nd).reversed().map {
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: -$0, to: today0) ?? today0)
        }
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
