## Downloads
- **Windows 11**: `ClaudeUsageWidget-vX.Y.Z-windows-x64.exe`
- **macOS 14 or later** (Apple Silicon and Intel): `ClaudeUsageWidget-vX.Y.Z-macOS-universal.dmg`

Each file has a `.sha256` file with the same name next to it (see "Check the download" below).

## Before you start (both platforms)
The widget uses **Claude Code**'s sign-in and never asks for your password. If you haven't signed in to Claude Code: open a terminal (Terminal on macOS), run `claude`, and type `/login`. Signing in to the Claude desktop app isn't enough. Full steps: [Before you start](https://github.com/aaadnan259/ClaudeUsageWidget#before-you-start).

## Windows: install
1. Download the `.exe`.
2. In File Explorer, right-click an empty spot in its folder → **Open in Terminal**, and run (with your file's name):
   `.\ClaudeUsageWidget-vX.Y.Z-windows-x64.exe --install`
3. If Windows shows **"Windows protected your PC"**, click **More info → Run anyway**. The app isn't code-signed.

It installs to `%LOCALAPPDATA%\Programs\ClaudeUsageWidget`, adds Start menu and Desktop shortcuts, turns on Start with Windows and starts. To update, run the new file with `--install` the same way: it replaces the running copy and keeps your settings.

## macOS: first launch
This build is not signed with an Apple Developer ID and not notarized, so macOS blocks it the first time. You need to allow it once for each new version.
1. Open the DMG and drag ClaudeUsageWidget onto Applications.
2. Allow it:
   - **macOS 15 Sequoia and later:** open it, close the warning, then go to **System Settings → Privacy & Security**, find the ClaudeUsageWidget message and click **Open Anyway**.
   - **macOS 14 Sonoma:** Control-click the app in Applications, choose **Open**, then **Open** again.
3. If macOS asks whether "security" may access "Claude Code-credentials", choose **Always Allow**: that's the widget reading Claude Code's sign-in.
4. To start it when you log in, turn on **Launch at login** in the card's settings (⚙).

Please don't turn off Gatekeeper. More: [docs/MACOS.md](https://github.com/aaadnan259/ClaudeUsageWidget/blob/main/docs/MACOS.md).

## Check the download (optional)
Put the `.sha256` file next to the download, then in that folder:
- **Windows** (PowerShell; prints `True`):
  `(Get-FileHash .\ClaudeUsageWidget-vX.Y.Z-windows-x64.exe).Hash -eq (Get-Content .\ClaudeUsageWidget-vX.Y.Z-windows-x64.exe.sha256).Split(' ')[0]`
- **macOS** (Terminal; prints `<file name>: OK`):
  `shasum -a 256 -c ClaudeUsageWidget-vX.Y.Z-macOS-universal.dmg.sha256`
