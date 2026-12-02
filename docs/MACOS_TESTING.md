# macOS test checklist (Intel Mac)

A physical check of the build CI produces. Nothing here needs Xcode, a paid Apple account, signing or notarization.
Work through it top to bottom and fill in the [results template](#results-template) at the end.

**Never paste or send:** the output of any `security … -w` command, the contents of `~/.claude/.credentials.json`, or anything copied from Keychain Access. None of the commands below print a token.

## 0. Before you start
In **Terminal** (Applications → Utilities):
```
sw_vers
uname -m
```
- `ProductVersion` must be **14.0 or later**. The app won't open on macOS 13 or older: stop and tell me.
- `uname -m` should print `x86_64` (Intel).

Claude Code must be installed and signed in on this Mac. Check with `claude` in Terminal; if it asks you to log in, run `/login` and finish that first, then type `/exit`. Being signed in to the Claude desktop app's Code tab isn't enough: the first test Mac still needed `claude` → `/login` in Terminal.

## 1. Download the DMG (no release needed)
The DMG is a **GitHub Actions artifact** from the `macos-port` branch. You must be signed in to GitHub.
1. On the Mac, in **Safari or Chrome** (not `curl` or `gh`: a browser download gets macOS's quarantine flag, which is what makes the Gatekeeper test real), open the latest successful **macOS** run on `macos-port`:
   https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/macos.yml?query=branch%3Amacos-port
2. Open the newest green run, scroll to **Artifacts**, click **ClaudeUsageWidget-macOS-0.0.0** (about 1.4 MB, a `.zip`).
3. Safari unzips it automatically; with Chrome, double-click the zip in Downloads. You get `ClaudeUsageWidget-v0.0.0-macOS-universal.dmg` (+ a `.sha256` file).
4. Optional checksum check (should match the `.sha256` file):
   ```
   cd ~/Downloads && shasum -a 256 ClaudeUsageWidget-v0.0.0-macOS-universal.dmg && cat ClaudeUsageWidget-v0.0.0-macOS-universal.dmg.sha256
   ```

The version shows as **0.0.0**: branch builds aren't numbered. That's expected.

## 2. Install
1. Double-click the DMG. A window shows **ClaudeUsageWidget**, an **Applications** shortcut and **How to install.txt**.
2. Drag **ClaudeUsageWidget** onto **Applications**. Eject the DMG.
3. Check what you installed (read-only commands, nothing is changed):
   ```
   APP=/Applications/ClaudeUsageWidget.app
   file "$APP/Contents/MacOS/ClaudeUsageWidget"
   codesign -dv "$APP" 2>&1 | grep -E "Signature|flags"
   spctl --assess -vv "$APP"; echo "spctl exit: $?"
   xattr -l "$APP" | grep -i quarantine
   ```
   **Expected:** `file` says *universal binary with 2 architectures* (x86_64 and arm64); `Signature=adhoc`; `spctl` says **rejected** (a non-zero exit), because the app isn't notarized. That's correct for this build. `xattr` shows a `com.apple.quarantine` line.

## 3. Gatekeeper and Open Anyway
1. In Finder → Applications, **double-click** ClaudeUsageWidget.
2. **Expected:** a warning that macOS can't verify the app is free of malware / can't check it. **Take a screenshot.** Click **Done** (or **OK**). Do **not** click Move to Trash.
   - **Problem:** a message saying the app **"is damaged and can't be opened"**. Screenshot it and stop: that's a packaging bug for me to fix.
3. Open **System Settings → Privacy & Security**, scroll to **Security**. **Expected:** a line about ClaudeUsageWidget with **Open Anyway**. Screenshot, click it, confirm with your password, then **Open**.
   - On macOS 14 you can instead Control-click the app → **Open** → **Open**.
4. **Expected:** no Dock icon; a small ring appears in the **menu bar** (top right), followed by a % after a few seconds.

Don't use `xattr -d`, `spctl --master-disable` or any other way around Gatekeeper: the point is to test the normal path.

## 4. Claude Code sign-in (Keychain)
First, see whether Claude Code's Keychain item exists (prints attributes only, never the secret):
```
security find-generic-password -s "Claude Code-credentials" >/dev/null 2>&1; echo "item exit: $?"
ls -la ~/.claude/.credentials.json 2>/dev/null || echo "no credentials file"
```
`item exit: 0` = the Keychain item exists; `44` = it doesn't. Note which.

Then run the widget's own check (sends **one** request to the usage endpoint):
```
/Applications/ClaudeUsageWidget.app/Contents/MacOS/ClaudeUsageWidget --diagnose; echo "diagnose exit: $?"
```
**If macOS shows a Keychain dialog** ("security wants to use your confidential information stored in 'Claude Code-credentials'"): screenshot it and click **Deny** the first time (that's test 5 below), then run the command again and click **Always Allow**.

**Success** looks like this (exit 0):
```
1. Sign-in
   Found in: macOS Keychain
   Plan: Pro
   Refresh token present: yes (the widget never uses it)
   Access token valid for another 6h 12m
2. Usage endpoint (https://api.anthropic.com/api/oauth/usage, one request)
   Session   18.0%  resets 4:00 PM (in 1h 48m)
   Weekly    22.0%  resets Tue 9:00 AM (in 3d 2h)
OK: the widget can read your usage.
```
Compare the two % with Claude Code's `/usage` (or claude.ai → Settings → Usage): they should match.

**Failure** exit codes and what they mean:
| Exit | Output says | Meaning |
|---|---|---|
| 2 | `Not found …` | No Keychain item and no credentials file (or the item has no token) |
| 3 | `Access token EXPIRED … ago` | Run `claude` once (it renews), then retry |
| 4 | `Answered, but with no known usage windows` | The API's response format changed |
| 5 | `HTTP 401 / 403 / 429 …` | Token rejected / access blocked / rate-limited |
| 6 | `Connection failed` | Network |

## 5. Keychain permission denial
Only if a Keychain dialog appeared in step 4: after clicking **Deny**, copy the `--diagnose` output. **Expected:** `Not found. Keychain access was denied`.
If it instead says `Keychain read failed (status N)`, send me **N**: it tells me which code macOS uses for "Deny".

Optional, to test it even if no dialog appeared (temporarily locks your login keychain; other apps may ask for your password until you unlock it):
```
security lock-keychain ~/Library/Keychains/login.keychain-db
security find-generic-password -s "Claude Code-credentials" -w >/dev/null; echo "cancel exit: $?"
```
A password dialog appears: click **Cancel**, and note the `cancel exit` number (the `>/dev/null` keeps the secret off the screen). Then unlock again:
```
security unlock-keychain ~/Library/Keychains/login.keychain-db
```

## 6. Menu bar appearance
1. Screenshot the menu bar item (⇧⌘4, drag around it) in **Light** and **Dark** mode (System Settings → Appearance).
   **Expected:** a ring that's filled to the session %, then the % in normal menu bar text. Legible in both.
2. Warning, critical and stale looks, with fake numbers. First **quit the real widget** (popover → ⋯ → Quit), then run each of these, screenshot, and press **Ctrl-C** in Terminal to stop it:
   ```
   APPBIN=/Applications/ClaudeUsageWidget.app/Contents/MacOS/ClaudeUsageWidget
   CUW_DEMO_SCENARIO=warn "$APPBIN" --demo        # 80%: amber arc
   CUW_DEMO_SCENARIO=crit "$APPBIN" --demo        # 93%: red arc
   CUW_DEMO_OFFLINE=1 "$APPBIN" --demo            # after 25 s: grey ring + amber dot
   ```
   Demo mode writes no settings or history.

## 7. Popover and Settings
Reopen the real app from Applications. Click the menu bar item.
1. **Popover:** two rings (Session, Weekly) with %, reset times, a forecast line, and a footer with a green dot and "Updated …". Screenshot it.
2. **Theme:** ⚙ → Theme → try **Dark**, **Light**, **Match System**, with the Mac in Light mode. Screenshot the popover for each. **Watch for:** Dark theme on a light Mac making text hard to read (dark text on dark, or light on light).
3. **Settings window:** does it come to the **front** when you click ⚙? (Note yes/no.)
4. Turn on **Show weekly % next to the session %**: the menu bar shows e.g. `18% · 22%`.
5. Set **Refresh every** to 5 minutes. Quit (⋯ → Quit) and reopen: the setting should stick. Check the file:
   ```
   cat ~/Library/Application\ Support/ClaudeUsageWidget/config.json
   ```
   Set it back to 2 minutes afterwards.
6. **Quit:** ⋯ → Quit. Then `pgrep -x ClaudeUsageWidget || echo "not running"` should print `not running`.
7. **VoiceOver (optional):** ⌘F5, open the popover, move through it with VO-→. The rings read as "Session: 18% used. Resets in …" and the buttons as "Refresh now", "Settings", "More".

## 8. Manual refresh
Open the popover, click **↻**. **Expected:** the icon spins briefly and the footer shows **Updated just now**. Clicking again within 20 s doesn't send another request (by design). Check it in the log:
```
grep -E "refresh" ~/Library/Application\ Support/ClaudeUsageWidget/widget.log | tail -6
```
Each click logs `refresh requested`. A click within 20 s of the last request logs `early refresh deferred Ns`; a click while a request is already out is answered by that request. **Expected:** one `early refresh: request sent` per burst of clicks, never two within 20 s.

## 9. Sleep and wake
1. Note the footer time, then **Apple menu → Sleep**. Wait at least **3 minutes**, then wake the Mac.
2. Open the popover within a minute of waking. **Expected:** within about 20–30 s it shows **Updated just now**, without clicking anything.
3. Check the log:
   ```
   grep -E "resumed|wake" ~/Library/Application\ Support/ClaudeUsageWidget/widget.log | tail -5
   ```
   **Expected:** a `wake notification` and/or `resumed after …s` line at the wake time.

## 10. Offline
1. Turn **Wi-Fi off**. Open the popover and click ↻ (or wait up to 2 minutes).
   **Expected:** the menu bar ring turns **grey with an amber dot**; the popover's rings dim, the forecast says **Forecast paused…**, and the footer says **Last updated … / Offline** in amber. Screenshot.
2. Turn Wi-Fi back **on** and don't click anything. **Expected:** back to normal within about 1–2 minutes (it retries after 10, 20, 40, 80 s).

## 11. Expired and rejected sign-in (safe: uses a fake file, your real sign-in is untouched)
Quit the real widget first. These use test-only switches: `CUW_CREDS_PATH` (a fake sign-in file; the Keychain is skipped) and `CUW_DATA_DIR` (a separate data folder).
```
mkdir -p /tmp/cuw-test
cp ~/Library/Application\ Support/ClaudeUsageWidget/history.jsonl /tmp/cuw-test/ 2>/dev/null
APPBIN=/Applications/ClaudeUsageWidget.app/Contents/MacOS/ClaudeUsageWidget

# a) expired token: no request is sent at all
echo '{"claudeAiOauth":{"accessToken":"fake-test-token","expiresAt":1000000000000,"subscriptionType":"pro"}}' > /tmp/cuw-test/expired.json
CUW_CREDS_PATH=/tmp/cuw-test/expired.json "$APPBIN" --diagnose; echo "exit: $?"     # expect exit 3, "EXPIRED"
CUW_CREDS_PATH=/tmp/cuw-test/expired.json CUW_DATA_DIR=/tmp/cuw-test "$APPBIN"     # Ctrl-C to stop
```
**Expected (a):** the last known numbers shown **grey with an amber dot**, and the popover footer says **Sign-in expired** in amber. If there was no history to copy: "No usage data yet / Sign-in expired. Open Claude Code (run `claude`) to renew it." Screenshot.
```
# b) a token the API rejects (sends one fake token to Anthropic, which answers 401)
echo '{"claudeAiOauth":{"accessToken":"fake-test-token","expiresAt":4102444800000,"subscriptionType":"pro"}}' > /tmp/cuw-test/rejected.json
CUW_CREDS_PATH=/tmp/cuw-test/rejected.json CUW_DATA_DIR=/tmp/cuw-test "$APPBIN"    # leave ~5 min, then Ctrl-C
grep "HTTP 401" /tmp/cuw-test/widget.log
```
**Expected (b):** "Sign-in expired"; and the log shows **one** `usage HTTP 401` line for those 5 minutes, not one every 2 minutes.
Clean up: `rm -rf /tmp/cuw-test`.

## 12. Resource use (optional)
With the real widget running and idle for a few minutes:
```
ps -o pid,%cpu,rss,command -p "$(pgrep -x ClaudeUsageWidget)"
```
**Expected:** `%CPU` near 0.0, `RSS` (KB) roughly 30,000–80,000.

## What to send back
1. **Text** (paste it into the chat, or save as one `.txt`):
   - output of step 0 (`sw_vers`, `uname -m`)
   - step 2's checks (`file`, `codesign`, `spctl`, `xattr`)
   - step 4: `item exit`, whether the credentials file exists, and the full `--diagnose` output
   - step 5: the deny result and/or `cancel exit` number
   - step 11: both `--diagnose`/grep outputs
   - step 12's `ps` line
   - the whole log: `cat ~/Library/Application\ Support/ClaudeUsageWidget/widget.log` (it never contains tokens)
   - if anything crashed: `ls ~/Library/Logs/DiagnosticReports | grep -i claudeusage`, and attach those files
2. **Screenshots:** the Gatekeeper warning, the Privacy & Security "Open Anyway" line, any Keychain dialog, the menu bar in Light and Dark, the warn/crit/stale demo looks, the popover in each theme, the Settings window, the offline state, the expired state.
3. **The results template** below, filled in.

## Results template
```
Mac model / macOS version:
 0 macOS 14+ and x86_64 ................. pass / fail
 1 artifact download .................... pass / fail
 2 install, universal, adhoc, rejected .. pass / fail
 3 Gatekeeper warning + Open Anyway ..... pass / fail   (exact dialog wording:            )
 4 --diagnose finds Keychain + usage .... pass / fail   (Keychain dialog shown? yes / no)
   % match Claude Code /usage? .......... yes / no
 5 deny handled ......................... pass / fail / not tested   (status N:    )
 6 menu bar light / dark / warn / crit / stale ... pass / fail
 7 popover, themes, settings front, persist, quit ... pass / fail
 8 manual refresh ....................... pass / fail
 9 sleep/wake refresh ................... pass / fail
10 offline + recovery ................... pass / fail
11 expired / rejected ................... pass / fail
12 CPU / memory .......................... %CPU:      RSS:
Other notes:
```
