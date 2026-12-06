## What's new in v1.1.0
- **New name: Claudial.** Claude Usage Widget is now Claudial on Windows and macOS: the program, its shortcuts, the Mac app and the card header all use the new name. GitHub sends old links to the new address.
- **Two app icons.** Dark Glass (the default) and Warm Ceramic Light. Pick one under **⚙ → App icon**, independent of the light/dark theme. On Windows it also updates the Start menu and Desktop shortcuts.
- **Your settings and history come with you.** On first start, Claudial copies `config.json`, `state.json` and `history.jsonl` from the old `ClaudeUsageWidget` data folder. The old folder is left as it was.
- **Updating from Claude Usage Widget:** on Windows, run the new file with `--install` as below; it replaces the old shortcuts and the Start-with-Windows entry. On a Mac, turn off **Launch at login** in the old app, quit it, install Claudial, turn **Launch at login** on in Claudial, then move `ClaudeUsageWidget.app` to the Bin.
- **Refreshed README** with screenshots of both apps.

## Downloads
- **Windows 11**: `Claudial-v1.1.0-windows-x64.exe`
- **macOS 14 or later** (Apple Silicon and Intel): `Claudial-v1.1.0-macOS-universal.dmg`

Each file has a `.sha256` file with the same name next to it (see "Check the download" below).

## Before you start (both platforms)
Claudial (formerly Claude Usage Widget) uses **Claude Code**'s sign-in and never asks for your password. If you haven't signed in to Claude Code: open a terminal (Terminal on macOS), run `claude`, and type `/login`. Signing in to the Claude desktop app isn't enough. Full steps: [Before you start](https://github.com/aaadnan259/Claudial#before-you-start).

## Windows: install
1. Download the `.exe`.
2. In File Explorer, right-click an empty spot in its folder → **Open in Terminal**, and run (with your file's name):
   `.\Claudial-v1.1.0-windows-x64.exe --install`
3. If Windows shows **"Windows protected your PC"**, click **More info → Run anyway**. The app isn't code-signed.

It installs to `%LOCALAPPDATA%\Programs\Claudial`, adds Start menu and Desktop shortcuts, turns on Start with Windows and starts. To update, run the new file with `--install` the same way: it replaces the running copy and keeps your settings. Updating from Claude Usage Widget works the same way.

## macOS: first launch
This build is not signed with an Apple Developer ID and not notarized, so macOS blocks it the first time. You need to allow it once for each new version.
1. Open the DMG and drag Claudial onto Applications (updating: see "What's new" above).
2. Allow it:
   - **macOS 15 Sequoia and later:** open it, close the warning, then go to **System Settings → Privacy & Security**, find the Claudial message and click **Open Anyway**.
   - **macOS 14 Sonoma:** Control-click the app in Applications, choose **Open**, then **Open** again.
3. If macOS asks whether "security" may access "Claude Code-credentials", choose **Always Allow**: that's Claudial reading Claude Code's sign-in.
4. To start it when you log in, turn on **Launch at login** in the card's settings (⚙).

Please don't turn off Gatekeeper. More: [docs/MACOS.md](https://github.com/aaadnan259/Claudial/blob/main/docs/MACOS.md).

## Check the download (optional)
Put the `.sha256` file next to the download, then in that folder:
- **Windows** (PowerShell; prints `True`):
  `(Get-FileHash .\Claudial-v1.1.0-windows-x64.exe).Hash -eq (Get-Content .\Claudial-v1.1.0-windows-x64.exe.sha256).Split(' ')[0]`
- **macOS** (Terminal; prints `<file name>: OK`):
  `shasum -a 256 -c Claudial-v1.1.0-macOS-universal.dmg.sha256`
