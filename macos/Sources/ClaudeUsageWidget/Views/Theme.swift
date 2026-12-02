import AppKit
import SwiftUI
import UsageCore

/// The Windows app's design tokens (rust/src/ui/theme.rs), adapted for SwiftUI.
enum Theme {
    static let brand = Color(hex: 0xE8743B)
    static let brandTop = Color(hex: 0xF28F55)
    static let brandBottom = Color(hex: 0xDC622E)
    static let teal = Color(hex: 0x35D6B0)
    static let charcoal = Color(hex: 0x15161B)
    static let amber = Color(hex: 0xF59E0B)

    /// (gradient start, gradient end) for a usage level.
    static func level(_ l: Level, dark: Bool) -> (Color, Color) {
        switch (l, dark) {
        case (.ok, true): return (Color(hex: 0x5EEAD4), Color(hex: 0x4ADE80))
        case (.warn, true): return (Color(hex: 0xFDE047), Color(hex: 0xF59E0B))
        case (.crit, true): return (Color(hex: 0xFB7185), Color(hex: 0xEF4444))
        case (.ok, false): return (Color(hex: 0x0D9488), Color(hex: 0x16A34A))
        case (.warn, false): return (Color(hex: 0xD97706), Color(hex: 0xB45309))
        case (.crit, false): return (Color(hex: 0xE11D48), Color(hex: 0xB91C1C))
        }
    }

    static func forecast(_ l: ForecastLevel, dark: Bool) -> Color {
        switch l {
        case .ok: return level(.ok, dark: dark).0
        case .warn: return level(.warn, dark: dark).1
        case .crit: return level(.crit, dark: dark).1
        case .muted: return .secondary
        }
    }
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

/// The product mark: a six-spoke asterisk with round ends and an orange gradient.
struct Sunburst: View {
    var size: CGFloat = 14

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let len = sz.width * 0.40, w = sz.width * 0.17
            var p = Path()
            for deg in [0.0, 60, 120] {
                let a = deg * .pi / 180
                let dx = len * sin(a), dy = -len * cos(a)
                p.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
                p.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
            }
            ctx.stroke(p, with: .linearGradient(Gradient(colors: [Theme.brandTop, Theme.brandBottom]),
                                                startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height)),
                       style: StrokeStyle(lineWidth: w, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
