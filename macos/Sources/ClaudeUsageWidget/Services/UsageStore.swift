import AppKit
import Combine
import UsageCore

/// Owns the polling loop and publishes the view model. Lives on the main actor; the
/// network request and the Keychain read run off it, so the UI never waits on them.
///
/// Same scheduling rules as the Windows app:
///   - waits are short steps against the wall clock (so sleep can't stretch them);
///   - a gap of more than 30 s between steps means the Mac slept: refresh on wake;
///   - early refreshes are spaced at least 20 s apart and ignored while rate-limited;
///   - 429 backs off 120 → 900 s; a lost connection retries after 10 / 20 / 40 / 80 s;
///   - a window whose reset just passed triggers one refresh.
@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: LimitsSnapshot
    @Published private(set) var model: UsageModel
    @Published private(set) var settings: AppSettings
    @Published private(set) var isRefreshing = false
    @Published private(set) var credentialSource: CredentialReader.Source = .none
    /// Claude Code activity from its local logs; nil until the first scan.
    @Published private(set) var stats: ActivityScanner.Stats?
    /// "rings" or "bars", kept in state.json as on Windows.
    @Published private(set) var cardView: String

    let demo: Bool
    let history: History
    private let client = UsageClient()
    private var cachedCreds: OAuthCredentials?
    private var keychainRetryAfter: Double = 0
    private var backoff: Double = 0
    private var fails = 0
    private var lastPoll: Double = 0
    private var wakeRequested = false
    private var lastStep = epochNow()
    private var lastBuild: Double = 0
    private var resetRefreshed = Set<String>()
    /// Until when the popover counts as open (1 s rebuilds). Bounded, so a missed
    /// onDisappear can't keep the app waking every second forever.
    private var popoverOpenUntil: Double = 0
    /// A token the API rejected (401) that Claude Code hasn't replaced yet: don't send
    /// it again every interval. Retried after 30 minutes or on "Refresh now", in case
    /// the 401 was a server hiccup. Memory only.
    private var rejectedToken: String?
    private var rejectedUntil: Double = 0
    private var loop: Task<Void, Never>?
    private var activity: Task<Void, Never>?
    private let logs = LogReader()
    private let demoStart = epochNow()

    init(demo: Bool) {
        // locals first: self can't be read until every stored property is set
        let s = demo ? AppSettings() : AppSettings.load(from: Paths.configFile)
        let h = demo ? History(samples: History.demoSeed(now: epochNow()), demo: true)
                     : History.load(fileURL: Paths.historyFile)
        var snap = LimitsSnapshot()
        if !demo {
            // Show the last known values (marked stale) until the first fetch answers.
            let cached = h.lastWindows()
            if !cached.isEmpty {
                snap = LimitsSnapshot(windows: cached, plan: nil, status: .error, error: "Starting", updated: h.lastTime)
            }
        }
        self.demo = demo
        cardView = demo ? "rings" : CardState.loadView(from: Paths.stateFile)
        if demo { stats = LogReader.demoStats(now: epochNow()) }
        settings = s
        history = h
        snapshot = snap
        model = buildModel(snap, history: h, interval: demo ? 3 : Double(s.limitsRefreshSeconds), now: epochNow())
    }

    var interval: Double { demo ? 3 : Double(settings.limitsRefreshSeconds) }

    func start() {
        guard loop == nil else { return }
        Log.info("started \(AppInfo.version)\(demo ? " (demo)" : "")")
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleWake("wake notification") }
        }
        loop = Task { [weak self] in await self?.run() }
        scanLogs() // so the card has numbers the first time it opens
    }

    // MARK: - user actions

    func refreshNow() {
        Log.info("refresh requested")
        keychainRetryAfter = 0 // an explicit refresh may ask the Keychain again
        rejectedUntil = 0      // ...and retry a token the API rejected
        wakeRequested = true
    }

    func toggleCardView() {
        cardView = cardView == "bars" ? "rings" : "bars"
        if !demo { CardState.saveView(cardView, to: Paths.stateFile) }
    }

    func update(_ change: (inout AppSettings) -> Void) {
        var s = settings
        change(&s)
        guard s != settings else { return }
        settings = s
        if !demo {
            do { try s.save(to: Paths.configFile) } catch { Log.warn("settings save: \(error.localizedDescription)") }
        }
        rebuild()
    }

    func popoverDidOpen() {
        popoverOpenUntil = epochNow() + 300
        rebuild()
        scanLogs()
    }

    func popoverDidClose() {
        popoverOpenUntil = 0
        activity?.cancel()
        activity = nil
    }

    /// Scans the logs now, then every few seconds for as long as the card is open.
    private func scanLogs() {
        guard !demo else { return }
        activity?.cancel()
        activity = Task { [weak self] in
            repeat {
                guard let logs = self?.logs else { return }
                let s = await logs.read(root: Paths.projectsDir)
                guard !Task.isCancelled, let self else { return }
                if s != self.stats { self.stats = s }
                try? await Task.sleep(nanoseconds: UInt64(self.settings.logsRefreshSeconds) * 1_000_000_000)
            } while !Task.isCancelled && self?.popoverOpen == true
        }
    }

    private var popoverOpen: Bool { epochNow() < popoverOpenUntil }

    // MARK: - loop

    private func run() async {
        var early = false // this poll was brought forward by Refresh, a wake or a reset
        while !Task.isCancelled {
            lastPoll = epochNow()
            if early { Log.info("early refresh: request sent") }
            isRefreshing = true
            await pollOnce()
            isRefreshing = false
            // A click (or wake) while that request was out is answered by it: don't
            // send a second request 20 s later.
            wakeRequested = false
            early = false
            // A slow poll (Keychain prompt, timeouts) isn't a sleep: don't let the next
            // tick mistake it for one and fire a duplicate request.
            lastStep = epochNow()
            rebuild()
            var deadline = epochNow() + nextWait()
            while epochNow() < deadline, !Task.isCancelled {
                if wakeRequested {
                    wakeRequested = false
                    // Not while rate-limited (that's what got us blocked), and never sooner
                    // than the minimum gap after the last poll.
                    if backoff == 0 {
                        let gap = demo ? 1 : UsageAPI.minGap
                        let due = max(lastPoll + gap, epochNow())
                        let wait = due - epochNow()
                        if wait > 0.5 {
                            Log.info("early refresh deferred \(Int(wait.rounded(.up)))s (at least \(Int(gap))s between requests)")
                        }
                        if due < deadline {
                            deadline = due
                            early = true
                        }
                        continue
                    }
                    Log.info("early refresh ignored: rate-limited")
                }
                // 1 s steps while the popover is open (live countdowns), else 5 s like the
                // Windows app: short enough for wake and reset detection, fewer wake-ups.
                let step = min(max(deadline - epochNow(), 0.05), popoverOpen ? 1 : 5)
                try? await Task.sleep(nanoseconds: UInt64(step * 1_000_000_000))
                tick()
            }
        }
    }

    /// Runs every 1–5 s while waiting: wake detection, the reset-boundary refresh,
    /// and model rebuilds (every second while the popover is open, else every 15 s).
    private func tick() {
        let t = epochNow()
        if t - lastStep > 30 { handleWake("resumed after \(Int(t - lastStep))s") }
        lastStep = t
        if popoverOpen || t - lastBuild >= 15 { rebuild() }
        guard snapshot.status == .ok else { return }
        for key in ["five_hour", "seven_day"] {
            guard let w = snapshot.windows[key], let r = w.resets, r.timeIntervalSince1970 <= t else { continue }
            if resetRefreshed.insert("\(key)|\(resetKey(r))").inserted { wakeRequested = true }
        }
    }

    private func handleWake(_ why: String) {
        Log.info(why)
        lastStep = epochNow()
        wakeRequested = true
    }

    func rebuild() {
        lastBuild = epochNow()
        let m = buildModel(snapshot, history: history, interval: interval, now: lastBuild)
        if m != model { model = m }
    }

    private func nextWait() -> Double {
        if demo { return 3 }
        let quick = UsageAPI.offlineRetry(fails)
        if quick > 0 { return min(quick, interval) }
        return interval + backoff
    }

    private func setStatus(_ status: FetchStatus, _ error: String) {
        snapshot.status = status
        snapshot.error = error
    }

    private func pollOnce() async {
        if demo { return pollDemo() }
        let now = epochNow()
        var creds = cachedCreds
        if creds == nil || creds!.isExpired(now: now) {
            // Claude Code renews its own sign-in; re-read it rather than renewing it here.
            creds = await readCredentials()
        }
        guard var c = creds else { return }
        if c.isExpired(now: now) || (c.accessToken == rejectedToken && now < rejectedUntil) {
            if snapshot.status != .expired { // once per episode, not every interval
                Log.warn(c.isExpired(now: now) ? "sign-in expired; not sending it (run `claude` to renew)"
                                               : "sign-in was rejected; not sending it again until it changes, Refresh, or 30 min")
            }
            setStatus(.expired, "Sign-in expired")
            return // don't send a token we know is dead
        }
        rejectedToken = nil
        var result = await client.fetch(token: c.accessToken)
        if case .failure(.http(401)) = result, let fresh = await readCredentials(), fresh.accessToken != c.accessToken {
            c = fresh
            result = await client.fetch(token: c.accessToken)
        }
        cachedCreds = c
        switch result {
        case .success(let json):
            let windows = UsageAPI.parse(json, showModelLimits: settings.showModelLimits)
            if windows.isEmpty {
                // Never show an unrecognised response as 0%: keep the last values, flag stale.
                let keys = (json as? [String: Any]).map { Array($0.keys.sorted().prefix(12)) } ?? ["not an object"]
                Log.warn("usage response: no known usage windows (keys: \(keys))")
                fails = 0
                return setStatus(.error, "Unexpected response")
            }
            let t = epochNow()
            snapshot = LimitsSnapshot(windows: windows, plan: c.plan, status: .ok, error: "", updated: t)
            history.add(t: t, windows: windows)
            backoff = 0
            fails = 0
        case .failure(.http(let code)):
            fails = 0
            Log.warn("usage HTTP \(code)")
            let (status, error) = UsageAPI.httpStatus(code)
            setStatus(status, error)
            if code == 401 {
                cachedCreds = nil
                rejectedToken = c.accessToken
                rejectedUntil = epochNow() + 1800
                Log.info("holding the rejected sign-in until Claude Code replaces it, Refresh, or 30 min")
            }
            if code == 429 { backoff = UsageAPI.nextBackoff(backoff) }
        case .failure(.unexpected(let e)):
            fails = 0
            Log.warn("usage response: \(e)")
            setStatus(.error, "Unexpected response")
        case .failure(.connection(let e)):
            fails += 1
            Log.warn("usage fetch failed: \(e)")
            setStatus(.error, "Offline")
        }
    }

    /// Reads the sign-in off the main actor. Updates the status when there's none.
    private func readCredentials() async -> OAuthCredentials? {
        let skipKeychain = epochNow() < keychainRetryAfter
        let r = await Task.detached(priority: .utility) { CredentialReader.read(skipKeychain: skipKeychain) }.value
        credentialSource = r.source
        if r.keychainDenied {
            keychainRetryAfter = epochNow() + 1800
            Log.warn("Keychain access denied; not asking again for 30 minutes")
        }
        if let c = r.credentials { return c }
        if let p = r.problem {
            Log.warn("sign-in: \(p)")
            setStatus(.error, p)
        } else {
            setStatus(.signin, "")
        }
        return nil
    }

    /// One demo poll without the loop, for `--snapshot`.
    func fillDemo() {
        guard demo else { return }
        pollDemo()
        rebuild()
    }

    private func pollDemo() {
        let env = ProcessInfo.processInfo.environment
        let el = epochNow() - demoStart
        if env["CUW_DEMO_OFFLINE"] != nil, el > 25 { return setStatus(.error, "Offline") }
        let base = demoStart
        let pct: Double
        switch env["CUW_DEMO_SCENARIO"] ?? "" {
        case "warn": pct = 80
        case "crit": pct = 93
        default: pct = env["CUW_DEMO_STILL"] != nil ? 52 : min(52 + el / 10, 100)
        }
        let windows = [
            "five_hour": UsageWindow(title: "Session", sub: "5h sliding window", short: "5h", pct: pct,
                                     resets: Date(timeIntervalSince1970: base + 2 * 3600 + 50 * 60)),
            "seven_day": UsageWindow(title: "Weekly", sub: "All models", short: "Wk", pct: 22,
                                     resets: Date(timeIntervalSince1970: base + (4 * 24 + 2) * 3600)),
        ]
        let t = epochNow()
        snapshot = LimitsSnapshot(windows: windows, plan: "Pro", status: .ok, error: "", updated: t)
        history.add(t: t, windows: windows)
    }
}
