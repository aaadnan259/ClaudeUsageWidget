# Claude Usage Widget for macOS

A native menu bar app (Swift, SwiftUI + AppKit) that shows the same two numbers as the Windows widget: the **5-hour session %** and the **weekly %**, with reset times, a pace forecast and honest freshness.
It lives in `macos/`. The Windows app (`rust/`) is unchanged.

- [Install](#install)
- [Status: what works, what's verified](#status)
- [Architecture assessment](#architecture-assessment) (Phase 1)
- [Authentication](#authentication) (the main technical risk)
- [Undocumented endpoint](#reliance-on-an-undocumented-endpoint)
- [Build, test and release](#build-test-and-release)
- [Roadmap](#roadmap)

## Install
Download the DMG from [Releases](https://github.com/aaadnan259/Claudial/releases): `Claudial-vX.Y.Z-macOS-universal.dmg` (v1.0.0 is `ClaudeUsageWidget-v1.0.0-macOS-universal.dmg`). Builds between releases are the **Claudial-macOS-…** artifact of the newest green run under [Actions → macOS](https://github.com/aaadnan259/Claudial/actions/workflows/macos.yml) (sign in to GitHub to download).

1. One file covers Apple Silicon and Intel; it needs macOS 14 (Sonoma) or later. To check a download, put the `.sha256` file next to it and run `shasum -a 256 -c <file>.sha256` in that folder.
2. Open the DMG and drag **ClaudeUsageWidget** onto **Applications** with Finder.
3. Open it from Applications.

**First launch.** The app is **not signed with an Apple Developer ID and not notarized** (that needs a paid Apple membership). So the first time, macOS says it can't verify the developer. This is expected. To open it:
- **macOS 15 Sequoia and later:** try to open it once and dismiss the warning. Then go to **System Settings → Privacy & Security**, scroll to the message about ClaudeUsageWidget, click **Open Anyway** and confirm with your password or Touch ID.
- **macOS 14 Sonoma:** Control-click the app in Applications → **Open** → **Open**. "Open Anyway" in Privacy & Security works too.

You need to do this once for each new version. **Don't** turn Gatekeeper off for the whole Mac, and you don't need any Terminal commands.

**Sign-in.** The widget uses Claude Code's existing sign-in. If you haven't already: run `claude` in Terminal, then `/login`. Signing in only through the Claude desktop app's Code tab isn't enough: on the test Mac that left a Keychain item with no usable access token, and `claude` → `/login` in Terminal fixed it. macOS may then ask whether **"security" may access "Claude Code-credentials"** in your Keychain: see [Authentication](#authentication) for what that is. Choose **Always Allow** to not be asked again, or **Deny** to stop the widget reading it.

To check everything from Terminal without opening the UI:
```
/Applications/Claudial.app/Contents/MacOS/Claudial --diagnose
```
It reports where the sign-in was found (never the token), whether it has expired, and the session and weekly numbers from one request.

**Uninstall:** turn off **Launch at login** in its settings if you turned it on, quit it (⚙ → Quit), delete it from Applications, and optionally delete `~/Library/Application Support/Claudial/` (and `ClaudeUsageWidget/`, the folder before the rename).

## Status
| Piece | State |
|---|---|
| `UsageCore`: parsing, freshness, forecast, timeline, history, activity scanner, settings | Done, unit tests ported from Rust + the shared parity table |
| Sign-in (Keychain → file), read-only; first-run and sign-in-problem screens | Done; walked through on a real account (below) |
| Usage client (URLSession), polling loop with the Windows scheduling rules | Done |
| Menu bar ring + %, and the Windows details card as the popover | Done; clicked through in the real popover (below) |
| Settings inside the card (theme, launch at login, weekly in menu bar, per-model limits, refresh interval) | Done. Launch at login: turns on, stays on across an update, and starts the widget at log-in |
| `--diagnose`, `--demo`, `--version`, `--snapshot` | Done |
| Universal `.app`, unsigned DMG, GitHub Actions release job | Written; the release job has never run |
| Alerts | Deferred past v1.0 (owner, 2026-12-05) |
| Floating pill | Not planned for v1.0 |

![Menu bar states](images/macos/menubar-states.png)

### Verified vs. not verified
The code is written on Windows. It's compiled and unit-tested by the `macOS` workflow (macos-15 runner), and the CI DMG was tested by hand on an **Intel Mac, macOS 15.7.9** (2026-12-01; see [MACOS_TESTING.md](MACOS_TESTING.md)):
- **Passed on the Intel Mac:** universal/ad-hoc/quarantine checks; Gatekeeper "Open Anyway"; reading the Keychain sign-in (after `claude` → `/login` in Terminal) and `--diagnose` matching Claude Code's own numbers; settings saved to `config.json`; the warn, crit and stale demos; menu bar in Light and Dark; offline (retries at 10/20/40/80 s, then recovered by itself); expired sign-in sends nothing; sleep/wake refresh.
- **Found, fixed and retested (commit `309e9c9`):** Light and Dark now reach the popover and Settings windows, and Match System follows the Mac; the log says why an expired or rejected sign-in isn't sent; `--diagnose` names the `CUW_CREDS_PATH` override. The rejected-token test sent exactly one request in 5½ minutes (the earlier second `HTTP 401` wasn't reproduced; most likely a Refresh click).
- **Fixed after the retest, checked on the Mac (commit `8966393`):** a Refresh click while a request was already out sent a second request 20 s later. Early refreshes are now logged (`early refresh deferred` / `ignored: rate-limited` / `request sent`). On the Mac, a double-click gave one request, and a click 6 s after a request was deferred to keep the 20 s gap.
- **Not yet tested:** Keychain **Deny** (the test Mac never showed a Keychain dialog: `security` was already trusted for the item); the refresh spinner; macOS 14; a physical Apple Silicon Mac.

Earlier checks that still hold:
- The shared test table (`shared/fixtures/parity_cases.json`) passes against the **Rust reference** (`cargo test`, 40 tests). The Swift tests check the same table, so once they pass on a Mac, the two implementations agree on formatting, freshness, verdicts, parsing, backoff and the forecast slope.
- The Windows app's behaviour is unchanged: the only Rust change is a test-only module (`rust/src/parity_tests.rs`).

Still open: the exit status `security` returns on **Keychain Deny** (assumed 51 or 128; anything else is reported as a generic Keychain failure), and Gatekeeper on macOS 14.

**Physical test checklist (Intel Mac):** [MACOS_TESTING.md](MACOS_TESTING.md).

Commands for a Mac with Xcode (development only; testers don't need Xcode):
```
cd macos
swift test
swift run ClaudeUsageWidget --demo            # fake numbers, writes nothing
swift run ClaudeUsageWidget --diagnose        # the real sign-in, one request
bash scripts/build_app.sh 0.1.0 && bash scripts/make_dmg.sh 0.1.0
open build/Claudial.app
```
Demo switches, as on Windows: `CUW_DEMO_OFFLINE=1` (goes stale after 25 s), `CUW_DEMO_STILL=1`, `CUW_DEMO_SCENARIO=warn|crit` (80% / 93%) or `setup|signin|expired|denied` (the first-run screens).

Test-only options and switches:

| Option or variable | What it does |
|---|---|
| `--snapshot <folder>` | Renders the card with demo data to PNGs (rings, bars, settings; dark and light), then exits. Reads and sends nothing |
| `--window` | Shows the live card in a floating window. Needs `--demo`, or `CUW_DATA_DIR` plus `CUW_CREDS_PATH` or `CUW_NO_KEYCHAIN` |
| `CUW_WINDOW_VIEW=rings\|bars\|settings`, `CUW_WINDOW_THEME=dark\|light` | What `--window` shows |
| `CUW_WINDOW_BACKDROP=1` | A plain window behind the `--window` card, for screenshots |
| `CUW_DEMO_NO_CHIP=1` | Only with `--demo`: no "Demo" chip and no demo sign-in line, for README screenshots |
| `CUW_SCREEN_HEIGHT=<points>` | Stands in for the screen height, to check the compact card (below 747 the activity section is left out) |
| `CUW_CREDS_PATH` | A test sign-in file; the Keychain is skipped. With an expired token in it, no request is sent |
| `CUW_NO_KEYCHAIN` | Never touches the Keychain, so a test with a fake `CLAUDE_CONFIG_DIR` can't pick up the real sign-in |
| `CUW_DATA_DIR` | A separate folder for settings, history, state and log |
| `CUW_PROJECTS_DIR` | Reads Claude Code logs from another folder |
| `CUW_USAGE_URL` | Sends the usage request to a mock server. Honoured only for `127.0.0.1`, `localhost` or `[::1]`; anything else is ignored and logged |

To see the activity tiles from your real logs without any request: `--window` with an expired test sign-in and a temporary data folder.

## The card
The popover is a point-for-point port of `rust/src/ui/card.rs`, `card_extra.rs` and `theme.rs` (360 points wide) into `Views/Card*.swift`. Change the Windows card first, then mirror it.

Deliberate differences:
- San Francisco instead of Segoe UI, and the menu bar popover's own window and material instead of acrylic.
- The footer has a ↻ button after "Updated …" (the Windows card has none; its pill's menu refreshes, and the Mac has no pill). The text and button are one click target; ⌘R and right-click → Refresh Now work too.
- Settings lists only what works on the Mac: **Launch at login** in place of Start with Windows; no pill, taskbar or alert rows.
- Esc closes the card, as on Windows. The Mac does it with a key monitor that clicks the menu bar item (`Platform/EscToClose.swift`), so the item is ready for the next click.
- Not ported: the open fade/slide (macOS animates the popover itself).

`ClaudeUsageWidget --snapshot <folder>` renders the card with demo data to PNGs (rings, bars, settings, first-run screens; dark and light) to compare with `docs/images/windows/card-*.png`. The README images in `docs/images/macos/` are `--demo --window` captures with `CUW_DEMO_NO_CHIP=1` and `CUW_WINDOW_BACKDROP=1`, so they show the real popover material and nothing from the desktop.

`--demo --window` shows the live card in a floating window over the popover material, since the menu bar item can't be clicked by a script.

**Checked that way on the Intel Mac (2026-12-02, demo data):** rings, bars, settings, critical (pulse), stale and light render; arcs, numbers and the line replay on opening; the dark card is neutral grey over the real material (the navy tone is only in `--snapshot` stills). CPU with the card open: about 1.4% (about 15% before the halo and pulse moved to Core Animation, so don't drive repeating animations with `TimelineView`). **Not checked:** the real menu bar popover, hover states, the heatmap tooltip and paging, clicking the view toggle and settings, activity numbers from real logs. Light looked washed out over a dark desktop.

**Activity against real logs (same Mac, 14 transcripts, about 420 MB in the last 29 days; no requests sent):** tokens today, responses, 7 days, tokens/min and active sessions matched a separate recount exactly when compared at the same moment, and the open card redraws as the logs grow. The first scan took about 4 s of CPU. Memory was first too high with these logs: a 475 MB peak during the first scan and 106–135 MB resident. Fixed in the activity scanner (an autorelease pool per read chunk, decoding only the counted fields, no copy per line): peak physical footprint about 20 MB with the card closed and 30 MB open, steady footprint about 10 MB closed and 24 MB open. Resident size 60–64 MB closed, 30 MB in one open-card reading. Measure with `vmmap --summary <pid>`; keep the scanner from building objects for message content. CPU with those logs (before the memory fix): 0.4% closed and 0.6% open over 60 s with the logs mostly quiet; about 2.5–2.7% in an 11 s sample, closed and open, while a Claude Code session was writing to them (too short to rely on).

**Real menu bar popover (Intel Mac, 2026-12-04, build `0101602`):** the user switched to bars, hovered the heatmap, refreshed from the footer, changed Light / Dark / Auto in Settings, and closed and reopened the card; everything worked. Screen captures confirmed the card, its neutral grey Dark background and live updating. The log showed refreshes at least 20 s apart; footprint 30 MB (peak 32 MB). Not exercised: heatmap paging (no older weeks), macOS 14, Apple Silicon.

## First run and sign-in problems
Shown when there are no numbers at all; with cached numbers the card keeps showing them, greyed, with the reason (as on Windows). Titles, wording and buttons are in `UsageCore/SignIn.swift` and match `empty_text` / `empty_buttons` in `rust/src/ui/card.rs`.

| State | When | Menu bar | Buttons |
|---|---|---|---|
| Not set up | No sign-in and no Claude Code folder | Set up Claude Code | Check again, Setup guide |
| Not signed in | The folder exists, no sign-in (including a Keychain item without a token) | Sign in to see limits | Check again, Setup guide |
| Expired | Past its date, or rejected with 401 | Sign-in expired | Check again, Setup guide |
| Keychain denied (Mac only) | The Keychain prompt was refused; held 30 minutes or until Check again | Allow Keychain access | Check again |
| Error / offline | As before | — | Check again |

**Quick pickup.** Not set up or not signed in: looks every 10 s. Expired: every 15 s. Nothing is sent until there is a sign-in that may be sent. Before reading a secret it compares a stamp of the sources (each Keychain item's modification date, read as attributes only, and the credentials file's time and size); unchanged means no read, so macOS isn't asked again. A rejected sign-in is remembered as a SHA-256 in memory and re-sent only if it changes, on Check again, or after 30 minutes. Requests stay at least 20 s apart (the existing single immediate retry after a 401, when the sign-in has just changed, is unchanged).

**Tested (Intel Mac, 2026-12-04, branch `v1-onboarding-mac`)**
- `swift test`: 53 tests, including the state choice, wording, buttons, menu bar text, the re-read gate and the shared `setup` freshness row.
- `--snapshot`: all four screens in dark and light.
- Live with fake data only (fake `CLAUDE_CONFIG_DIR`, `CUW_NO_KEYCHAIN`, loopback mock server): no folder → "Set up", no requests; folder created → "Sign in", no requests; fake sign-in file written → one request after 2 s; rejected → "Expired", not re-sent in 53 s; file replaced → picked up after 9.5 s; replaced 1 s after a rejection → sent 20.3 s after it; expired by date → no request, valid file picked up after 11 s. The fake values appeared in no log.

**Tested on the real account (Intel Mac, 2026-12-04, build `f09edc6` installed as the working app)**
- Claude Code signed out with `claude auth logout` and the widget's history moved aside (restored afterwards): menu bar "Sign in to see limits", log `sign-in: none found`, no request sent.
- **Check again** clicked in the running app: logged as a refresh request, no error.
- **Setup guide** clicked: the README opened in the browser.
- New `/login` in Terminal: Claude Code created its Keychain item at 21:11:40 and the widget fetched real numbers at 21:11:44 with no restart. **No Keychain or password dialog appeared** (the user saw none; a window watcher running from 21:11:22 saw none either).
- No warnings in the log; the first launch of the new build was rate-limited once (429) and recovered by itself.

**Not tested**
- The "Set up Claude Code first" screen on a real Mac (needs no `~/.claude` folder; moving the real one would disturb Claude Code).
- The denied state with a real Keychain prompt (exit codes 51/128 are still assumed).
- A prompt answered "Allow" once rather than "Always Allow" (the item-date check is built to avoid re-reading then).
- A first run by a non-technical person.

## Checks on the real popover (Intel Mac, 2026-12-05, Phase 5 build installed as the working app)
- **Expiry and recovery:** the lapsed sign-in showed the last numbers greyed; after running `claude` it recovered without a restart.
- **Phase 4 labels:** heading, the line under it and the tiles' tooltip, as written.
- **Settings:** Theme showed Auto; **Launch at login** turned on (`macOS says: on`) and stayed on after the app was replaced.
- **Compact card** (`CUW_SCREEN_HEIGHT=600`): the activity section left out, card 420 points tall.
- **Keychain refused** (login keychain locked, a test copy with an empty data folder): one dialog, cancelled → the denied screen and "Allow Keychain access", no further prompts. **Check again** → a second dialog; password → real numbers.
- **Offline:** Wi-Fi off for 4 minutes → greyed numbers, "Offline", forecast paused; fetched 28 s after Wi-Fi returned.
- **Closing the card** (local build with Esc added, owner's report): Esc closes it, from settings too, and it reopens on the main view; the next single click on the ring opens it; clicking elsewhere closes it.
- **Found and fixed:** offline retries had become 20/20/40/80 s since the first-run work (the 20 s gap was applied to every request). Now only a sign-in pickup waits for it; measured against a dead local port: 10, 21, 40, 80 s.
- **Found and fixed:** with a long stale message the footer cut off the reason beside the ↻ button; it now shows the reason alone when both don't fit.
- At start-up a saved window whose reset time has passed isn't shown (as on Windows), so after a long gap only the weekly limit may appear until the first fetch.

**Performance (same day):** menu bar item 0.52–0.56 s after launch; card closed 0.05% CPU, footprint 17.6 MB; card open (test window) 0.28% CPU, footprint 21.4 MB on 514 MB of real logs; start plus first scan 5.1 s of CPU.

**The #17 CI build:** downloaded in Chrome, `shasum -a 256 -c` OK, run and installed to Applications by the owner, who reports it works; launch at login stayed on and it fetched real numbers.

**Clean install and log-in (same day, #17 CI build):** the owner installed the quarantined DMG from a new macOS user account and reports the "Set up Claude Code first" screen and everything else as expected. After logging back into their own account the widget started by itself (system log: loginwindow autolaunched it as a login item).

**The `main` build installed (#22 CI build, `dcc98af`, same day):** replacing the copy that had been installed from the other test account first needed `sudo chown` back to the owner's account (Finder couldn't replace another user's app). Launch at login stayed on.

**Upgrade to Claudial (2026-12-06, Intel Mac, macOS 15, `main` at `71a3fd5`, build of 1.0.0 from this checkout):** `swift test` 71 passed. `build_app.sh 1.0.0` gave a universal, ad-hoc-signed `Claudial.app` (`Contents/MacOS/Claudial`; `AppIcon.icns`, `AppIcon-Dark.icns`, `AppIcon-Light.icns`; bundle identifier unchanged). Before the first start `~/Library/Application Support/Claudial` did not exist; `ClaudeUsageWidget/` held `config.json`, `state.json`, `history.jsonl` and `widget.log`. With the old app quit (Launch at login turned off first), `Claudial.app` was copied to `/Applications` and opened (a local build has no quarantine mark, so no Gatekeeper step): `config.json`, `state.json` and `history.jsonl` were copied byte for byte into `Claudial/` (`cmp`), the old folder was unchanged (same sizes and times), and `widget.log` started fresh ("started 1.0.0"). The settings matched the old app (theme Light, refresh 120 s, menu bar weekly % off). The card showed "Sign-in expired" (Claude Code's own token had run out; unrelated to the rename). The owner switched **App icon** Dark and Light: `icon_theme` was saved in `config.json`, and the Finder icon stayed as it was, as designed. **Launch at login** on: the log said "turned on (macOS says: on)" and `sfltool dumpbtm` listed one entry for the bundle identifier, `/Applications/Claudial.app`, none for the old app. README screenshots retaken (`--demo --window`, `CUW_DEMO_NO_CHIP=1`, `CUW_WINDOW_BACKDROP=1`, captured with `screencapture -R`): the header now says Claudial and settings show the App icon row. **Not yet checked:** that Claudial starts at the next login, and the About panel or alert icon.
- **Light:** card, heatmap tooltips and settings captured on the real popover.
- **Heatmap paging:** with made-up logs for four weeks (`open --env CUW_PROJECTS_DIR=…`), back to the oldest week and forward; dates, totals and a hovered value matched.
- **Sleep and wake:** asleep for 10.7 minutes; fetched 1 s after waking, without a click.

**Still not checked:** a long overnight sleep, a per-item Keychain "Allow" once, a real sign-in with a custom `CLAUDE_CONFIG_DIR`, macOS 14, Apple Silicon.

## v1.0 hardening (Mac)
**Changed**
- `CUW_USAGE_URL` is honoured only for this machine (`UsageAPI.isLoopbackURL`, the Windows rules), because the sign-in token is sent there. Otherwise the real endpoint is used and a warning is logged, without the value.
- Redirects are refused (`UsageAPI.makeSession`): the 3xx is handled as an HTTP error, so the token goes only where it was sent.
- Transcript lines with neither `message.id` nor `requestId` are no longer merged into one event.
- With `CLAUDE_CONFIG_DIR` set, the suffixed Keychain item is tried first (see [Authentication](#authentication)).

**Tested**
- `swift test`: 45 tests, including the Windows URL accept/reject list, a redirect from a loopback-only server (the test fails without the delegate), the no-id lines case and the Keychain item names.
- Live on the Intel Mac with fake sign-ins and a local server: a non-loopback override was refused and logged; `--diagnose` (via `127.0.0.1`) and the app (via `localhost`) reported `HTTP 302`, one request each, nothing sent to the redirect target.
- Live: `--diagnose` with a test `CLAUDE_CONFIG_DIR` looked up the suffixed item, found no sign-in in it and fell back to the plain one.

**Not tested**
- Reading a real sign-in from a suffixed item (needs a `/login` under a custom folder).
- The counting fix on real data: the Mac's transcripts have no usage lines without both ids (0 of 7,851).

## Architecture assessment
*Phase 1, from reading the source (2026-12-01).*

**The current app is the native Rust one** (`rust/`, Direct2D + DirectComposition + Win32). The Python app (`cuw/`) is a fallback. There were no CI workflows or GitHub Releases before this work; Windows users build from source.

**What's portable.** About 1,800 lines of the Rust app are pure logic with 33 unit tests:

| Rust file | What it does | Mac |
|---|---|---|
| `model.rs` | `fmt_*`, `display_pct`, `freshness`, `forecast_verdict`, `build_model`, `build_timeline` | Ported to `UsageCore/{Format,Model}.swift` |
| `data/mod.rs` | `parse_iso`, `reset_key`, window names | `UsageCore/{Time,Limits}.swift` |
| `data/fetch.rs` | response parsing, HTTP status texts, 429 backoff, offline retry, the poll loop | Parsing and policy → `UsageCore/Limits.swift`; loop → `UsageStore.swift` |
| `data/history.rs` | `history.jsonl`, series, least-squares ETA, last week's peak | `UsageCore/History.swift` (same line format) |
| `data/logs.rs` | incremental transcript scanner | `UsageCore/ActivityScanner.swift` |
| `config.rs` | config.json with type-checked defaults | `UsageCore/Settings.swift` |
| `alerts.rs` | 75/90, reset and pace alerts | Phase 5 |

**What's Windows-only** (not ported, replaced by native Mac equivalents): `ui/*` (Direct2D drawing) → SwiftUI; `tray.rs`, `taskbar.rs` → `MenuBarExtra`; `winutil.rs` (placement, fullscreen, autostart, foreground window) → AppKit/`SMAppService` in later phases; `install.rs` → drag-to-Applications; HTTP through `curl.exe` → `URLSession`.

**Keeping the two in step.** Rust is the behavioural reference. `shared/fixtures/parity_cases.json` holds input/expected pairs for every honesty rule; `rust/src/parity_tests.rs` and `macos/Tests/UsageCoreTests/ParityTests.swift` both check it. A change to a rule should change that table first.

**Data on the Mac** (`~/Library/Application Support/Claudial/`; on first start `config.json`, `state.json` and `history.jsonl` are copied from `ClaudeUsageWidget/` if `Claudial/` has no `config.json`): `config.json` (same key names as Windows where the meaning is the same; written as UTF-8 without BOM), `history.jsonl` (same line format), `widget.log` (lines end in `[macos]`, rotated at 512 KB). Nothing secret is stored there.

**Claude Code activity.** Claude Code writes transcripts to `~/.claude/projects/**/*.jsonl` on macOS as on Windows (`$CLAUDE_CONFIG_DIR/projects` if that's set). The scanner keeps the Rust rules: appended bytes only, partial last lines held back, de-duplication by `(message.id, requestId)` (a line with neither id is keyed by a hash of its content, kept in memory only), input + output + cache-write tokens, a 29-day window.

### Design decisions (macOS)
| Topic | Choice | Why |
|---|---|---|
| Language/UI | Swift 5 mode, SwiftUI `MenuBarExtra(.window)` + AppKit where needed | Native, no dependencies; tools-version 5.9 builds on Xcode 15 and 16 |
| Dependencies | **None** | Foundation, SwiftUI, AppKit only |
| Primary UI | Menu bar ring + session %, popover with two rings | The Mac convention for glanceable status; the floating pill comes later as an option |
| Menu bar icon | Template (monochrome) ring normally; amber/red arc from 75/90%; grey ring + amber dot when stale | Follows the menu bar's light/dark tint; never lets old numbers look live |
| Theme | Auto (follows the system) by default, or Dark / Light; a saved choice is kept | Same default as Windows (owner, 2026-12-05) |
| Launch at login | `SMAppService.mainApp`; the state is read back from macOS, not stored in config.json | The person can also change it in System Settings. A translocated copy is refused, because macOS would remember its temporary path |
| Sign-in | Read-only; never refreshes | See below |
| Binary | One universal (arm64 + x86_64) build | No dependencies, so a universal build is reliable; one download for everyone |
| Signing | Ad-hoc only, no notarization | No paid Apple account; ad-hoc keeps the bundle consistent so Apple Silicon will run it |

## Authentication
**What Claude Code does on macOS.** Several third-party tools ([ai-usagebar](https://docs.rs/crate/ai-usagebar/0.20.0/source/src/anthropic/keychain.rs), [claude-usage](https://docs.rs/crate/claude-usage/0.2.3/source/src/credentials/macos.rs)) and [anthropics/claude-code#9403](https://github.com/anthropics/claude-code/issues/9403) report that Claude Code on macOS stores its OAuth sign-in in the **login Keychain** as a generic password, service **`Claude Code-credentials`**. The secret is the same JSON as `~/.claude/.credentials.json` on Windows/Linux: `{"claudeAiOauth": {"accessToken", "refreshToken", "expiresAt", "subscriptionType", …}}`. **Anthropic doesn't document this.** Confirmed for this project on an Intel Mac (macOS 15.7.9) after signing in with `claude` → `/login` in Terminal. Signing in only through the Claude desktop app's Code tab left the item without a usable access token.

**What the widget does:**
1. Reads that Keychain item with Apple's `/usr/bin/security find-generic-password -s "Claude Code-credentials" -w`. The secret comes back over a pipe: it is never on a command line, in the log or on disk.
2. If there's no Keychain item, reads `~/.claude/.credentials.json` (or `$CLAUDE_CONFIG_DIR/.credentials.json`).
3. Keeps the token in memory, and reads again only when it has expired or the API answers 401.

**Why `security` rather than the Keychain API directly.** The item's access list trusts the tool that created it. Reading it with `SecItemCopyMatching` from this app would show a Keychain prompt, and because the app is only ad-hoc signed, **macOS would ask again after every update** (and possibly every time Claude Code rewrites the item). Going through the same Apple tool is the least intrusive route. If macOS does show a prompt, it's macOS asking, in its own dialog: the widget never asks for, sees or stores your password. **Deny** is respected: the widget then doesn't ask again for 30 minutes, or until you click Refresh.

**Read-only, on purpose.** The Windows app renews an expired token itself and writes it back. The Mac app **never does**: refresh tokens rotate, so a second writer could leave Claude Code holding a dead token, and writing into Claude Code's Keychain item would interfere with it. When the token has expired, the widget shows the last numbers as stale with "Sign-in expired", doesn't send the dead token, and picks up the new one as soon as Claude Code renews it (running `claude` does that). *Trade-off:* if you don't use Claude Code for longer than the token lives, the widget goes stale until you next run it. Renewing in the widget would avoid that, at the risk above; that's a product decision, not made here.

**What the widget never does:** ask for a Claude password, open a browser sign-in, store any credential of its own (so it has nothing of its own to put in the Keychain), log a token (`OAuthCredentials` redacts itself even when printed), or change Claude Code's files.

**With `CLAUDE_CONFIG_DIR` set**, Claude Code names the item `Claude Code-credentials-<8 hex>`: the start of SHA-256 over the variable's value exactly as set (a trailing slash counts), in composed (NFC) form. The widget tries that name first, then the plain one (`ClaudeKeychain.serviceNames`). It moves on when an item is missing or holds no token, and stops on a refusal or failure so macOS doesn't prompt twice. Confirmed on the Intel Mac with Claude Code 2.1.337, without any login: adding a dummy MCP server with a made-up client secret under a test folder creates the item. Note the app only sees `CLAUDE_CONFIG_DIR` if it's in its environment; an app opened from Finder doesn't get variables set in a shell profile.

## Reliance on an undocumented endpoint
`GET https://api.anthropic.com/api/oauth/usage` with `Authorization: Bearer <Claude Code token>` and `anthropic-beta: oauth-2025-04-20`. It's what Claude Code's `/usage` shows, and the Windows app has used it since v1. It **isn't a public API** and could change or disappear. Defences, shared with Windows:
- Each window is read only if it's an object with a numeric `utilization` (a JSON `true` isn't a number); unknown keys are skipped.
- A response with no known window is "Unexpected response", shown as stale with the last values, **never as 0%**. The log lists the keys it saw.
- 401 → re-read the sign-in once, then "Sign-in expired". The rejected token isn't sent again until Claude Code replaces it, 30 minutes pass, or you press Refresh. 403 → "Access denied" (could be a network block). 429 → back off 120 → 240 → 480 → 900 s; manual refreshes are ignored meanwhile. No connection → retry after 10 / 20 / 40 / 80 s.
- Polls every 2 minutes by default (configurable 1–10), never more often than every 20 s.

## Build, test and release
- **Tests:** `cd macos && swift test`. `ParityTests` checks the shared table; `ModelTests`, `HistoryTests`, `ActivityScannerTests`, `CredentialsTests` and `SettingsTests` port the Rust tests and add DST, partial-line, missing-folder, token-redaction and BOM checks.
- **App bundle:** `bash macos/scripts/build_app.sh <version>` → `macos/build/Claudial.app` (universal, ad-hoc signed; executable `Contents/MacOS/Claudial`; bundle identifier unchanged; icons drawn by `scripts/make_icon.swift`: `AppIcon.icns` = Dark Glass for Finder, plus `AppIcon-Dark.icns` / `AppIcon-Light.icns` for the "App icon" setting, which sets `NSApplication.applicationIconImage` and never touches the bundle). Not yet built or tested on a Mac after the Claudial rename (2026-12-06).
- **DMG:** `bash macos/scripts/make_dmg.sh <version>` → `macos/build/Claudial-v<version>-macOS-universal.dmg` + `.sha256`.
- **CI** (`.github/workflows/macos.yml`, `macos-15` runner): tests, build, smoke test (`--version` on both architectures, `--diagnose` with no sign-in must exit 2), DMG, a name and checksum check, artifact upload. The app's version and the DMG name come from the tag; a tag that isn't `vX.Y.Z` fails the build. **Pushing a tag `vX.Y.Z`** also attaches the DMG to a **draft** release for that tag; nothing is public until someone presses Publish on GitHub. CI also mounts the DMG and checks its contents, the ad-hoc signature, and that there is no Developer ID claim. No secrets or certificates are used.
- **Windows CI** (`.github/workflows/windows.yml`): `cargo test`, release build, and on a tag attaches `Claudial-vX.Y.Z-windows-x64.exe` (`ClaudeUsageWidget-…` up to v1.0.0). It's new: there was no Windows CI before, and the local build and `--install` flow are unchanged.
- **CI permissions:** both workflows run their build with a read-only token. A separate `release` job, which runs only on `v*` tags, gets `contents: write`. The macOS and Windows release jobs share a concurrency group, so they can't create two drafts for one tag. Third-party actions in `windows.yml` are pinned to commits. CI also checks that both slices exist and target macOS 14.0 (`minos`), and that the bundle has no executable code besides the one binary.
- A signed/notarized build, if ever wanted, should be a separate optional workflow; this one must keep working without secrets.

Code layout:
```
macos/
  Package.swift
  Sources/UsageCore/          pure logic (Foundation only), unit-tested
    Time.swift                parseISO, formatISO, resetKey
    Format.swift              Fmt.* (durations, %, ETA, clock times)
    Limits.swift              UsageWindow, LimitsSnapshot, UsageAPI (parse, statuses, backoff)
    Credentials.swift         OAuthCredentials (parse, expiry, redacted description)
    History.swift             history.jsonl, series, ETA, last week's peak
    Model.swift               freshness, verdicts, buildModel, buildTimeline
    ActivityScanner.swift     Claude Code transcripts
    Settings.swift            Paths, AppSettings
    SignIn.swift, LoginItem.swift, UsageEndpoint.swift, KeychainNames.swift, ActivityLabels.swift, …
  Sources/ClaudeUsageWidget/  the app
    App/ClaudeUsageApp.swift  entry (--version, --diagnose, --demo), MenuBarExtra, menu bar label
    Services/                 UsageStore (poll loop), UsageClient (URLSession), CredentialReader, Log
    Views/                    Card*.swift (the card and its settings), MenuBarIcon, Theme
    Platform/                 Diagnostics, Snapshot, CardWindow, LoginItem
  Tests/UsageCoreTests/
  Resources/                  Info.plist template, DMG install note
  scripts/                    build_app.sh, make_dmg.sh, make_icon.swift
shared/fixtures/parity_cases.json
.github/RELEASE_NOTES.md       draft release text (both workflows)
```

## Change history
- **2026-12-05, v1.0 Phase 5 (Mac):** the default theme is Auto; **Launch at login** in settings; the DMG's `.sha256` names the bare file; the release job drops the dead `macos-port` branch, rejects tags that aren't `vX.Y.Z` and checks the DMG name and checksum; test switches `CUW_DEMO_NO_CHIP`, `CUW_SCREEN_HEIGHT`, `CUW_WINDOW_BACKDROP`; screenshots in `docs/images/macos/`. Fixed on the way: offline retries start at 10 s again, and the stale footer no longer cuts off the reason. Checked: 59 tests; a local `1.0.0` build and DMG, with the checksum verified from a copied pair. The release job itself has never run.
- **2026-12-05, Esc closes the card (Mac):** also from settings. Checked by the owner on the real popover with a local build; 69 tests.
- **2026-12-05, activity scanner tests (Mac):** `ScannerRobustnessTests.swift` covers files truncated, replaced or written during a scan, many projects, time zones, daylight saving and a known four-week dataset. Fixed: a file replaced under the same name is read from the start; where the clocks skip midnight, earlier days no longer start at 1 AM.
- **2026-12-04, usage labels (v1.0 Phase 4):** the activity section is headed "Claude Code on this Mac" with "Local estimate · claude.ai and other devices not included" under it (the card is 16.6 pt taller), and the tiles' tooltip says these are not Anthropic's figures while the limits cover the whole account. The words are in `UsageCore/ActivityLabels.swift` and match `rust/src/ui/card_extra.rs`. Checked: `ActivityLabelsTests` and `--snapshot` in light and dark. Not checked in the real menu bar popover.

## Roadmap
Done: the data layer, the menu bar app and details card, sign-in and first-run screens, usage labels, hardening, launch at login.

Before v1.0: finish the checks in [V1_AUDIT.md](V1_AUDIT.md), review the release job on a real tag, then tag.

After v1.0, if wanted: alerts via `UserNotifications` (port `alerts.rs`), a floating pill (`NSPanel`, opt-in), testing on physical Apple Silicon and macOS 14, and a signed and notarized build.
