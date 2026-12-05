import AppKit
import SwiftUI

/// Esc closes the card, as on Windows. A key monitor rather than `.onExitCommand`,
/// which needs something in the card to have keyboard focus.
struct EscToClose: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }

    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        private static let escape: UInt16 = 53
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let w = self.window, event.window === w, w.isVisible,
                      event.keyCode == Self.escape,
                      event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
                else { return event }
                Self.close(w)
                return nil
            }
        }

        private func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }

        /// Clicks the menu bar item, so the card closes the way it does on a second click
        /// and the item is left ready for the next one. The test window has no such item.
        private static func close(_ window: NSWindow) {
            if !(window.styleMask.contains(.titled)), let item = statusButton() {
                item.performClick(nil)
            } else {
                window.close()
            }
        }

        private static func statusButton() -> NSStatusBarButton? {
            func find(_ v: NSView) -> NSStatusBarButton? {
                (v as? NSStatusBarButton) ?? v.subviews.lazy.compactMap(find).first
            }
            return NSApp.windows.lazy.compactMap { $0.contentView.flatMap(find) }.first
        }
    }
}
