import Foundation

/// Where the app keeps its files: `~/Library/Application Support/Claudial/`.
/// The `CUW_*` environment overrides are for testing only, as on Windows.
public enum Paths {
    public static let appName = "Claudial"
    /// The folder name before the Claudial rename; copied once into the new one.
    public static let legacyAppName = "ClaudeUsageWidget"
    /// Carried over from the old folder. widget.log starts afresh.
    public static let migratedFiles = ["config.json", "state.json", "history.jsonl"]

    private static let migrateOnce: Void = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        migrateLegacy(from: base.appendingPathComponent(legacyAppName, isDirectory: true),
                      to: base.appendingPathComponent(appName, isDirectory: true))
    }()

    /// One-time move to the new name: if `new` has no config.json yet and `old` exists,
    /// copy the settings, state and history across. Copies, never moves, and never
    /// overwrites. Returns whether anything was copied. The same rule as on Windows.
    @discardableResult
    public static func migrateLegacy(from old: URL, to new: URL) -> Bool {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard !fm.fileExists(atPath: new.appendingPathComponent("config.json").path),
              fm.fileExists(atPath: old.path, isDirectory: &isDir), isDir.boolValue
        else { return false }
        try? fm.createDirectory(at: new, withIntermediateDirectories: true)
        var copied = false
        for f in migratedFiles {
            let src = old.appendingPathComponent(f), dst = new.appendingPathComponent(f)
            guard fm.fileExists(atPath: src.path), !fm.fileExists(atPath: dst.path) else { continue }
            if (try? fm.copyItem(at: src, to: dst)) != nil { copied = true }
        }
        return copied
    }

    public static var dataDir: URL {
        let env = ProcessInfo.processInfo.environment
        let dir: URL
        if let d = env["CUW_DATA_DIR"], !d.isEmpty {
            dir = URL(fileURLWithPath: d, isDirectory: true)
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
            dir = base.appendingPathComponent(appName, isDirectory: true)
            _ = migrateOnce
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var configFile: URL { dataDir.appendingPathComponent("config.json") }
    public static var stateFile: URL { dataDir.appendingPathComponent("state.json") }
    public static var historyFile: URL { dataDir.appendingPathComponent("history.jsonl") }
    public static var logFile: URL { dataDir.appendingPathComponent("widget.log") }

    /// Claude Code's folder: `$CLAUDE_CONFIG_DIR` if set, else `~/.claude`.
    public static var claudeDir: URL {
        if let d = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"], !d.isEmpty {
            return URL(fileURLWithPath: d, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude", isDirectory: true)
    }

    public static var projectsDir: URL {
        if let d = ProcessInfo.processInfo.environment["CUW_PROJECTS_DIR"], !d.isEmpty {
            return URL(fileURLWithPath: d, isDirectory: true)
        }
        return claudeDir.appendingPathComponent("projects", isDirectory: true)
    }
}

/// User settings (config.json). Same key names as the Windows app where the setting
/// means the same thing. Unknown keys and values of the wrong type fall back to defaults,
/// so a hand-edited file can't break the app.
public struct AppSettings: Equatable, Sendable {
    public enum Theme: String, CaseIterable, Sendable { case auto, dark, light }
    /// The app icon: Dark Glass (default) or Warm Ceramic Light, chosen apart from the theme.
    public enum IconTheme: String, CaseIterable, Sendable { case dark, light }

    public var limitsRefreshSeconds: Int = 120
    public var logsRefreshSeconds: Int = 5
    public var alertThresholds: [Int] = [75, 90]
    public var alertOnReset = true
    public var alertOnForecast = true
    public var showModelLimits = false
    public var theme: Theme = .auto // follows the system, as on Windows; a saved choice is kept
    public var iconTheme: IconTheme = .dark
    /// macOS: show the weekly % next to the session % in the menu bar.
    public var menuBarShowsWeekly = false

    public init() {}

    public static let refreshChoices = [30, 60, 120, 300] // the same as on Windows

    public init(json: [String: Any]) {
        func int(_ k: String) -> Int? {
            guard let n = json[k] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
            return n.intValue
        }
        func bool(_ k: String) -> Bool? {
            guard let n = json[k] as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
            return n.boolValue
        }
        if let v = int("limits_refresh_seconds") { limitsRefreshSeconds = max(v, 30) }
        if let v = int("logs_refresh_seconds") { logsRefreshSeconds = max(v, 2) }
        if let a = json["alert_thresholds"] as? [NSNumber] { alertThresholds = a.map(\.intValue) }
        if let v = bool("alert_on_reset") { alertOnReset = v }
        if let v = bool("alert_on_forecast") { alertOnForecast = v }
        if let v = bool("show_model_limits") { showModelLimits = v }
        if let s = json["theme"] as? String, let t = Theme(rawValue: s) { theme = t }
        if let s = json["icon_theme"] as? String, let t = IconTheme(rawValue: s) { iconTheme = t }
        if let v = bool("menu_bar_shows_weekly") { menuBarShowsWeekly = v }
    }

    public var json: [String: Any] {
        [
            "limits_refresh_seconds": limitsRefreshSeconds,
            "logs_refresh_seconds": logsRefreshSeconds,
            "alert_thresholds": alertThresholds,
            "alert_on_reset": alertOnReset,
            "alert_on_forecast": alertOnForecast,
            "show_model_limits": showModelLimits,
            "theme": theme.rawValue,
            "icon_theme": iconTheme.rawValue,
            "menu_bar_shows_weekly": menuBarShowsWeekly,
        ]
    }

    public static func load(from url: URL) -> AppSettings {
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return AppSettings() }
        return AppSettings(json: obj)
    }

    public func save(to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic) // UTF-8, no BOM
    }
}
