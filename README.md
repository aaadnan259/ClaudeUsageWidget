<p align="center">
  <img src="docs/images/icon.png" width="96" alt="Claude Usage Widget icon">
</p>

<h1 align="center">Claude Usage Widget</h1>

<p align="center">
  Your Claude plan limits, always in view.<br>
  A small glass widget for Windows 11 and a menu bar app for macOS that show how much of your
  <b>5-hour session</b> and <b>weekly</b> limit you've used, live.
</p>

<p align="center">
  <a href="https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/windows.yml"><img src="https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/windows.yml/badge.svg" alt="Windows build"></a>
  <a href="https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/macos.yml"><img src="https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/macos.yml/badge.svg" alt="macOS build"></a>
</p>

<p align="center">
  <img src="docs/images/windows/card-rings.png" width="315" alt="The details card on Windows: session and weekly rings, a pace forecast, a 5-hour timeline and Claude Code activity">
  &nbsp;
  <img src="docs/images/macos/card-rings.png" width="315" alt="The same details card on macOS">
  <br>
  <sub>The details card on Windows (left) and macOS (right). Demo numbers.</sub>
</p>

<p align="center">
  <img src="docs/images/windows/pill.png" width="207" alt="The pill that sits above the taskbar">
  <br>
  <sub>On Windows a pill sits above your taskbar; on a Mac it's a ring and a % in the menu bar. Click either for the card.</sub>
</p>

---

## Contents

- [What it does](#what-it-does)
- [Before you start](#before-you-start)
- [Install on Windows](#install-on-windows)
- [Install on macOS](#install-on-macos)
- [Using it](#using-it) and [what the numbers mean](#what-the-numbers-mean)
- [Settings](#settings)
- [Troubleshooting](#troubleshooting)
- [Privacy and security](#privacy-and-security)
- [How it works](#how-it-works)
- [For developers](#for-developers)
- [Project layout](#project-layout)
- [License](#license)

---

## What it does

If you use Claude Pro or Max, your usage is limited per **5-hour session** and per **week**. Claude shows those numbers on a settings screen; this widget keeps them on screen so you never get surprised by a limit.

| Feature | What you get |
|---|---|
| **Session and weekly %** | The same numbers as Claude's own usage screen, with when each one resets. |
| **Colour that means something** | Teal while you're fine, amber from 75%, red from 90%. |
| **Pace forecast** | "At this pace, limit in ~1h 30m", worked out from your last 30 minutes. |
| **Honest when it's out of date** | If it can't reach Anthropic (offline, signed out), the numbers turn grey with an amber dot instead of pretending to be current. |
| **Claude Code activity** | This computer's Claude Code only, as an estimate: tokens today, over 7 days, per minute right now, and a heatmap of when you work. |
| **Alerts** *(Windows)* | Optional notifications at 75% and 90%, on reset, and when you're on pace to hit the limit. |

<p align="center">
  <img src="docs/images/windows/pill-states.png" width="540" alt="The pill at 52% (teal), 80% (amber) and 93% (red)">
  <br>
  <sub>The pill at 52%, 80% and 93%.</sub>
</p>

<p align="center">
  <img src="docs/images/macos/menubar-states.png" width="540" alt="The Mac menu bar item at 52%, 80%, 93% and out of date, and its first-run states: Set up Claude Code, Sign in to see limits, Sign-in expired, Allow Keychain access">
  <br>
  <sub>The Mac menu bar item at 52%, 80%, 93% and out of date (amber dot), and what it says before it has numbers.</sub>
</p>

### Platforms

| | Windows | macOS |
|---|---|---|
| **Form** | Glass pill above the taskbar, plus a details card | Menu bar ring and %, plus the same details card |
| **Requires** | Windows 11 | macOS 14 Sonoma or later (Intel or Apple Silicon) |
| **Details card** | Rings or bars, forecast, 5-hour timeline, activity, heatmap, settings | The same, in San Francisco type on the Mac's popover glass |
| **Start at login** | Yes (Start with Windows, on by default) | Yes (Launch at login, off until you turn it on) |
| **Alerts** | Yes | Not yet |
| **Status** | The everyday app, in daily use | New; tested on an Intel Mac ([results](docs/MACOS.md#verified-vs-not-verified)) |

---

## Before you start

The widget has no login of its own and never asks for your password. It borrows the sign-in from **Claude Code**, Anthropic's tool for using Claude by typing commands. You need it installed and signed in once.

> **Signing in to the Claude desktop app isn't enough.** The desktop app keeps its sign-in to itself, so the widget can't use it. Sign in to Claude Code once, as below.

1. **Install Claude Code.** Follow [Anthropic's instructions](https://docs.anthropic.com/en/docs/claude-code) for your system.
2. **Open a terminal**, a plain window where you type commands instead of clicking:
   - **Windows:** click Start, type **Terminal** and open it. PowerShell or Command Prompt work too.
   - **macOS:** open **Terminal** from Applications → Utilities, or search for it with ⌘Space.
3. **Type `claude` and press Enter.**
4. **If it asks you to log in, type `/login` and press Enter.** Your browser opens. Sign in to your Claude account there and allow access. Then type `/exit`, and you can close the terminal.

That's all. If the widget is already running, your numbers appear within seconds, with no restart needed. Until you've done this, the widget's card shows these steps with **Check again** and **Setup guide** buttons.

<p align="center">
  <img src="docs/images/windows/first-run-setup.png" width="260" alt="The card on Windows before Claude Code is set up: the steps, with Check again and Setup guide buttons">
  &nbsp;
  <img src="docs/images/macos/first-run-setup.png" width="260" alt="The same screen on macOS">
  <br>
  <sub>Before you've signed in: Windows (left) and macOS (right).</sub>
</p>

---

## Install on Windows

### Option A: download the app (no tools needed)

1. Go to the [Releases page](https://github.com/aaadnan259/ClaudeUsageWidget/releases) and download `ClaudeUsageWidget-<version>-windows-x64.exe`.
   <br><sub>Before the first release is published, use the newest green run under [Actions → Windows](https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/windows.yml) instead. Open it, scroll to **Artifacts**, download `ClaudeUsageWidget-windows` (you must be signed in to GitHub) and unzip it.</sub>
2. Open PowerShell in the folder where the file is (in File Explorer, right-click an empty spot in the folder → **Open in Terminal**) and run, using your file's name:
   ```powershell
   .\ClaudeUsageWidget-<version>-windows-x64.exe --install
   ```
3. If Windows shows **"Windows protected your PC"**, click **More info → Run anyway**. The app isn't code-signed, so Windows doesn't recognise it yet.

**Check the download** (optional): on the Releases page, also download the `.sha256` file with the same name. In the same PowerShell window, run this; it prints `True` if the file is exactly what was published:

```powershell
(Get-FileHash .\ClaudeUsageWidget-<version>-windows-x64.exe).Hash -eq (Get-Content .\ClaudeUsageWidget-<version>-windows-x64.exe.sha256).Split(' ')[0]
```

The installer:
- copies the app to `%LOCALAPPDATA%\Programs\ClaudeUsageWidget`
- adds **Claude Usage Widget** to the Start menu and the Desktop
- turns on **Start with Windows**
- starts the widget

From then on, open it from the Start menu like any app. Opening it while it's already running pops its card open.

### Option B: build it yourself

You need [Rust](https://rustup.rs/) and the Visual Studio C++ build tools.

```powershell
git clone https://github.com/aaadnan259/ClaudeUsageWidget.git
cd ClaudeUsageWidget\rust
cargo build --release
.\target\release\ClaudeUsageWidget.exe --install
```

To update later: `git pull`, `cargo build --release`, then `--install` again. It replaces the running copy.

### Uninstall (Windows)

1. Quit the widget: right-click the pill or the tray icon → **Quit**.
2. Remove the shortcuts and the start-with-Windows entry:
   ```powershell
   & "$env:LOCALAPPDATA\Programs\ClaudeUsageWidget\ClaudeUsageWidget.exe" --uninstall
   ```
3. Delete the folder `%LOCALAPPDATA%\Programs\ClaudeUsageWidget`. If you want your settings and history gone too, delete `%APPDATA%\ClaudeUsageWidget`.

---

## Install on macOS

1. Download the DMG from the [Releases page](https://github.com/aaadnan259/ClaudeUsageWidget/releases).
   <br><sub>Before the first release is published, use the newest green run under [Actions → macOS](https://github.com/aaadnan259/ClaudeUsageWidget/actions/workflows/macos.yml): scroll to **Artifacts** and download `ClaudeUsageWidget-macOS-…` (you must be signed in to GitHub). Open the zip to get the DMG.</sub>
2. Open the DMG and drag **ClaudeUsageWidget** onto **Applications**.
3. Open it from Applications. macOS will say it can't check the app for malicious software, because the app isn't notarized by Apple. To allow it (once for each new version):
   - **macOS 15 Sequoia:** close the warning, open **System Settings → Privacy & Security**, scroll down to the message about ClaudeUsageWidget, click **Open Anyway** and confirm.
   - **macOS 14 Sonoma:** Control-click the app in Applications, choose **Open**, then **Open** again.
4. A ring and a percentage appear in the menu bar. Click it for the details. To start it when you log in, turn on **Launch at login** in the card's settings (⚙).

macOS may ask whether **"security" may access "Claude Code-credentials"** in your Keychain. That's macOS asking on the widget's behalf to read Claude Code's sign-in. Choose **Always Allow** so it doesn't ask again.

After each update, allow it again the same way. Please don't turn off Gatekeeper for the whole Mac; it isn't needed.

**Check the download** (optional): on the Releases page, also download the `.sha256` file with the same name, put it next to the DMG, and run this in Terminal in that folder. It prints `OK` if the DMG is exactly what was published:

```bash
shasum -a 256 -c ClaudeUsageWidget-<version>-macOS-universal.dmg.sha256
```

**Check it from Terminal** (optional). This reports where the sign-in was found (never the token itself) and your current numbers:

```bash
/Applications/ClaudeUsageWidget.app/Contents/MacOS/ClaudeUsageWidget --diagnose
```

**Uninstall (macOS):** click the menu bar item → **⚙**, turn off **Launch at login** if you turned it on, then **Quit**. Drag the app from Applications to the Trash, and optionally delete `~/Library/Application Support/ClaudeUsageWidget`.

More detail, including what was tested: [docs/MACOS.md](docs/MACOS.md).

---

## Using it

### Windows

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/windows/card-bars.png" width="315" alt="The card in bars view">
    </td>
    <td width="50%" valign="top">

**Open the card:** click the pill, its taskbar button or the tray icon. Click anywhere else or press **Esc** to close it.

**Move the pill:** drag it anywhere, even onto the taskbar. It remembers the spot.

**Right-click the pill** for a menu: show details, refresh now, pill style, reset position, open the data folder, quit.

**In the card:**
- the button at the top switches between **rings** and **bars**
- **⚙** opens settings
- **‹ ›** pages the heatmap back up to 4 weeks; hover a cell for its numbers

**Reading the card:** see [What the numbers mean](#what-the-numbers-mean).

**Shows only while you use Claude** (on by default): the pill appears while a Claude window has focus or Claude Code is working, and hides 5 minutes after. The tray icon and alerts keep working while it's hidden.

  </td>
  </tr>
</table>

### macOS

<table>
  <tr>
    <td width="50%" valign="top">
      <img src="docs/images/macos/card-bars.png" width="315" alt="The card on macOS in bars view">
    </td>
    <td width="50%" valign="top">

**Open the card:** click the ring in the menu bar. Click anywhere else, the ring again, or press **Esc** to close it.

**In the card:**
- the button at the top switches between **rings** and **bars**
- **⚙** opens settings, with **Done**, **Data folder** and **Quit** at the bottom
- **↻** beside "Updated …" refreshes now (⌘R works too)
- **‹ ›** pages the heatmap back up to 4 weeks; hover a cell for its numbers

**Right-click the card** for refresh now, open the data folder and quit.

**On a short screen** the card leaves out the Claude Code activity section so it fits.

  </td>
  </tr>
</table>

### What the numbers mean

- **Session (5-hour):** how much of your current 5-hour allowance you've used. The window starts with your first message and resets 5 hours later; the card shows when.
- **Weekly:** how much of your weekly allowance you've used, and when it resets.
- **These two cover your whole Claude account.** They come from Anthropic and include claude.ai in a browser, the Claude apps and Claude Code, on every computer you use.
- **Claude Code activity is only this computer's Claude Code.** It's counted from records Claude Code keeps on this computer, and it never leaves it. So the percentages can rise while this computer's activity stays the same: that just means you used Claude somewhere else. The token counts are an estimate for your own interest, not Anthropic's billing.
- **5-hour timeline:** the solid line is what actually happened; the dashed line is a projection, never a measurement.
- **Grey numbers with an amber dot** are the last values the widget knew. It couldn't update them; hover the pill or read the card's bottom line for why. See [Troubleshooting](#troubleshooting).

---

## Settings

<table>
  <tr>
    <td width="50%" valign="top">

**Windows** (⚙ in the card)
- Pill style: bars, ring or text
- Theme: Auto, Dark or Light
- Start with Windows
- Alerts at 75% and 90%, when a limit resets, and when you're on pace to hit it
- Fade the pill when idle
- Show only while using Claude
- Hide during fullscreen apps
- Taskbar button with progress
- Refresh interval: 30 s to 5 min (2 min default)

**macOS** (⚙ in the card)
- Theme: Auto, Dark or Light
- Launch at login
- Show the weekly % next to the session % in the menu bar
- Show per-model weekly limits
- Refresh interval: 30 s to 5 min (2 min default)

**Where things are saved**

| | Windows | macOS |
|---|---|---|
| Folder | `%APPDATA%\ClaudeUsageWidget` | `~/Library/Application Support/ClaudeUsageWidget` |
| Settings | `config.json` | `config.json` |
| History for the forecast | `history.jsonl` | `history.jsonl` |
| Log | `widget.log` | `widget.log` |

  </td>
    <td width="50%" valign="top">
      <img src="docs/images/windows/card-settings.png" width="315" alt="The settings view in the card on Windows">
      <br><br>
      <img src="docs/images/macos/card-settings.png" width="315" alt="The settings view in the card on macOS">
    </td>
  </tr>
</table>

---

## Troubleshooting

<details>
<summary><b>Nothing appears</b></summary>

- **Windows:** by default the pill only shows while you're using Claude. Open it from the Start menu or the tray icon. If it still doesn't appear, look at `%APPDATA%\ClaudeUsageWidget\widget.log`.
- **macOS:** look for a ring in the menu bar. If your menu bar is crowded, it may be hidden behind the notch; quit a few menu bar apps or use a menu bar manager.
</details>

<details>
<summary><b>The numbers are grey with an amber dot</b></summary>

These are the last numbers the widget knew, kept visible but marked as out of date. Hover the pill (Windows) or open the card and read the line at the bottom (macOS) to see why:

| Reason | What to do |
|---|---|
| **Offline** / **Can't reach Anthropic** | Check that your internet works. Otherwise nothing: it retries after 10, 20, 40 and 80 seconds, and recovers on its own. |
| **Sign-in expired** | Open a terminal and run `claude`. Claude Code renews its sign-in, and the widget picks it up by itself. If Claude Code asks you to log in, type `/login`. |
| **Rate-limited, retrying** | Nothing. Anthropic asked it to slow down; it backs off and tries again. |
| **Not signed in** | Do [Before you start](#before-you-start). The card shows the steps, and your numbers appear within seconds of `/login`. |
| **Claude Code not set up** | Claude Code isn't installed yet (there's no Claude Code folder). Do [Before you start](#before-you-start). |
| **Unexpected response** | Anthropic answered in a way the widget doesn't recognise. It keeps trying on its usual schedule; if it lasts more than a day, look for a newer version. |
| **Keychain access was denied** (macOS) | You chose Deny when macOS asked. Click **Check again** in the card, then choose **Always Allow**. |
</details>

<details>
<summary><b>"Refresh now" seems to do nothing</b></summary>

Refreshes are spaced at least 20 seconds apart, and paused while rate-limited, so clicking can't make a limit worse. The next one happens on its own.
</details>

<details>
<summary><b>macOS: "The Keychain sign-in has no access token"</b></summary>

Open Terminal, run `claude`, then `/login`. Signing in only through the Claude desktop app doesn't create a sign-in the widget can use.
</details>

<details>
<summary><b>macOS: "ClaudeUsageWidget can't be opened"</b></summary>

That's Gatekeeper, because the app isn't notarized. Follow step 3 of [Install on macOS](#install-on-macos). It's needed once per version.
</details>

<details>
<summary><b>Windows: "Windows protected your PC"</b></summary>

That's SmartScreen, because the app isn't code-signed. Click **More info → Run anyway**.
</details>

---

## Privacy and security

- **What leaves your computer:** only HTTPS requests to Anthropic, made with your existing Claude Code sign-in:
  - `api.anthropic.com`: asks for your usage numbers (both platforms).
  - `console.anthropic.com`, then `platform.claude.com` if that fails: **Windows only**, to renew the sign-in when it has expired, the same way Claude Code does it. The Mac app never renews it.

  There's no analytics, tracking or other server. Neither app follows a redirect, so the sign-in can't be passed on to another server.
- **Your token** is never written to the log, shown on screen, or put on a command line.
- **Your password** is never asked for. The widget has no login of its own.
- **On macOS** the widget only *reads* Claude Code's sign-in from the Keychain and never changes it.
- **Custom Claude Code folder:** if you set `CLAUDE_CONFIG_DIR`, both apps look for Claude Code's sign-in and activity there, as Claude Code does. On a Mac, an app opened from Finder doesn't see variables set in your shell profile.
- **Claude Code activity** is read from Claude Code's local logs and never leaves your computer.

> **Not an official Anthropic product.** The widget uses the same usage endpoint that Claude Code's `/usage` command uses. Anthropic doesn't document it, so a change on their side could break the widget until it's updated.

---

## How it works

```mermaid
flowchart LR
    CC["Claude Code<br/>(signed in once)"] -- "sign-in token" --> W["Claude Usage Widget"]
    W -- "every 2 minutes" --> API["api.anthropic.com<br/>usage endpoint"]
    API -- "session % · weekly % · reset times" --> W
    LOGS["Claude Code logs<br/>~/.claude/projects"] -. "activity" .-> W
    W --> UI["Pill and card<br/>or menu bar"]
    W --> H["history.jsonl<br/>(forecast)"]
```

- **Usage** comes from the same place as Claude Code's `/usage`. It's polled every 2 minutes by default, with longer waits when Anthropic rate-limits it and quick retries when you're offline.
- **The forecast** fits a line to your last 30 minutes of usage and is paused whenever the data is stale.
- **Waking from sleep** triggers a refresh right away.
- **Windows** draws with Direct2D over Windows 11's acrylic glass. It's a single ~770 KB program using about 15 MB of memory and under 1% of one CPU core.
- **macOS** is a native Swift app (SwiftUI and AppKit) with no dependencies.

---

## For developers

<details open>
<summary><b>Build, run and test</b></summary>

**Windows app** (`rust/`, needs Rust and the VS C++ build tools)

```powershell
cd rust
cargo build --release
cargo test
.\target\release\ClaudeUsageWidget.exe --demo      # fake numbers; never writes settings
```

Demo switches (environment variables): `CUW_DEMO_OFFLINE=1` goes stale after 25 s, `CUW_DEMO_STILL=1` holds the values steady, `CUW_DEMO_SCENARIO=warn|crit|pending` shows 80%, 93% or "reset · updating", and `setup|signin|expired` shows the first-run screens (`denied` too on macOS).

Network tests against a local stand-in for Anthropic's server, with a fake sign-in (quit the installed widget first):

```powershell
python rust\scripts\mock_network_test.py rust\target\release\ClaudeUsageWidget.exe
```

**macOS app** (`macos/`, on a Mac with Xcode or the Command Line Tools)

```bash
cd macos
swift test
swift run ClaudeUsageWidget --demo
bash scripts/build_app.sh 0.1.0 && bash scripts/make_dmg.sh 0.1.0
```

**Python version** (`cuw/`, the original Windows app, kept as a fallback)

```powershell
Install.bat          # sets up .venv and makes the Python version the installed one
.venv\Scripts\python.exe -m unittest discover -s tests -v
```
</details>

<details>
<summary><b>Continuous integration and releases</b></summary>

- `.github/workflows/windows.yml` runs `cargo test` and a release build, and uploads the `.exe`.
- `.github/workflows/macos.yml` runs `swift test`, builds a universal app, checks both architectures and the macOS 14 minimum, and builds and verifies an unsigned DMG.
- Pushing a `v*` tag attaches both to a **draft** GitHub Release. Nothing is public until someone presses Publish.
- No secrets or Apple Developer account are needed. The Mac app is ad-hoc signed only.
</details>

<details>
<summary><b>Both apps agree</b></summary>

`shared/fixtures/parity_cases.json` is one table of rules: how percentages round, how times are written, when data counts as stale, how the forecast is worded. Both the Rust tests and the Swift tests check it, so the two apps can't drift apart. Change a rule there first, then in both apps.
</details>

<details>
<summary><b>Further reading</b></summary>

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): architecture, design decisions, gotchas and change history
- [rust/PLAN.md](rust/PLAN.md): the Rust port's plan, measurements and lessons
- [docs/MACOS.md](docs/MACOS.md): the Mac app's design, sign-in and status
- [docs/MACOS_TESTING.md](docs/MACOS_TESTING.md): the hands-on Mac test checklist
- [CLAUDE.md](CLAUDE.md): short notes for coding agents
</details>

---

## Project layout

```
rust/                 Windows app (native Rust): the one that gets installed
  src/main.rs           entry point: single instance, --demo, --install, --uninstall
  src/app.rs            windows, timing, menus, card wiring
  src/model.rs          what's shown: freshness, forecast, timeline (pure, tested)
  src/data/             usage requests, history and forecast, Claude Code log scanner
  src/ui/               Direct2D drawing: pill, card, settings, theme, animation
  src/alerts.rs         threshold, reset and pace alerts
  src/install.rs        the self-installer
macos/                macOS menu bar app (Swift)
  Sources/UsageCore/    shared logic, ported from rust/src/model.rs and data/
  Sources/ClaudeUsageWidget/   the app: menu bar, details card, settings, sign-in
  scripts/              build the .app, the DMG and the icon
shared/fixtures/      rules both apps are tested against
cuw/                  original Python version (fallback)
tests/                Python unit tests
assets/               app icon
docs/                 architecture, macOS notes, test checklist, images
.github/workflows/    CI for Windows and macOS
```

---

## License

[MIT](LICENSE). Not affiliated with or endorsed by Anthropic. "Claude" and "Claude Code" are Anthropic's names, used here only to say what the widget works with.

<p align="center"><sub>Screenshots use demo numbers and made-up activity.</sub></p>
