import AppKit
import UsageCore

/// The "App icon" setting: Dark Glass or Warm Ceramic Light. build_app.sh puts both
/// AppIcon-Dark.icns and AppIcon-Light.icns in the bundle (AppIcon.icns, the Finder icon,
/// is always the dark one). This changes the running app's icon only (alerts, the About
/// panel); it never rewrites the bundle, which would break its code signature.
@MainActor
enum AppIcon {
    static func apply(_ theme: AppSettings.IconTheme) {
        let name = theme == .light ? "AppIcon-Light" : "AppIcon-Dark"
        // `swift run` has no app bundle and so no icons: keep the default.
        guard let url = Bundle.main.url(forResource: name, withExtension: "icns"),
              let image = NSImage(contentsOf: url)
        else { return }
        NSApplication.shared.applicationIconImage = image
    }
}
