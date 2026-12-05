import AppKit
import SwiftUI
import UsageCore

/// `--window`: the live card in a floating window over the popover material, to check it
/// on screen without clicking the menu bar item. Test only; closes with Ctrl-C. It needs
/// `--demo`, or a test data folder plus a test sign-in (`CUW_CREDS_PATH` or `CUW_NO_KEYCHAIN`).
///
/// `CUW_WINDOW_VIEW=rings|bars|settings` and `CUW_WINDOW_THEME=dark|light` pick what shows.
/// `CUW_WINDOW_BACKDROP=1` puts a plain window behind it, so a screenshot of the real
/// material shows nothing else from the desktop.
@MainActor
enum CardWindow {
    private static var window: NSWindow?
    private static var backdrop: NSWindow?

    static func allowed(demo: Bool) -> Bool {
        let env = ProcessInfo.processInfo.environment
        let fakeSignIn = env["CUW_CREDS_PATH"] != nil || env["CUW_NO_KEYCHAIN"] != nil
        return demo || (fakeSignIn && env["CUW_DATA_DIR"] != nil)
    }

    static func show(_ store: UsageStore) {
        let env = ProcessInfo.processInfo.environment
        let view = env["CUW_WINDOW_VIEW"] ?? "rings"
        if (view == "bars") != (store.cardView == "bars") { store.toggleCardView() }
        if let theme = env["CUW_WINDOW_THEME"].flatMap(AppSettings.Theme.init(rawValue:)) { store.update { $0.theme = theme } }

        let host = NSHostingController(rootView: Hosted(store: store, settings: view == "settings"))
        host.sizingOptions = .preferredContentSize
        let w = NSPanel(contentViewController: host)
        w.styleMask = [.borderless, .nonactivatingPanel]
        w.level = .floating
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hidesOnDeactivate = false
        window = w
        w.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard let screen = NSScreen.screens.first else { return }
            let size = w.frame.size
            w.setFrameOrigin(NSPoint(x: 40, y: screen.frame.height - 60 - size.height))
            if env["CUW_WINDOW_BACKDROP"] != nil {
                let b = NSPanel(contentRect: w.frame.insetBy(dx: -40, dy: -30), styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
                b.level = NSWindow.Level(rawValue: w.level.rawValue - 1)
                b.backgroundColor = env["CUW_WINDOW_THEME"] == "light" ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.17, alpha: 1)
                b.hidesOnDeactivate = false
                b.orderFrontRegardless()
                w.orderFrontRegardless()
                backdrop = b
            }
            // top-left origin, as `screencapture -R` wants it
            print("card window: 40,60,\(Int(size.width)),\(Int(size.height))")
            fflush(stdout)
        }
    }

    private struct Hosted: View {
        @ObservedObject var store: UsageStore
        let settings: Bool

        var body: some View {
            CardView(store: store, settingsInitiallyOpen: settings)
                .background(Material())
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .preferredColorScheme(store.settings.theme.colorScheme)
                .background(WindowAppearance(theme: store.settings.theme))
        }
    }

    private struct Material: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let v = NSVisualEffectView()
            v.material = .popover
            v.blendingMode = .behindWindow
            v.state = .active
            return v
        }

        func updateNSView(_ v: NSVisualEffectView, context: Context) {}
    }
}
