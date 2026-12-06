# v1.0 readiness tracker

**This is the single source of truth for v1.0.** Both Claude Code sessions (Windows and Mac) work from it. Update it in the same change as the work.

- **Baseline:** `main` = `cf957bd` (2026-12-04), which merges PR #4 (Windows hardening plus the Mac commit `57b81ff`; PR #5 closed as merged).
- **CI on `cf957bd`:** Windows run #7 and macOS run #18 passed (build, tests, artifact). Release jobs were skipped because there's no tag; they have never run.
- **Since then on `main`:** #6 (Windows first-run screens), #7 (README, license, Dependabot), #10 (Mac first-run screens), #11 (docs), #12 (Mac first-run test), #8 and #9 (Dependabot: Actions, `windows` 0.101), #13 and #14 (usage labels, Windows and Mac; Windows also holds a rejected sign-in).
- **Released:** **v1.0.0 released 2026-12-06** (published 05:31 UTC): https://github.com/aaadnan259/ClaudeUsageWidget/releases/tag/v1.0.0, tag `v1.0.0` on `main` `60a21d0`, built by release runs 47612495665 (Windows) and 47612495670 (macOS). Four files: `ClaudeUsageWidget-v1.0.0-windows-x64.exe` (file version 1.0.0), `ClaudeUsageWidget-v1.0.0-macOS-universal.dmg` and a `.sha256` for each; the draft's files were downloaded and both checksums verify, and the release text equals `.github/RELEASE_NOTES.md`. Not a pre-release; marked latest. Neither published build has been installed yet.
- **Readiness before the release:** **READY to tag `v1.0.0`** (2026-12-06; see [`V1_REPORT.md`](V1_REPORT.md) §J): `rust/Cargo.toml` says 1.0.0 (the exe's file version reads 1.0.0; `cargo test` 58 passed). The release workflow passed a test-tag run, §2-H is decided (all deferred), and the untested items below are accepted as known risks (owner). Still recommended, not blocking: a first run by a non-technical person (§2-A).
- **Installed builds:** Windows PC runs `main` at `8526ad2` (#30, the scale fix), installed by the owner from their own terminal (2026-12-05, after 22:46) and started by Windows at sign-in (23:08:42), with the owner's real settings; before that `964e635` (#25), also from the owner's terminal (~22:05). The earlier installs (2026-12-04 and 2026-12-05 20:18) ran `--install` from inside the Claude desktop app, which is a packaged (MSIX) app: their Run key, Start-menu shortcuts and settings checks went to the app's private copy of HKCU and `%APPDATA%`, which Windows never reads (see the note under D and ARCHITECTURE gotcha 29). Intel Mac (2026-12-05, 20:46) runs the CI build of #22 (`dcc98af`, the same Mac code as `main` `be6cf53`), installed in Applications; Launch at login still on, real numbers fetched.

Status key:
- **DONE**: implemented and tested as stated.
- **OPEN**: work still to do.
- **NEEDS TESTING**: built, but not proven on real hardware or a real account.
- **BLOCKED**: needs an owner decision.
- **DEFERRED**: after v1.0.
- **N/A**: no change needed.

## 1. Audit findings (Phase 1, reconciled with what's merged)

| # | Finding | Status | Evidence |
|---|---|---|---|
| S1 | `CUW_USAGE_URL` / `CUW_TOKEN_URL` accepted any URL in release builds, so the token could go anywhere | DONE | Loopback only on both platforms: Rust `is_loopback_url`, Swift `UsageAPI.isLoopbackURL`. Both test the same list: 5 accept and 18 reject cases. |
| S2 | The Mac followed redirects | DONE | Redirect-refusing session plus a loopback-server test. Windows curl never followed redirects; it now also runs with `-q` and `--proto =https,http`. |
| S3 | Secrets on a command line or in the log | DONE (already correct) | stdin/pipe only; log lines carry status codes and keys, never values |
| S4 | Windows refresh write-back can race Claude Code's own write (milliseconds) | OPEN, P2 | Re-reads the file before writing and prefers a token Claude Code already renewed. Documented. |
| S5 | The Mac only reads the Keychain, never writes it | DONE (already correct) | |
| S6 | `CLAUDE_CONFIG_DIR` | DONE in code, NEEDS TESTING | Windows reads that folder. The Mac uses the suffixed Keychain name, confirmed with Claude Code 2.1.337. Neither platform has been tried with a real sign-in in a custom folder. |
| S7 | `actions/*` not pinned | DONE | pinned by commit SHA in both workflows |
| S8 | Dependabot / CodeQL | Dependabot: DONE (config file); CodeQL: DEFERRED | `.github/dependabot.yml`: monthly grouped PRs for actions and Rust crates (no settings changed). Dependabot *security alerts* are a repository setting the owner can switch on. CodeQL deferred: Rust is memory-safe, the network surface is small and audited, Swift analysis is costly on Mac runners. |
| S9 | Signing / notarization | DEFERRED (owner decision 2026-12-04) | Not before wider sharing (Mac Developer ID is $99/yr; Windows signing also costs). The README documents SmartScreen "Run anyway" and Gatekeeper "Open Anyway". Revisit before any public promotion. |
| D1 | README said "only api.anthropic.com" | DONE | Every host is now listed; renewing the sign-in is marked Windows-only. |
| D2 | No LICENSE | DONE | MIT, chosen by the owner 2026-12-04 (`LICENSE`, README "License") |
| D3 | Screenshots are Windows-only, with no `windows/` and `macos/` folders | DONE on both (Windows #16, Mac #17) | Phase 5, see §2-G |
| D4 | `MACOS_TESTING.md` pointed at PR builds | DONE | `18a37e4`, merged in PR #4 |
| A1 | An unrecognised API response must never show 0% | DONE (already correct) | Keeps the last values and marks them stale, on both platforms |
| A2 | `utilization` not clamped | N/A | JSON can't carry NaN; all drawing clamps to 0–100; over 100 is shown as sent |
| A3 | Activity lines with no ids collapsed into one event | DONE | Keyed by content (Windows: in-memory hash; Mac: SHA-256). Tests on both. |
| A4 | Account plan % vs this device's Claude Code activity | DONE on both (Windows #13, Mac #14) | Phase 4, see §2-B |
| O1 | Guided first run | DONE in code on both (#6, #10), and tested on a real Mac (#12); the Mac "not set up" screen seen on a real Mac (2026-12-05, §2-A); still to test: a first run by a non-technical user | Phase 3, see §2-A |
| T1 | Rust tests | DONE | `cargo test`: 58 passed, 1 ignored (branch `v1-windows-platform-checks`, 2026-12-05; 57 in #23, 47 at `63c80d4`). Release build: `mock_network_test.py` 12/12, `first_run_test.py` 6/6, `expired_signin_test.py` 8/8. Windows CI passed on #13. |
| T2 | Swift tests | DONE | `swift test`: 69 passed (Intel Mac, and macOS CI on #20) |
| T3 | Windows CI hadn't run since `c293676` | DONE | passed on `cf957bd` |
| T4 | Regression tests for S1, S2, A3 | DONE | see S1, S2, A3 |

## 2. Remaining work, by phase

Tick items only with evidence (a test name, CI run, or a dated manual check with the machine named).

### A. First-run onboarding (Phase 3)
Merged: Windows in #6, the Mac in #10 (see ARCHITECTURE "First-run screens, Windows" and MACOS.md). What's left is testing on real machines.
- [x] Windows: "Claude Code not set up" (no Claude Code folder) detected separately from "not signed in". Evidence: `first_run_test.py`.
- [x] Windows: distinct screens for not set up, not signed in, sign-in expired, offline/error. Evidence: unit test `first_run_screens`, demo screenshots.
- [x] Mac (#10): the same screens, plus Keychain denied. Evidence: `FirstRunTests`, `--snapshot` PNGs, live setup/signin/expired with fake data (Intel Mac, 2026-12-04). Denied: unit test and snapshot only.
- [x] Windows: **Check again** and **Setup guide** actions.
- [x] Mac: Check again and Setup guide. Evidence: button list unit test; both clicked in the running app on the real account (Intel Mac, 2026-12-04): Check again logged a refresh with no error, Setup guide opened the README.
- [x] Windows setup path in the card and README; it says the Claude desktop app's sign-in isn't enough.
- [x] macOS setup path (Terminal; the Keychain prompt explained). Card screens say Terminal and the denied screen says to choose Always Allow. The signed-out journey was walked through on a real account; the "Set up Claude Code first" screen was seen on a real Mac from a new macOS user account (owner's report, not captured; Intel Mac, 2026-12-05). A first run by a non-technical person is the separate line below.
- [x] Never asks for passwords or tokens (unit test checks the wording). The text says the user runs `claude` / `/login` in a terminal; the app never opens one.
- [x] Windows: a new sign-in is noticed within ~10 s with no network (the file is re-read). An expired sign-in is retried when the credentials file changes. Evidence: `first_run_test.py` (3.3 s), `expired_signin_test.py` (4.5 s).
- [x] Mac: notice a new sign-in from the Keychain item (and the file) without repeated Keychain prompts. Evidence: file, fake data (2 to 11 s, nothing sent before); Keychain, real account (Intel Mac, 2026-12-04): item created 21:11:40, numbers fetched 21:11:44, no dialog. Not tested: a prompt answered "Allow" once.
- [x] Windows: a refused renewal now shows "Sign-in expired", not "HTTP 400".
- [x] Windows holds a rejected sign-in, as the Mac does (#13): nothing is sent or renewed until the credentials change, Check again / Refresh now, or 30 min. Evidence: `expired_signin_test.py` 8/8 with a 30 s interval (0 requests over two polls while held; Check again sends one retry).
- [ ] First-run journey tested by a non-technical user, on both platforms.

### B. Usage labels (Phase 4)
Done on both: Windows in #13, the Mac in #14, with the same words ("PC" / "Mac"; the tooltip was compared character for character). Seen in the real Mac popover on 2026-12-05 (Intel Mac): the new heading and line, and the tooltip on hover.
- [x] Review the real labels in both cards. Windows reviewed (demo card screenshot); the limits keep their labels, and the activity section was the ambiguous part. Mac (#14): same change, reviewed in `--snapshot` PNGs, light and dark.
- [x] Windows: separate account-wide usage from this device's activity. The section is headed "Claude Code on this PC", with "Local estimate · claude.ai and other devices not included" under it. Mac: done, headed "Claude Code on this Mac" with the same line (fits on one line, 298 of 320 pt, in the snapshots).
- [x] Windows: say that claude.ai chats count toward the plan % but not toward local activity (the line under the heading, and the tiles' tooltip). The README's "What the numbers mean" already says it for both. Mac: done, same line and tooltip.
- [x] Windows: never imply local token counts equal Anthropic's figures. The tooltip says "These are not Anthropic's figures"; a unit test keeps "billing", "quota" and "cost" out of these labels. Mac: done, same tooltip wording and `ActivityLabelsTests`.

### C. macOS verification
- [ ] Apple Silicon (physical)
- [ ] macOS 14
- [x] Keychain Deny, then recovery. Evidence: Intel Mac, 2026-12-05, login keychain locked: one macOS dialog, cancelled → "Keychain access was denied" (so the exit status was 51 or 128), no further prompts; Check again → second dialog, password → real numbers 7 s after the click. A per-item prompt answered "Allow" once can't be produced on this Mac and stays untested.
- [ ] Real sign-in with a custom `CLAUDE_CONFIG_DIR`
- [x] Heatmap paging through older weeks. Mac: a test copy of the #22 CI build (`dcc98af`) installed in Applications (Intel Mac, 2026-12-05), reading four weeks of made-up logs, paged back to the oldest week and forward again on the real popover; window captures show each week's dates and token totals matching the made-up data, a hovered cell's value, and ‹ / › greyed at the two ends. The real logs cover only one week.
- [x] Clean install from a downloaded DMG. Mac: the #17 CI build's DMG (downloaded in Chrome, checksum OK, quarantine kept) installed by the owner from a new macOS user account, which had no Claude Code sign-in and no widget data; owner reports the "Set up Claude Code first" screen and everything else as expected (not captured) (Intel Mac, 2026-12-05).
- [x] Launch at login: built (owner decision 2026-12-05). Intel Mac, 2026-12-05, #17 CI build: after logging out and back in, the widget started without being opened (owner saw the ring; system log shows loginwindow's login-item autolaunch at 16:50:52; widget.log has the start). It stayed on after the app was replaced.
- [ ] Notifications / alerts: DEFERRED past v1.0 (owner decision 2026-12-05).
- [x] Dark and light appearance. Mac: Light chosen in settings on the real popover of the #22 CI build (`dcc98af`) installed in Applications (Intel Mac, 2026-12-05); window captures show the card (bars view), its heatmap tooltips and settings readable in Light, and the owner reports it looked fine. Dark is the everyday appearance.
- [x] Refresh and recovery with a real account. Evidence: Intel Mac, 2026-12-05: expired sign-in shown greyed, recovered after running `claude` with no restart; Wi-Fi off 4 min → "Offline", greyed, forecast paused; fetched again 28 s after Wi-Fi returned, without a click.
- **Accepted as known risks for v1.0 (owner, 2026-12-06, via the Mac session):** Apple Silicon, macOS 14, a custom `CLAUDE_CONFIG_DIR`, a Keychain prompt answered "Allow" once, an overnight sleep.
- Done so far: Intel Mac with a real account (theme, refresh throttle, card, CPU and memory fixes; see MACOS.md). `cf957bd` DMG installed on the Intel Mac 2026-12-04: menu bar % shown, fetched every 2 minutes, no warnings in the log over 48 minutes, footprint 17 MB. Card and Refresh on that build confirmed the same day: the card opened, and Refresh clicked at 20:49:50 was deferred to keep the 20 s gap and sent at 20:50:02, with no warnings. Signed-out journey on the real account (build `f09edc6`): see MACOS.md.

### D. Windows verification
- [ ] Clean install on a PC that never had the widget
- [x] Upgrade from an older version. Evidence: owner's PC, 2026-12-04, `881c4ab` → `63c80d4` with `--install`: the running copy was replaced and restarted, first poll clean, no warnings. The "`config.json` byte-identical" check read the Claude app's private copy (see the note below), not the real file. The owner's own `--install` on 2026-12-05 then switched the real setup from the Python app and kept the real settings (seen on screen: bars style, the Python app's saved spot).
- [ ] Uninstall and cleanup. In the installer's test mode (`CUW_INSTALL_TEST`, a temporary folder; branch `v1-windows-platform-checks`, 2026-12-05): install made the exe, the icon and both shortcuts (target and icon checked), a second install kept the same files, and `--uninstall` removed the shortcuts and left the program and settings, as its message says. **Fixed (README):** `--uninstall` doesn't quit a running widget, so deleting the folder afterwards failed; the README now says to quit first. **Fixed (install message):** it told everyone to run Install.bat to go back to the Python version, which downloaders don't have. Not run: removing the real `Run` key (test mode skips it), owner's call.
- [ ] Start menu and desktop shortcuts: the 2026-12-04 check (pointing at `%LOCALAPPDATA%\Programs\ClaudeUsageWidget\ClaudeUsageWidget.exe`) was made from inside the Claude app, so it may have read its private copy. The owner's own `--install` (2026-12-05) made them again; launching from them not yet checked.
- [x] Start with Windows (owner's PC, 2026-12-05): after the owner's own `--install` and a restart, Windows' startup log (`Microsoft-Windows-Shell-Core/Operational`, events 9705–9708) shows it launching `ClaudeUsageWidget.exe` at 22:07:16, 18 s after sign-in (Winlogon 7001, 22:06:58); it was the only widget running and showed fresh numbers. Before that, a sign-out/in and a restart both launched the old Python `.pyw`: the Run key the earlier installs wrote existed only in the Claude app's private registry. The settings switch, checked from Windows' side on the build with #30 (2026-12-05): off, the owner's own `reg query` found no `ClaudeUsageWidget` value; on, it was back. After a sign-out and in (Winlogon 7001, 23:08:24), Windows launched `ClaudeUsageWidget.exe` at 23:08:42, the only widget running.
- [ ] Sign-in expiry and recovery: mock-server journey only (`expired_signin_test.py` 8/8), not on a real account
- [x] Network loss and recovery (owner's PC, real account, 2026-12-05): Wi-Fi off 21:42:53 to 21:50:38. The first fetch failed at 21:43:12 ("Could not resolve host") and the pill went grey with the orange dot from then on; retries at 10, 20, 40 s, then every 80 s; the first retry after Wi-Fi returned (21:51:03, 25 s later) fetched and the pill turned green with the new number, no click or restart. A pill screenshot every 10 s throughout. Also `mock_network_test.py`.
- [ ] Multiple monitors: not tested, the owner's PC has one screen. Code: the saved spot is clamped to its monitor, and a move onto another scale resizes the pill (`on_dpi_changed`).
- N/A Taskbar on other edges: Windows 11 only puts the taskbar at the bottom.
- [x] Auto-hiding taskbar (owner's PC, 175%, 2026-12-05): the pill keeps its saved spot and the card opens normally; when the taskbar slides up the pill stays on top, and it's in the same place after the taskbar hides (owner). Reset position put it at the default spot, 8 px (14 physical px) in from the right and above the work area, then the saved spot was put back.
- [x] DPI scaling (100/125/150/200%), owner's PC, single 2880×1800 screen, 2026-12-05, 175% → 125 → 150 → 200 → 100 → 175. The card was the right size and sharp at every scale (e.g. 360×732 at 100%, 720×1463 at 200%). The pill always ended up the right size and sharp (196×52 at 100%, 392×104 at 200%), and back at 175% matched the start exactly. **Fixed (branch `v1-pill-dpi`):** after a scale change the pill kept its old size for 6–45 s. Cause: Windows updates the pill window's own DPI (`GetDpiForWindow`) and sends `WM_DPICHANGED` late, 3–9 s in one probe and not within 3 minutes in another, and the app sized the pill from that value. It now takes the scale from the pill's monitor (`GetDpiForMonitor`), checks it every second, and uses the DPI carried by `WM_DPICHANGED` (retried if the app is busy). Demo build, 175 → 150 → 175%: resized 0.3 s and 0.7 s after each change, with a log line each time. In that run Windows was quick, so the once-a-second check wasn't needed. Also at 200% only, the pill grows down from its saved top edge and its bottom sat 6 px over the work area (the saved spot is clamped to the screen, not the work area).
- [x] No processes left after Quit (branch `v1-windows-platform-checks`, 2026-12-05): `WM_CLOSE`, pill menu → Quit, tray menu → Quit and card settings → Quit each end the process (the menus opened and chosen through their own windows). **Fixed:** quitting while a request was in flight left its `curl.exe` running up to 20 s (seen: 13 s more). The widget now keeps a handle to each request's curl and ends it on exit (`end_in_flight`, test `quitting_ends_a_request_in_flight`); against a mock server that holds the request, nothing is left. `mock_network_test.py` 12/12, `first_run_test.py` 6/6, `expired_signin_test.py` 8/8 on the fixed build.
- **Accepted as known risks for v1.0 (owner, 2026-12-06):** the Windows items above still unticked (a clean PC, uninstall removing the real Run key, the shortcuts, a real-account sign-in expiry, multiple monitors), plus an overnight sleep and a SmartScreen browser download.
- Automated coverage so far: unit tests, and the mock network test (renewal, 401/403/429, offline retries, crash restart).
- **Testing from the Claude desktop app (found 2026-12-05):** the Claude app on Windows is a packaged (MSIX) app, so every command and program a Claude session starts sees a private copy of HKCU and `%APPDATA%` (kept under `%LOCALAPPDATA%\Packages\Claude_…\LocalCache`). `%LOCALAPPDATA%\Programs` isn't redirected, so the exe is real. Anything Windows itself reads (the Run key, Start-menu shortcuts, the real settings) must be installed and checked from the owner's own terminal, or through Windows' own logs. On-screen checks (sizes, screenshots, network) are unaffected.

### E. Activity scanner robustness
Already covered by tests (both platforms unless noted):
- partial final lines: `counts_dedupes_and_waits_for_complete_lines`
- streamed duplicates
- missing ids: `lines_without_ids_are_not_merged`
- 4-week buckets: `four_weeks_newest_first_with_correct_buckets`
- large real logs, timing only: an ignored test

Still to cover:
Mac tests are in `ScannerRobustnessTests.swift` (2026-12-05, `swift test` on the Intel Mac). Windows tests are the same cases in `rust/src/data/logs_robustness.rs` (2026-12-05, `cargo test`; three failed on the old scanner, fixed below).
- [x] truncated or replaced files. Mac: DONE. **Fixed:** a file replaced by one at least as long (or deleted and recreated) was read from the old position, losing lines; another file under the same name is now read from the start. Not detected: the same file rewritten in place and longer. Windows: DONE (Windows, branch `v1-rust-scanner-tests`, `logs_robustness.rs`). **Fixed, the same two cases:** a file renamed over the name was read from the old position (5 of 7 tokens counted), and one deleted and created again at the same length was never read; the scanner now keeps each file's Windows file ID and forgets files that are gone. The same in-place limit applies.
- [x] concurrent writes while scanning. Mac: DONE (a second thread appends in pieces that split lines). Windows: DONE, same test, passed five runs in a row.
- [x] many projects. Mac: DONE (200 projects with nested folders; a line copied into 200 files counts once). Windows: DONE.
- [x] time-zone boundaries. Mac: DONE. Windows: DONE (UTC, Kathmandu, Los Angeles, Kiritimati, and midnight in Berlin), using `chrono-tz` in tests only.
- [x] daylight-saving changes. Mac: DONE. **Fixed:** in zones whose clocks skip midnight (Havana, Santiago), on that day the earlier days started at 1 AM, so 0:00–0:59 was counted a day early. Windows: DONE. **Fixed, worse here:** on such a day the old code couldn't find midnight and used the current time instead, so "today" began at noon and the day before lost its morning; days now start at their first moment that exists (`day_start`). New York's spring and autumn changes were already right.
- [x] historical heatmap accuracy against a known dataset. Mac: DONE (four weeks of files, all 672 cells). Windows: DONE, the same dataset and answers.
- [x] memory and time on a large transcript set, measured on both platforms. Mac: 33 files, 499 MB, release build, two runs: 4.9–5.2 s CPU in the first 30 s, footprint 20 MB (peak 29 MB). Windows (2026-12-05): real logs, 66 files, 327 MB: first scan 0.98 s, app start plus first scan 2.2–2.4 s CPU in the first 30 s, peak working set 41–42 MB, three runs; made-up logs, 1.1 GB with 100 times the responses: first scan 3.8 s, 144 MB private afterwards (details in F). Mac, a comparable made-up set (2026-12-05, `18e095f` code, release build, Intel Mac; 40 files, about 1.1 GB, 502,582 responses, two runs each; different generator and hardware from Windows): first scan 27–29 s CPU, done within 30 s; card closed afterwards about 0.03% of one core (the Mac rescans only while the card is open); card open (test window, not the popover) 4.2–4.3 s CPU per minute (about 7% of one core); footprint 161–179 MB, peak 191–197 MB. A sample with the card open showed the time in the per-response calendar hour lookup in `compute`. Not changed for v1.0.

### F. Performance (re-measure; don't reuse old numbers)
- [x] Windows idle, card closed, pill showing, 60 s: 1.66% of one core (0.08% of the 22-thread CPU), working set 33.6 MB, private 17.4 MB, on the installed app while Claude Code was working in another window (the log scan runs every 5 s, the default, and finds new lines each time). Quiet (`--demo`, an empty log folder, pill showing): 0.47% of one core, working set 27.9 MB, private 11.9 MB. (Windows PC, 2026-12-05; the installed build `63c80d4`, whose Rust code is unchanged on `main` `08472b0`; demo runs from the same code).
- [x] Windows with the card open, 60 s: 3.56% of one core (0.16% of the CPU), working set 48.2 MB, private 25.0 MB, installed app on 327 MB of real logs (Windows PC, 2026-12-05; the installed build `63c80d4`, whose Rust code is unchanged on `main` `08472b0`; demo runs from the same code).
- [x] macOS idle: 0.05% CPU over 60 s, footprint 17.6 MB (peak 23.6 MB), RSS 31 MB (Intel Mac, 2026-12-05).
- [x] macOS with the card open: 0.28% CPU over 60 s, footprint 21.4 MB (peak 29.1 MB), RSS 75 MB on 514 MB of real logs; measured on the test window showing the same view, not the menu bar popover (Intel Mac, 2026-12-05).
- [x] Startup time. Mac: menu bar item 0.52–0.56 s after launch, three runs (Intel Mac, 2026-12-05). Windows: pill visible 0.25–0.38 s after launch with no logs and 0.21–0.25 s with the real logs, three runs each (`--demo`, so no network wait) (Windows PC, 2026-12-05; the installed build `63c80d4`, whose Rust code is unchanged on `main` `08472b0`; demo runs from the same code).
- [x] Large-transcript scan. Mac: 18 files, 514 MB; start plus first scan used 5.1 s of CPU, peak footprint 29 MB (Intel Mac, 2026-12-05). Windows (Windows PC, 2026-12-05; the installed build `63c80d4`, whose Rust code is unchanged on `main` `08472b0`; demo runs from the same code):
  - Real logs, 66 files, 327 MB, 5,137 responses: first scan 0.98 s, rescan 14 ms, computing the card's figures 4.6 ms (`real_logs_timing`). The app's start plus first scan used 2.2–2.4 s of CPU in its first 30 s, peak working set 41–42 MB, three runs.
  - Made-up logs, 40 files, 1.1 GB, 502,582 responses (about 100 times the real count): first scan 3.8 s, computing the figures 0.26 s. The app used 12.2 s of CPU in its first minute and kept 144 MB private (peak working set 205 MB), because the figures are recomputed on every log scan (every 5 s by default) and every response from the last 29 days is held in memory. Fine at real sizes; a cost that grows with the number of responses, noted for later rather than fixed now.
- [x] Polling frequency (expected: one request per refresh interval, at least 20 s apart). Mac: 33 successful fetches logged that day, median gap 120 s; the one gap under 19 s was across an app restart (Intel Mac, 2026-12-05). Offline retries 10, 21, 40, 80 s. Windows: the installed app's `history.jsonl` (one sample per successful fetch; demo runs never write it) has 63 fetches from 14:58:19 to 17:03:50 on 2026-12-05, interval set to 120 s: shortest gap 120.3 s, median 120.5 s, and one 182 s gap across a sleep. Over the whole file (1,625 samples since 2026-11-12) the 4 gaps under 20 s are all across a restart or reinstall, or from the old Python app; none inside one run of the Rust app.
- [ ] Refresh and sleep/wake. Mac: refresh, expiry recovery and offline recovery checked (Intel Mac, 2026-12-05); sleep/wake on the #22 CI build: asleep 20:55:20 to 21:06:01 (`pmset` log, with one short dark wake), the app logged the wake at 21:06:01 and fetched at 21:06:02 without a restart or click; the owner saw it had updated itself (Intel Mac, 2026-12-05). A long overnight sleep is unchecked. Windows: in daily use the app logged `resumed after 105s` at 16:15:39 on 2026-12-05 and fetched in that same second (`history.jsonl`), then went back to every 120 s. Only a short sleep, and not set up as a test; a long overnight sleep is still unchecked. Refresh now (`0x8004`) checked by `expired_signin_test.py` (8/8, Phase 4).

### G. Docs, screenshots and distribution (Phase 5)
- [x] Real macOS screenshots: `docs/images/macos/` (#17), demo data, the real popover material over a plain backdrop; no personal data.
- [x] `docs/images/windows/` and `docs/images/macos/`. Windows done (#16): retaken from `63c80d4` with the Phase 4 labels, dark and light, first-run screens, pill states, from made-up logs (`rust/scripts/readme_screenshots.py`). Mac done in #17.
- [x] README gives both platforms equal weight (branch `v1-phase5-readme-mac`): the top shows the Windows and Mac cards side by side, and the Mac menu bar states sit beside the pill states; "Before you start", "Using it" and "Settings" each show both; the platform table splits start at login (both) from alerts (Windows only); Mac install says to allow it again for each new version and mentions Launch at login.
- [x] Non-technical walkthrough in the README: plain-language setup, the desktop-app note, account vs this computer, expired and offline help
- [ ] Every install and troubleshooting step checked. Windows (branch `v1-windows-platform-checks`, 2026-12-05): Option A with the CI artifact of `18e095f` (named `ClaudeUsageWidget-dev-windows-x64.exe`, version 0.1.0; the README's PowerShell hash check prints `True` against a `.sha256` made the release job's way; installed in test mode and ran). Option B from a fresh clone of `main`: builds in 54 s. Uninstall: see D. Troubleshooting: every reason in the table checked against the app's wording and timings (offline retries 10/20/40/80 s, 20 s refresh spacing, the 429 back-off); **fixed:** "No sign-in found" isn't a label either app shows (both say "Not signed in"), and "Unexpected response" was missing. Not checked: the SmartScreen prompt (a `gh` download has no download mark, so Windows doesn't warn), a browser download, and the Mac steps (the Mac's).
- [x] LICENSE: MIT
- [x] Windows release checksum: the release job writes `<exe>.sha256` as `<hash>  <file name>` (the Mac's format) and uploads it. Evidence: the same command run locally on the release exe; `sha256sum -c` says OK and PowerShell `Get-FileHash` matches. Ran in CI on test tag `v0.1.0` (2026-12-06): the downloaded pair verifies with `sha256sum -c`.
- [x] macOS DMG checksum instructions checked: `shasum -a 256 -c` on the pair downloaded in a browser from the #17 CI run says OK (Intel Mac, 2026-12-05).
- [ ] Signing and notarization path documented (decision: deferred; see S9)
- [x] Release workflow checked end to end before any tag. Windows half reviewed read-only (branch `v1-phase5-windows`):
  - tag pushes skip the `paths` filter, so a tag always builds; the release job is draft-only, `contents: write` in that job only, serialised with the Mac's by `release-<tag>`; whichever job runs first creates the draft with `.github/RELEASE_NOTES.md`.
  - **Fixed:** no `.sha256`; a dead `macos-port` push trigger.
  - **Fixed (guard):** the exe's version comes from `rust/Cargo.toml` (`0.1.0`), so a `v1.0.0` tag would ship an exe saying 0.1.0. A tagged build now fails unless the tag equals `v` + the Cargo version. Bumping it is part of cutting the release (owner).
  - Mac half reviewed (#17). **Fixed:** the `.sha256` held the path `build/…`, so a downloaded pair failed to verify; the dead `macos-port` trigger; `INSTALL.txt` said Open Anyway is needed only once. **Added:** a tag that isn't `vX.Y.Z` fails, and CI checks the DMG name and checksum (passed on #17). The Mac version and DMG name come from the tag.
  - **Test tag `v0.1.0`** (owner's decision, 2026-12-06) on `main` `6255690`, which matched `rust/Cargo.toml` 0.1.0: both jobs passed (runs 47611368052 (Windows) and 47611368039 (macOS)) and made one draft (not a pre-release) titled "Claude Usage Widget v0.1.0" with `ClaudeUsageWidget-v0.1.0-windows-x64.exe` (1,131,520 bytes, file version 0.1.0), `ClaudeUsageWidget-v0.1.0-macOS-universal.dmg` (2,097,698 bytes) and a `.sha256` for each. Downloaded: both pairs verify with `sha256sum -c`; the release text equals `.github/RELEASE_NOTES.md`. Nothing was published; the draft and the tag were deleted afterwards (no releases or tags left). The DMG wasn't installed from this draft (the Mac was off); the same job's DMG was installed in #17.

### H. Product evaluation (decide, don't build by default)
- [ ] Competitor review (Claude Tracker, AI Usage Menu, MyUsage, the bozdemir widget, Claude Usage Bar, Mimir): not done; the owner decided without it (2026-12-06).
- DEFERRED Evaluate: multiple accounts, better per-model usage, Mac notifications, 30-day history, WidgetKit, API spend, Codex, a terminal statusline. All are post-v1.0 ideas (owner, 2026-12-06).
- [x] Decide what's in v1.0 and what's deferred: ship v1.0 as it is; everything above is deferred (owner, 2026-12-06), in line with "glance and go".

### I. Final report (Phase 6)
- [x] The A–J report: [`V1_REPORT.md`](V1_REPORT.md) (2026-12-05, from `main` `52104a3`): executive summary, finding matrix, files changed, security, onboarding, testing, docs, deferred work, owner decisions, readiness.
- No release tag until this is done.

## 3. Owner decisions
| Decision | Status |
|---|---|
| License | MIT (decided 2026-12-04) |
| Dependabot / CodeQL | Dependabot config added; security alerts: owner can switch on in settings; CodeQL deferred |
| Signing / notarization | deferred until wider sharing |
| Delete `docs-testing-main` | Gone from GitHub (checked 2026-12-04). |
| Delete `v1-hardening` | Fully merged into `main` (checked 2026-12-04). Keep it until the owner says. |
| Release workflow test | done: test tag `v0.1.0`, draft checked and deleted (2026-12-06) |
| §2-H product evaluation | ship v1.0 as is; all ideas deferred (2026-12-06) |
| Untested items (§2-C, §2-D) | accepted as known risks (2026-12-06) |
| Version 1.0.0 | done: `rust/Cargo.toml` 1.0.0 (2026-12-06) |
| Release tag | `v1.0.0` tagged by the owner and published (2026-12-06) |
