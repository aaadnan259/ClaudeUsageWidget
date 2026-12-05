# v1.0 readiness audit: Phase 1 (2026-12-04)

Scope: the Windows Rust app (`rust/`), the macOS app (`macos/`), CI and the docs, at `main` = `b3b7cc9`. Local branch `docs-testing-main` (`18a37e4`, one docs commit, not pushed) is preserved.
No code was changed in this phase.

Status key:
- **IMPLEMENTED**: already correct.
- **NEEDS FIX**: a code or doc change is needed.
- **NEEDS TESTING**: needs proof on real hardware or a real account.
- **BLOCKED**: needs the owner.
- **DEFERRED**: after v1.0.
- **N/A**: not applicable.

## Findings

| # | Area | Finding | Status | Priority |
|---|---|---|---|---|
| S1 | Security | `CUW_USAGE_URL` (Rust and Swift) and `CUW_TOKEN_URL` (Rust) are honoured by release builds. They take any URL and any scheme, so the OAuth token would go wherever the variable points. Some mitigation: whoever can set the user's environment can usually read `~/.claude` too. | FIXED on both (`v1-hardening`) | P0 |
| S2 | Security | Swift `URLSession` follows redirects. It drops `Authorization` only for cross-host redirects, and an HTTPS→HTTP same-host redirect is still possible. Rust curl runs without `-L`, so it never follows redirects. | FIXED (Mac: redirect-refusing delegate) | P0 |
| S3 | Security | Secrets are passed over stdin or a pipe and never on the command line or in the log. Checked: curl `-H @-` and `--data-binary @-`; the `security` output goes to a pipe; log lines carry only status, keys or codes. | IMPLEMENTED | n/a |
| S4 | Security | Windows refresh writes `~/.claude/.credentials.json` through a tmp file plus rename. It re-reads the file first and prefers a token Claude Code already renewed. Claude Code could still write between the re-read and the rename (a window of milliseconds). The file inherits the profile ACL, which is user-only. | IMPLEMENTED (with a small race) | P2 |
| S5 | Security | The Mac app only reads from the Keychain (`/usr/bin/security`, 120 s watchdog, deny respected for 30 min). It never writes credentials. | IMPLEMENTED | n/a |
| S6 | Security | With `CLAUDE_CONFIG_DIR` set, Claude Code stores its Keychain item under a service name with a hash suffix. The Mac app looks only for `Claude Code-credentials`, so it reports "no sign-in" (the file fallback does honour `CLAUDE_CONFIG_DIR`). | FIXED (name rule confirmed on the Mac); NEEDS TESTING with a real custom-folder sign-in. Windows now honours `CLAUDE_CONFIG_DIR` too. | P1 |
| S7 | CI | `actions/checkout@v5`, `upload-artifact@v5` and `download-artifact@v5` weren't pinned by SHA. The Rust actions are pinned. Permissions are least-privilege. | FIXED (`v1-hardening`) | P1 |
| S8 | CI | No Dependabot or CodeQL. Enabling them is a repository setting. | BLOCKED (owner) | P2 |
| S9 | Distribution | The Mac DMG is ad-hoc signed and not notarized, so Gatekeeper needs "Open Anyway". The Windows exe is unsigned, so SmartScreen warns. Fixing either needs a paid certificate or Apple Developer account. | BLOCKED (owner) | P2 |
| D1 | Docs | The README says requests go "only to `api.anthropic.com`". Windows also POSTs to `console.anthropic.com` and `platform.claude.com` to renew the sign-in. | FIXED (`v1-hardening`) | P0 |
| D2 | Docs | There's no LICENSE file. | BLOCKED (owner chooses) | P1 |
| D3 | Docs | Screenshots are in `docs/images/` and are Windows-only. There are none from the Mac, and the requested `windows/` and `macos/` subfolders don't exist. | NEEDS FIX (Mac shots need the Mac) | P2 |
| D4 | Docs | `docs/MACOS_TESTING.md` already points at `main` builds, but only in local commit `18a37e4`. | NEEDS FIX (push) | P1 |
| A1 | API | A response with no known windows is an error: it keeps the last values and marks them stale, never 0%, on both platforms. | IMPLEMENTED | n/a |
| A2 | API | `utilization` isn't clamped when parsed. But JSON can't carry NaN or infinity (both parsers reject them), and every ring, bar and progress drawing already clamps to 0–100. A value over 100 is shown as sent, which is honest. | N/A (no change) | n/a |
| A3 | Activity | The dedup key is `(message.id ?? "", requestId ?? "")`. Lines missing both IDs all collapse into one event, so activity is undercounted. Real Claude Code assistant lines carry both, so this is an edge case. Same on both platforms. | FIXED on both | P1 |
| A4 | Activity / UX | Account plan % (every device, including claude.ai) and this device's Claude Code activity are different things. The README says so; the card labels should say so too. | NEEDS TESTING (review labels) | P2 |
| O1 | Onboarding | First-run states: no Claude Code, not signed in, Keychain denied, expired, offline. Messages exist on both platforms, but there's no guided first-run screen. | NEEDS FIX (design in Phase 3) | P1 |
| T1 | Tests | Rust `cargo test`: 40 passed, 1 ignored (run today on Windows). | IMPLEMENTED | n/a |
| T2 | Tests | macOS CI passed at `b3b7cc9` (`swift test` and the DMG build). | IMPLEMENTED | n/a |
| T3 | Tests | Windows CI hasn't run since `c293676`: it triggers only on `rust/**`, `assets/**`, `shared/**` and the workflow file, and nothing there has changed since. | NEEDS TESTING (runs on the next Rust change) | P2 |
| T4 | Tests | No regression tests for S1, S2 or A3. | NEEDS FIX (with the fixes) | P0/P1 |

## Prioritized plan

**Phase 2: security and correctness**
- P0, both platforms:
  - Accept test URL overrides only for loopback HTTP(S): `127.0.0.1`, `localhost` and `::1`. Anything else is ignored and logged without its value.
  - Add Rust unit tests. The local mock-network test keeps working against release builds.
- P0, Mac: add a `URLSessionTaskDelegate` that refuses every redirect, plus a unit test for the URL validator.
- P0: correct the README endpoint list (D1).
- P1, both platforms: fall back to a per-line key (file + byte offset) when both IDs are empty. Add tests on both sides and a parity fixture case.
- P1: pin the three `actions/*` steps by full commit SHA, keeping a `# v5` comment.
- P2: clamp `utilization` to 0–100 and drop non-finite values, with tests on both platforms.

**Phase 3: first run (S6, O1)**
- Mac: add the hashed Keychain service name for `CLAUDE_CONFIG_DIR`. This needs the Mac to confirm Claude Code's exact hash rule.
- A short first-run checklist in the card when no sign-in is found: "Install Claude Code → run `claude` → /login". It never asks for tokens.

**Phase 4 and later:**
- Labels (A4).
- Mac screenshots.
- Docs: a security model section in `ARCHITECTURE.md` and `MACOS.md`.
- Final test pass and readiness report.

Owner items: license, Dependabot/CodeQL, signing certificates, pushes and PRs.
