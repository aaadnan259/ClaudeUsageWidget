import AppKit
import SwiftUI
import UsageCore

/// The brand colour. The card's own tokens are in CardKit.swift.
enum Theme {
    static let brand = Color(hex: 0xE8743B)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension AppSettings.Theme {
    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }

    /// nil = follow the system.
    var nsAppearance: NSAppearance? {
        switch self {
        case .auto: return nil
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        }
    }
}

/// Applies the theme to the window that hosts the view. `.preferredColorScheme` alone
/// didn't reach the MenuBarExtra window on a Dark-mode Mac with Light chosen (Intel Mac
/// test, 2026-12-01): the window's own material stayed dark.
struct WindowAppearance: NSViewRepresentable {
    let theme: AppSettings.Theme

    func makeNSView(context: Context) -> Probe { Probe() }

    func updateNSView(_ view: Probe, context: Context) {
        view.appearanceToApply = theme.nsAppearance
        view.apply()
    }

    final class Probe: NSView {
        var appearanceToApply: NSAppearance?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }
        func apply() {
            guard let w = window, w.appearance?.name != appearanceToApply?.name else { return }
            w.appearance = appearanceToApply
        }
    }
}
