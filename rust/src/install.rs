//! `Claudial.exe --install` / `--uninstall`: make the native build the installed app.
//! Copies the .exe (and icon) to %LOCALAPPDATA%\Programs\Claudial, creates Start menu +
//! Desktop shortcuts carrying the app's AppUserModelID (so a pinned shortcut and the
//! running widget share one taskbar icon), points "Start with Windows" at it, then closes a
//! running widget (Python or Rust, either name) and starts the installed one.
//! Upgrading from "Claude Usage Widget": its shortcuts are removed, the Run value (same
//! name) is pointed at the new exe, and the old Programs\ClaudeUsageWidget folder is left.
//! Going back to the Python app: run Install.bat again.

use crate::config::{APP, AUMID};
use crate::logf;
use crate::winutil::wide;
use std::path::{Path, PathBuf};
use windows::Win32::Foundation::{LPARAM, PROPERTYKEY, WPARAM};
use windows::Win32::Storage::EnhancedStorage::PKEY_AppUserModel_ID;
use windows::Win32::System::Com::StructuredStorage::PROPVARIANT;
use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, CoCreateInstance, CoTaskMemFree, IPersistFile};
use windows::Win32::UI::Shell::PropertiesSystem::IPropertyStore;
use windows::Win32::System::Com::STGM_READWRITE;
use windows::Win32::UI::Shell::{FOLDERID_Desktop, FOLDERID_Programs, IShellLinkW, KF_FLAG_DEFAULT, SHCNE_ASSOCCHANGED, SHCNF_IDLIST,
                                SHChangeNotify, SHGetKnownFolderPath, ShellLink};
use windows::Win32::UI::WindowsAndMessaging::{FindWindowW, MB_ICONERROR, MB_ICONINFORMATION, MB_OK, MessageBoxW, PostMessageW, WM_CLOSE};
use windows::core::{GUID, HSTRING, Interface, PCWSTR, w};

const NAME: &str = "Claudial";
/// The shortcut name before the rebrand; an install or uninstall removes those shortcuts.
const LEGACY_NAME: &str = "Claude Usage Widget";
const ICON_DARK: &[u8] = include_bytes!("../../assets/app-dark.ico");
const ICON_LIGHT: &[u8] = include_bytes!("../../assets/app-light.ico");

fn icon_bytes(theme: &str) -> &'static [u8] {
    if theme == "light" { ICON_LIGHT } else { ICON_DARK }
}

/// "app-<theme>-<hash>.ico", from the icon's bytes (FNV-1a). A new file name whenever the
/// picture changes: Explorer caches shortcut icons by path, so reusing one name kept
/// showing the old picture after an update or an "App icon" switch.
fn icon_file_name(theme: &str) -> String {
    let mut h: u32 = 0x811c_9dc5;
    for b in icon_bytes(theme) {
        h = (h ^ *b as u32).wrapping_mul(0x0100_0193);
    }
    format!("app-{}-{h:08x}.ico", crate::config::icon_theme_of(theme))
}

/// Writes the chosen icon into `dir` and deletes every other app*.ico there.
fn write_icon(dir: &Path, theme: &str) -> Result<PathBuf, String> {
    let icon = dir.join(icon_file_name(theme));
    if let Ok(rd) = std::fs::read_dir(dir) {
        for e in rd.flatten() {
            let n = e.file_name().to_string_lossy().to_string();
            if n.starts_with("app") && n.ends_with(".ico") && e.path() != icon {
                let _ = std::fs::remove_file(e.path());
            }
        }
    }
    std::fs::write(&icon, icon_bytes(theme)).map_err(|e| format!("icon: {e}"))?;
    Ok(icon)
}

/// The saved "App icon" choice, read straight from config.json (the installer runs before
/// any Store exists).
fn saved_icon_theme() -> &'static str {
    let v = crate::config::load_json(&crate::config::config_path());
    crate::config::icon_theme_of(v.as_ref().and_then(|v| v.get("icon_theme")).and_then(|v| v.as_str()).unwrap_or(""))
}

fn known_folder(id: &GUID) -> Option<PathBuf> {
    unsafe {
        let p = SHGetKnownFolderPath(id, KF_FLAG_DEFAULT, None).ok()?;
        let s = p.to_string().ok();
        CoTaskMemFree(Some(p.0 as *const _));
        s.map(PathBuf::from)
    }
}

/// Where things go. CUW_INSTALL_TEST=<dir> puts everything (shortcuts too) in that folder
/// and leaves the Run key and running widgets alone, for testing.
struct Targets {
    dir: PathBuf,
    shortcuts: Vec<PathBuf>,
    /// "Claude Usage Widget" shortcuts from before the rebrand, removed on install.
    legacy: Vec<PathBuf>,
    test: bool,
}

fn targets() -> Targets {
    let names = |name: &str| (format!("{name} (start).lnk"), format!("{name} (desktop).lnk"));
    if let Some(t) = std::env::var_os("CUW_INSTALL_TEST") {
        let dir = PathBuf::from(t);
        let (s, d) = names(NAME);
        let (ls, ld) = names(LEGACY_NAME);
        return Targets { shortcuts: vec![dir.join(s), dir.join(d)], legacy: vec![dir.join(ls), dir.join(ld)], dir, test: true };
    }
    let local = std::env::var_os("LOCALAPPDATA").map(PathBuf::from).unwrap_or_default();
    let (mut shortcuts, mut legacy) = (Vec::new(), Vec::new());
    for id in [&FOLDERID_Programs, &FOLDERID_Desktop] {
        if let Some(f) = known_folder(id) {
            shortcuts.push(f.join(format!("{NAME}.lnk")));
            legacy.push(f.join(format!("{LEGACY_NAME}.lnk")));
        }
    }
    Targets { dir: local.join("Programs").join(APP), shortcuts, legacy, test: false }
}

fn exe_path(t: &Targets) -> PathBuf {
    t.dir.join(format!("{APP}.exe"))
}

fn create_shortcut(lnk: &Path, exe: &Path, icon: &Path) -> windows::core::Result<()> {
    unsafe {
        let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)?;
        link.SetPath(&HSTRING::from(exe.as_os_str()))?;
        link.SetWorkingDirectory(&HSTRING::from(exe.parent().unwrap_or(exe).as_os_str()))?;
        link.SetIconLocation(&HSTRING::from(icon.as_os_str()), 0)?;
        link.SetDescription(&HSTRING::from("Live Claude plan limits above the taskbar"))?;
        let store: IPropertyStore = link.cast()?;
        let key: PROPERTYKEY = PKEY_AppUserModel_ID;
        store.SetValue(&key, &PROPVARIANT::from(AUMID))?;
        store.Commit()?;
        let file: IPersistFile = link.cast()?;
        file.Save(&HSTRING::from(lnk.as_os_str()), true)
    }
}

fn message(text: &str, error: bool) {
    // CUW_INSTALL_QUIET=1: log instead of showing a message box (scripted installs/tests).
    if std::env::var_os("CUW_INSTALL_TEST").is_some() || std::env::var_os("CUW_INSTALL_QUIET").is_some() {
        logf!("install: {text}");
        return;
    }
    unsafe {
        MessageBoxW(None, &HSTRING::from(text), w!("Claudial"), MB_OK | if error { MB_ICONERROR } else { MB_ICONINFORMATION });
    }
}

/// Ask any running widget (Python or Rust: same host window class) to quit.
fn close_running() {
    unsafe {
        for _ in 0..20 {
            match FindWindowW(crate::app::HOST_CLASS, PCWSTR::null()) {
                Ok(h) if !h.is_invalid() => {
                    let _ = PostMessageW(Some(h), WM_CLOSE, WPARAM(0), LPARAM(0));
                    std::thread::sleep(std::time::Duration::from_millis(250));
                }
                _ => return,
            }
        }
    }
}

pub fn install() {
    let t = targets();
    let result = (|| -> Result<PathBuf, String> {
        std::fs::create_dir_all(&t.dir).map_err(|e| format!("create {}: {e}", t.dir.display()))?;
        let src = std::env::current_exe().map_err(|e| e.to_string())?;
        let exe = exe_path(&t);
        if !t.test {
            close_running(); // the installed .exe may be the one running
        }
        if src.canonicalize().ok() != exe.canonicalize().ok() {
            std::fs::copy(&src, &exe).map_err(|e| format!("copy to {}: {e}", exe.display()))?;
        }
        let icon = write_icon(&t.dir, saved_icon_theme())?;
        for lnk in &t.shortcuts {
            create_shortcut(lnk, &exe, &icon).map_err(|e| format!("shortcut {}: {e}", lnk.display()))?;
        }
        for lnk in &t.legacy {
            if std::fs::remove_file(lnk).is_ok() {
                logf!("install: removed the old shortcut {}", lnk.display());
            }
        }
        if !t.test {
            let cmd = wide(&format!("\"{}\"", exe.display()));
            // The Run value keeps its pre-rebrand name, so this replaces an old entry
            // (Rust or Python) rather than adding a second one.
            unsafe {
                use windows::Win32::System::Registry::{HKEY_CURRENT_USER, REG_SZ, RegSetKeyValueW};
                RegSetKeyValueW(HKEY_CURRENT_USER, w!(r"Software\Microsoft\Windows\CurrentVersion\Run"), crate::winutil::RUN_VALUE,
                                REG_SZ.0, Some(cmd.as_ptr() as *const _), (cmd.len() * 2) as u32).ok().map_err(|e| format!("autostart: {e}"))?;
            }
            let _ = std::process::Command::new(&exe).current_dir(&t.dir).spawn();
        }
        Ok(exe)
    })();
    match result {
        Ok(exe) => {
            logf!("installed {}", exe.display());
            // No mention of the Python fallback (Install.bat): people who downloaded the .exe don't have it.
            message(&format!("Installed to\n{}\n\nShortcuts are in the Start menu and on the Desktop, and it starts with Windows.", exe.display()), false);
        }
        Err(e) => {
            logf!("ERROR install: {e}");
            message(&format!("Install failed: {e}"), true);
        }
    }
}

/// The "App icon" setting changed: write that icon next to the installed exe and point the
/// existing Start menu / Desktop shortcuts at it (a deleted shortcut isn't recreated).
/// Does nothing unless Claudial is installed there (a portable copy has no shortcuts of
/// its own); with CUW_INSTALL_TEST it works on that test folder instead.
pub fn apply_shortcut_icon(theme: &str) {
    let t = targets();
    if !exe_path(&t).is_file() {
        return;
    }
    let icon = match write_icon(&t.dir, theme) {
        Ok(i) => i,
        Err(e) => {
            logf!("WARNING app icon: {e}");
            return;
        }
    };
    for lnk in t.shortcuts.iter().filter(|l| l.is_file()) {
        if let Err(e) = set_shortcut_icon(lnk, &icon) {
            logf!("WARNING app icon {}: {e}", lnk.display());
        }
    }
    // Explorer and the Start menu redraw shortcut icons when told associations changed.
    unsafe { SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, None, None) };
    logf!("app icon: {theme}");
}

fn set_shortcut_icon(lnk: &Path, icon: &Path) -> windows::core::Result<()> {
    unsafe {
        let link: IShellLinkW = CoCreateInstance(&ShellLink, None, CLSCTX_INPROC_SERVER)?;
        let file: IPersistFile = link.cast()?;
        file.Load(&HSTRING::from(lnk.as_os_str()), STGM_READWRITE)?;
        link.SetIconLocation(&HSTRING::from(icon.as_os_str()), 0)?;
        file.Save(&HSTRING::from(lnk.as_os_str()), true)
    }
}

pub fn uninstall() {
    let t = targets();
    for lnk in t.shortcuts.iter().chain(&t.legacy) {
        let _ = std::fs::remove_file(lnk);
    }
    if !t.test {
        let _ = crate::winutil::set_autostart(false);
    }
    logf!("uninstalled shortcuts and autostart");
    message(&format!("Removed the shortcuts and \"Start with Windows\".\n\nThe program is still in\n{}\n(delete it when Claudial isn't running). Your settings and history stay in %APPDATA%\\{APP}.",
                     t.dir.display()), false);
}
