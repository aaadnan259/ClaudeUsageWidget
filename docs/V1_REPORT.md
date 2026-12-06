# v1.0 readiness report (Phase 6)

> **v1.0.0 released 2026-12-06** (published 05:31 UTC): https://github.com/aaadnan259/ClaudeUsageWidget/releases/tag/v1.0.0, tag `v1.0.0` on `main` `60a21d0`, built by release runs 47612495665 (Windows) and 47612495670 (macOS). Four files: `ClaudeUsageWidget-v1.0.0-windows-x64.exe` (file version 1.0.0), `ClaudeUsageWidget-v1.0.0-macOS-universal.dmg` and a `.sha256` for each; the draft's files were downloaded and both checksums verify, and the release text equals `.github/RELEASE_NOTES.md`. Not a pre-release; marked latest. Neither published build has been installed yet.

Written 2026-12-05 from `main` at `52104a3`. Every claim here comes from [`V1_AUDIT.md`](V1_AUDIT.md), which has the evidence (test names, CI runs, dated checks with the machine named). Where the two disagree, `V1_AUDIT.md` wins.

## A. Executive summary

- **Verdict: not ready to tag v1.0 yet. The code is ready; the release isn't.** The remaining work is a release dry run and a few owner decisions; no known bug blocks it.
- **Both apps are feature-complete for v1.0.** Windows: the Rust app (Direct2D, Win32). Mac: the Swift menu bar app. Since the baseline (`cf957bd`, 2026-12-04), 26 pull requests (#6–#31) added:
  - first-run screens and quick sign-in pickup;
  - clear labels separating the account's plan % from this computer's Claude Code activity;
  - activity-scanner fixes from new robustness tests;
  - start at login on both platforms;
  - release checksums and version guards;
  - a README that gives Windows and the Mac equal weight.
- **Security findings are closed** except one accepted P2: a millisecond race when Windows renews the sign-in (S4). Signing is deliberately deferred (S9).
- **Real-world checks:** most were done on the owner's Windows PC and an Intel Mac with a real account. They covered scaling, the taskbar, network loss, sleep/wake, start at login, Keychain denial, light/dark, a DMG install and performance.
  - Two Windows bugs found this way were fixed: a `curl.exe` left running after Quit (#25), and the pill resizing 6–45 s late after a scale change (#30).
- **Biggest process finding:** commands run from the Claude desktop app on Windows see a private copy of the registry and `%APPDATA%`, because the app is packaged (MSIX). Installs done from a Claude session never reached Windows, and Windows kept starting the old Python app until the owner installed from their own terminal. Now documented (ARCHITECTURE gotcha 29, CLAUDE.md), and the affected evidence was corrected.
- **To reach v1.0:**
  - run the release workflow once on a test tag (it has never run);
  - bump the version to 1.0.0;
  - decide the product-evaluation items (§2-H);
  - accept or schedule the untested items in J.

## B. Finding matrix

From the Phase 1 audit (V1_AUDIT §1).

| # | Finding | Status |
|---|---|---|
| S1 | Test URL overrides accepted any URL, so the token could go anywhere | Done: loopback only on both, same 23 test cases |
| S2 | The Mac followed redirects | Done: redirects refused, tested; Windows curl `-q --proto =https,http`, never `-L` |
| S3 | Secrets on a command line or in the log | Done (already correct): stdin/pipe only |
| S4 | Windows sign-in renewal can race Claude Code's own write (milliseconds) | **Open, P2, accepted:** re-reads the file first and prefers a token Claude Code already renewed |
| S5 | The Mac writing the Keychain | Done (already correct): read only |
| S6 | `CLAUDE_CONFIG_DIR` | Done in code; **not tested** with a real sign-in in a custom folder on either platform |
| S7 | Actions not pinned | Done: pinned by commit SHA |
| S8 | Dependabot / CodeQL | Dependabot done; CodeQL deferred |
| S9 | Signing / notarization | **Deferred** (owner, 2026-12-04); README covers SmartScreen and Gatekeeper |
| D1–D4 | README hosts, LICENSE, screenshot folders, stale test doc | Done (MIT; `docs/images/windows/` and `macos/`) |
| A1–A4 | Unrecognised responses, clamping, id-less activity lines, account vs device | Done or N/A; A4 = the labels in Phase 4 |
| O1 | Guided first run | Done in code on both, tested on real machines; **not yet** by a non-technical user |
| T1–T4 | Tests and CI | Done: Rust 58 passed, Swift 69 passed, CI green on both for the latest `main` commits |

**Found and fixed during Phases 3–5:**

| Where | Bug | Fixed in |
|---|---|---|
| Windows | A refused renewal showed "HTTP 400" instead of "Sign-in expired"; a rejected sign-in was retried | #6, #13 |
| Both | Activity scanner: a replaced or recreated log file read from the old position (lost or missed lines) | Mac #20, Windows #23 |
| Both | Heatmap days wrong on daylight-saving days in zones that skip midnight | Mac #20, Windows #23 |
| Windows | Quitting during a request left `curl.exe` running up to 20 s | #25 |
| Windows | The pill kept its old size 6–45 s after a display-scale change | #30 |
| Both (docs) | Troubleshooting listed a label neither app shows; Windows uninstall failed without quitting first; the install message pointed downloaders at Install.bat | #25, #26 |
| Mac (release) | The DMG's `.sha256` held a build path, so a downloaded pair failed to verify; "Open Anyway" said once only | #17 |
| Windows (release) | No `.sha256`; a `v1.0.0` tag would have shipped an exe saying 0.1.0 (now a guard fails the build) | #16 |

## C. Files changed

`cf957bd..52104a3`: 81 files, +2,770 / −325, about a third of it screenshots.

- **Windows app (`rust/src/`):**
  - `app.rs`: first-run screens, the held sign-in, the scale fix, end in-flight requests on quit.
  - `data/fetch.rs`: `end_in_flight`, the held sign-in.
  - `data/logs.rs`: file IDs, `day_start`.
  - `data/logs_robustness.rs`: new, the scanner tests.
  - `model.rs`, `ui/card.rs`, `ui/card_extra.rs`, `ui/pill.rs`, `ui/gfx.rs`: screens and labels.
  - `winutil.rs`: monitor DPI.
  - `install.rs`: message.
- **Windows scripts (`rust/scripts/`):** `first_run_test.py`, `expired_signin_test.py`, `readme_screenshots.py`.
- **Mac app (`macos/Sources/`):**
  - `UsageCore`: `SignIn`, `ActivityLabels`, `ActivityScanner`, `LoginItem`, `Limits`, `Model`, `Settings`.
  - The app: `ClaudeUsageApp`, `CredentialReader`, `UsageStore`, the card views, `LoginItem`, `EscToClose`, `Snapshot`, `Diagnostics`, `CardWindow`.
  - `macos/scripts/make_dmg.sh` (checksum file) and `macos/Resources/INSTALL.txt` (the "Open Anyway" wording).
  - Tests in `macos/Tests/UsageCoreTests/`.
- **CI and release:** `.github/workflows/windows.yml` and `macos.yml` (checksums, version guards, dead triggers removed), `.github/RELEASE_NOTES.md`, `.github/dependabot.yml`.
- **Docs:**
  - `README.md` (rewritten for both platforms), `LICENSE`;
  - `docs/ARCHITECTURE.md` (gotchas 26–30 and change history), `docs/MACOS.md`, `docs/V1_AUDIT.md`, this report;
  - `CLAUDE.md`;
  - the screenshots in `docs/images/windows/` and `docs/images/macos/`.

## D. Security

- **Credentials:**
  - Neither app asks for a password or token, and a unit test checks the wording.
  - Windows reads `~/.claude/.credentials.json` and renews the sign-in when Claude Code's token expires. The Mac only reads (Keychain item, then the file) and never renews.
  - Secrets go through stdin or a pipe, never on a command line. Log lines carry status codes, never values.
- **Network:**
  - Requests go only to the hosts the README lists.
  - Test overrides work on loopback addresses only.
  - No redirects are followed; Windows curl ignores `.curlrc`.
- **Supply chain:**
  - Actions are pinned by SHA, and Dependabot is configured.
  - Release jobs are draft-only, with `contents: write` only in that job.
  - Downloads come with `.sha256` files, and the README shows how to check them.
- **Open:**
  - S4, the renewal race (P2, accepted).
  - Unsigned builds (S9, deferred).
  - Dependabot security alerts, a repository setting the owner can switch on.
  - CodeQL, deferred.
- **Never done:** browser cookies, Claude desktop secrets, bypassing Anthropic sign-in.

## E. Onboarding

- **Distinct first-run screens on both platforms:** not set up, not signed in, sign-in expired, offline or error; the Mac adds Keychain denied. Each has **Check again** and **Setup guide**.
- **New sign-ins are noticed** within seconds without a restart (Windows 3.3 s in the test; Mac 2–11 s from the file, 4 s from the Keychain on a real account).
- **A rejected sign-in is held:** nothing is sent until the credentials change, the user asks, or 30 minutes pass.
- **The README** has a plain-language setup for both platforms. It says the Claude desktop app's sign-in isn't enough and Claude Code is needed.
- **Not yet:** a first run by a non-technical person, on either platform.

## F. Testing

- **Automated:**
  - Rust `cargo test` 58 passed. On the release build, `mock_network_test.py` 12/12, `first_run_test.py` 6/6, `expired_signin_test.py` 8/8.
  - Swift `swift test` 69 passed.
  - A shared parity table checks formatting and honesty rules on both.
  - CI is green on both for the latest `main` commits.
- **Windows, the owner's PC with a real account:**
  - performance (idle 0.47–1.66% of one core, card open 3.56%, start 0.2–0.4 s);
  - polling (120 s, never under 20 s within a run);
  - display scaling 100–200%;
  - the auto-hiding taskbar;
  - Wi-Fi off 7¾ min and recovery;
  - a short sleep;
  - Quit, four ways;
  - start with Windows, and the settings switch;
  - upgrade from older builds.
- **Mac, an Intel Mac with a real account:**
  - performance (idle 0.05%, card open 0.28%);
  - polling;
  - Keychain denied and recovered;
  - light and dark;
  - heatmap paging;
  - sleep/wake;
  - Wi-Fi off and recovery;
  - expired sign-in recovery;
  - a DMG install from a new user account;
  - Launch at login.
- **Not tested:**
  - a clean Windows PC;
  - multiple monitors;
  - a real-account sign-in expiry on Windows;
  - an overnight sleep on either platform;
  - launching from the Windows shortcuts;
  - `--uninstall` removing the real Run key;
  - a browser download through SmartScreen;
  - Apple Silicon;
  - macOS 14;
  - a custom `CLAUDE_CONFIG_DIR`;
  - a Keychain prompt answered "Allow" once.

## G. Docs

- **README:** both platforms side by side, with real screenshots from demo data. It covers install (download with checksum, or build), first run, what the numbers mean, settings, troubleshooting and uninstall.
- **Release:** `.github/RELEASE_NOTES.md` for both platforms, including SmartScreen and Gatekeeper first-launch steps and checksum commands.
- **Developer:** `ARCHITECTURE.md` (Windows and shared), `MACOS.md`, `rust/PLAN.md`, `CLAUDE.md`. New gotchas cover:
  - the held sign-in;
  - `day_start`;
  - no curl after quit;
  - installing from a Claude session;
  - sizing from the monitor's DPI.
- **Not checked:** the README's Mac steps end to end (the Mac session's), the SmartScreen prompt, a browser download on Windows.

## H. Deferred work

- **Owner decisions already taken:**
  - signing and notarization (S9);
  - CodeQL (S8);
  - Mac notifications (§2-C).
- **Known, small, not fixed for v1.0:**
  - **Scanner cost grows with the number of responses.** Both apps recompute the card's figures from every response in the last 29 days. Fine at real sizes (Windows 0.98 s first scan of 327 MB). On a made-up 1.1 GB set: Windows 12 s CPU in the first minute and 144 MB; the Mac (Intel, a different generator) 27–29 s of CPU for the first scan, then about 7% of one core while the card is open, 161–179 MB.
  - **The pill at 200% only:** its bottom sits 6 px over the taskbar area. The saved spot is kept inside the screen, not the work area.
  - **S4,** the renewal race.
- **Product ideas** (§2-H), not evaluated yet: multiple accounts, per-model usage, Mac notifications, 30-day history, WidgetKit, API spend, Codex, a terminal statusline.

## I. Owner decisions

| Decision | Status | Needed for v1.0? |
|---|---|---|
| License | MIT (2026-12-04) | done |
| Signing / notarization | deferred until wider sharing | no |
| CodeQL | deferred | no |
| Dependabot security alerts | a repository setting, off | no (recommended) |
| Mac notifications | deferred past v1.0 (2026-12-05) | no |
| Version 1.0.0 in `rust/Cargo.toml` | done 2026-12-06 (the exe's file version reads 1.0.0) | done |
| A test tag to run the release workflow once (draft release, deleted afterwards) | done 2026-12-06: `v0.1.0`, both jobs passed, draft checked and deleted | done |
| §2-H product evaluation: what's in v1.0, what's deferred | decided 2026-12-06: ship as is, all ideas deferred | done |
| Untested items in F: accept for v1.0, or test first | accepted as known risks, Windows and Mac (2026-12-06) | done |
| The release tag | `v1.0.0` tagged and published 2026-12-06 | done |

## J. Readiness

**Update 2026-12-06: steps 1, 3 and 4 are done** (see V1_AUDIT §2-G, §2-H and §3). The release workflow passed a test-tag run (`v0.1.0`, draft checked and deleted), all §2-H ideas are deferred, and the untested items are accepted as known risks. Step 2 is done too: `rust/Cargo.toml` says 1.0.0. **Nothing blocks the `v1.0.0` tag; tagging and publishing are the owner's.** A first run by a non-technical person is still recommended, but not blocking.

**As written on 2026-12-05: NOT READY to tag. Ready for a release candidate once the steps below are done.**

**Blocking:**
1. Run both release jobs once on a test tag. They've never run. Check the draft's files and checksums, then delete the tag and draft.
2. Bump `rust/Cargo.toml` to `1.0.0`. The Mac takes its version from the tag.
3. Decide §2-H.
4. Decide which untested items (F) are acceptable for v1.0. Recommended before the tag:
   - a first run by a non-technical person, on at least one platform;
   - a real-account sign-in expiry on Windows. Let it happen naturally; never force a renewal against the real endpoint.

**Accepted risks if the owner agrees:**
- unsigned builds;
- S4;
- the untested hardware and setups (a clean Windows PC, multiple monitors, Apple Silicon, macOS 14, a custom `CLAUDE_CONFIG_DIR`);
- the scanner cost at very large log sizes;
- the 6 px overlap at 200%.

**Then:** tag `v1.0.0`, check the draft release, publish (owner).
