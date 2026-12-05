import AppKit
import SwiftUI
import UsageCore

/// `--window`: the live card in a floating window over the popover material, to check it
/// on screen without clicking the menu bar item. Test only; closes with Ctrl-C. It needs
/// `--demo`, or a test data folder plus a test sign-in (`CUW_CREDS_PATH` or `CUW_NO_KEYCHAIN`).
///
/// `CUW_WINDOW_VIEW=rings|bars|settings` and `CUW_WINDOW_THEME=dark|light` pick what shows.
@MainActor
enum CardWindow {
    private static var window: NSWindow?

    static func allowed(demo: Bool) -> Bool {
        let env = ProcessInfo.processInfo.environment
        let fakeSignIn = env["CUW_CREDS_PATH"] != nil || env["CUW_NO_KEYCHAIN"] != nil
        return demo || (fakeSignIn && env["CUW_DATA_DIR"] != nil)
    }

    static func show(_ store: UsageStore) {
        let env = ProcessInfo.processInfo.environment
        let view = env["CUW_WINDOW_VIEW"] ?? "rings"
        if (view == "bars") != (store.cardView == "bars") { store.toggleCardView() }
        if env["CUW_WINDOW_THEME"] == "light" { store.update { $0.theme = .light } }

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
