import Foundation

/// One recorded poll: epoch seconds and, per window, (pct, resets ISO string).
/// The history.jsonl line format is the same as the Windows app's:
/// `{"t": 1763000000.5, "w": {"five_hour": [12.5, "2026-11-26T15:00:00+00:00"]}}`
public struct Sample: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var pct: Double
        public var resets: String?
        public init(pct: Double, resets: String?) {
            self.pct = pct
            self.resets = resets
        }
    }

    public var t: Double
    public var w: [String: Entry]

    public init(t: Double, w: [String: Entry]) {
        self.t = t
        self.w = w
    }

    public static func decode(line: Data) -> Sample? {
        guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let t = UsageAPI.number(o["t"]), let w = o["w"] as? [String: Any]
        else { return nil }
        var entries: [String: Entry] = [:]
        for (k, v) in w {
            guard let arr = v as? [Any], arr.count == 2, let pct = UsageAPI.number(arr[0]) else { return nil }
            entries[k] = Entry(pct: pct, resets: arr[1] as? String)
        }
        return Sample(t: t, w: entries)
    }

    public func encodeLine() -> Data? {
        let w = self.w.mapValues { e -> [Any] in [e.pct, e.resets.map { $0 as Any } ?? NSNull()] }
        return try? JSONSerialization.data(withJSONObject: ["t": t, "w": w], options: [.sortedKeys, .withoutEscapingSlashes])
    }
}

public struct SeriesPoint: Equatable, Sendable {
    public var t: Double
    public var pct: Double
}

/// Persisted limit samples for the timeline, pace forecast and last week's peak.
/// Thread-safe: the fetcher appends while the UI reads.
public final class History: @unchecked Sendable {
    public static let keepDays: Double = 35

    private let lock = NSLock()
    private var samples: [Sample]
    private let fileURL: URL?
    public let demo: Bool
    private var seriesCache: [String: (count: Int, points: [SeriesPoint])] = [:]
    private var peakCache: (key: String, value: Double?)?

    /// `fileURL` nil keeps everything in memory (demo mode and tests).
    public init(samples: [Sample] = [], demo: Bool = false, fileURL: URL? = nil) {
        self.samples = samples
        self.demo = demo
        self.fileURL = fileURL
    }

    /// Loads the last 35 days from `fileURL` and rewrites the file without older lines.
    /// Malformed or partial lines are skipped.
    public static func load(fileURL: URL, now: Double = epochNow()) -> History {
        let cutoff = now - keepDays * 86400
        var out: [Sample] = []
        if let data = try? Data(contentsOf: fileURL) {
            for line in data.split(separator: UInt8(ascii: "\n")) {
                if let s = Sample.decode(line: Data(line)), s.t >= cutoff { out.append(s) }
            }
        }
        out.sort { $0.t < $1.t }
        let h = History(samples: out, fileURL: fileURL)
        h.compact()
        return h
    }

    private func compact() {
        guard let fileURL else { return }
        var buf = Data()
        lock.lock()
        for s in samples {
            if let l = s.encodeLine() {
                buf.append(l)
                buf.append(UInt8(ascii: "\n"))
            }
        }
        lock.unlock()
        try? buf.write(to: fileURL, options: .atomic)
    }

    public var count: Int {
        lock.lock(); defer { lock.unlock() }
        return samples.count
    }

    public func add(t: Double, windows: [String: UsageWindow]) {
        let s = Sample(t: (t * 10).rounded() / 10,
                       w: windows.mapValues { Sample.Entry(pct: ($0.pct * 100).rounded() / 100, resets: $0.resets.map(formatISO)) })
        lock.lock()
        if let last = samples.last, last.w == s.w, t - last.t < 300 {
            lock.unlock()
            return // unchanged; keep the file small
        }
        samples.append(s)
        lock.unlock()
        guard let fileURL, let line = s.encodeLine() else { return }
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        if let fh = try? FileHandle(forWritingTo: fileURL) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: line + Data([UInt8(ascii: "\n")]))
        }
    }

    public var lastTime: Double? {
        lock.lock(); defer { lock.unlock() }
        return samples.last?.t
    }

    /// Last known limits, for showing something while offline or before the first fetch.
    /// Windows whose reset already passed are left out.
    public func lastWindows(now: Date = Date()) -> [String: UsageWindow] {
        lock.lock()
        let last = samples.last?.w ?? [:]
        lock.unlock()
        var out: [String: UsageWindow] = [:]
        for (key, e) in last {
            guard let m = limitMeta(key) else { continue }
            let r = parseISO(e.resets)
            if let r, r < now { continue }
            out[key] = UsageWindow(title: m.title, sub: m.sub, short: m.short, pct: e.pct, resets: r)
        }
        return out
    }

    /// (epoch, pct) samples belonging to the window that resets at `resets`.
    public func series(_ key: String, resets: Date?) -> [SeriesPoint] {
        let rk = resetKey(resets)
        lock.lock(); defer { lock.unlock() }
        let ck = key + "|" + rk
        if let c = seriesCache[ck], c.count == samples.count { return c.points }
        let pts = samples.compactMap { s -> SeriesPoint? in
            guard let e = s.w[key], resetKey(parseISO(e.resets)) == rk else { return nil }
            return SeriesPoint(t: s.t, pct: e.pct)
        }
        if seriesCache.count > 8 { seriesCache.removeAll() }
        seriesCache[ck] = (samples.count, pts)
        return pts
    }

    /// Seconds until 100% at the recent pace (least-squares slope over the last 30
    /// minutes). nil = not enough data, +infinity = flat or falling.
    public func etaSeconds(_ key: String, window w: UsageWindow, at: Double) -> Double? {
        let minSpan: Double = demo ? 20 : 240
        let pts = series(key, resets: w.resets).filter { $0.t >= at - 1800 }
        guard pts.count >= 3, pts[pts.count - 1].t - pts[0].t >= minSpan else { return nil }
        let n = Double(pts.count)
        var st = 0.0, sp = 0.0
        for p in pts { st += p.t; sp += p.pct }
        let mt = st / n, mp = sp / n
        var v = 0.0, cov = 0.0
        for p in pts {
            v += (p.t - mt) * (p.t - mt)
            cov += (p.t - mt) * (p.pct - mp)
        }
        let slope = v > 0 ? cov / v : 0
        if slope <= 0.0005 / 60 { return .infinity }
        return (100 - w.pct) / slope
    }

    /// Highest % recorded in the window before the one that resets at `resets`.
    public func prevWindowPeak(_ key: String, resets: Date?) -> Double? {
        let rk = resetKey(resets)
        guard let rkN = Int64(rk) else { return nil }
        lock.lock(); defer { lock.unlock() }
        let ck = "\(key)|\(rk)|\(samples.count)"
        if let c = peakCache, c.key == ck { return c.value }
        var best: [Int64: Double] = [:]
        for s in samples {
            guard let e = s.w[key], let k = Int64(resetKey(parseISO(e.resets))), k < rkN else { continue }
            best[k] = max(best[k] ?? 0, e.pct)
        }
        let peak = best.keys.max().flatMap { best[$0] }
        peakCache = (ck, peak)
        return peak
    }

    /// Demo history: a rising session over the last ~2h10m, plus a finished previous
    /// weekly window that peaked at 81.6%.
    public static func demoSeed(now: Double) -> [Sample] {
        var out: [Sample] = []
        let reset = formatISO(Date(timeIntervalSince1970: now + 2 * 3600 + 50 * 60))
        for i in stride(from: 0, to: 130, by: 3) {
            let t = now - Double(130 - i) * 60
            let pct = max(52 * pow(Double(i) / 130, 1.3), 0)
            out.append(Sample(t: t, w: ["five_hour": .init(pct: pct, resets: reset)]))
        }
        let prev = formatISO(Date(timeIntervalSince1970: now + (4 * 24 + 2 - 7 * 24) * 3600))
        for (i, pct) in [12.0, 35.5, 58.0, 81.6, 81.6].enumerated() {
            out.append(Sample(t: now - (6.5 - 0.75 * Double(i)) * 86400, w: ["seven_day": .init(pct: pct, resets: prev)]))
        }
        return out.sorted { $0.t < $1.t }
    }
}
