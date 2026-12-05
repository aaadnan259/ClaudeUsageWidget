import Foundation
import ServiceManagement
import UsageCore

/// Launch at login through macOS's login items (`SMAppService`). The system holds the
/// setting, so it's read back from there rather than stored in config.json, and the
/// person can also change it in System Settings.
enum LoginItem {
    static var blocker: String? { loginItemBlocker(bundlePath: Bundle.main.bundlePath) }

    static var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .enabled: return .on
        case .requiresApproval: return .needsApproval
        case .notRegistered: return .off
        case .notFound: return .off // never registered yet
        @unknown default: return .unavailable
        }
    }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            Log.info("launch at login turned \(on ? "on" : "off") (macOS says: \(state.rawValue))")
        } catch {
            Log.warn("launch at login: \(error.localizedDescription)")
        }
    }

    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
