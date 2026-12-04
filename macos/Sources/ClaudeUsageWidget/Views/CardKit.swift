import AppKit
import SwiftUI
import UsageCore

/// Colours of the details card, one for one with rust/src/ui/theme.rs.
struct CardTheme {
    struct Level3 { let a: Color, b: Color, glow: Color }

    let dark: Bool
    let fg, sub, faint, track, line, chip, tintA, tintB, sheen, body: Color
    let ok, warn, crit: Level3
    let brand = Theme.brand

    func level(_ l: Level) -> Level3 {
        switch l {
        case .ok: return ok
        case .warn: return warn
        case .crit: return crit
        }
    }

    /// Over a live blur the tint is lighter than on its own.
    private static let tint = 0.55

    static let darkTheme: CardTheme = {
        let ink = Color(hex: 0xEBEEF5)
        return CardTheme(
            dark: true, fg: Color(hex: 0xF4F5F8), sub: ink.opacity(0.62), faint: ink.opacity(0.38),
            track: .white.opacity(0.10), line: .white.opacity(0.09), chip: .white.opacity(0.08),
            tintA: Color(hex: 0x202232, opacity: 0.64 * tint), tintB: Color(hex: 0x0E0F16, opacity: 0.76 * tint),
            sheen: .white.opacity(0.07), body: Color(hex: 0x1B1C22),
            ok: .init(a: Color(hex: 0x5EEAD4), b: Color(hex: 0x4ADE80), glow: Color(hex: 0x5EEAD4, opacity: 0.55)),
            warn: .init(a: Color(hex: 0xFDE047), b: Color(hex: 0xF59E0B), glow: Color(hex: 0xF59E0B, opacity: 0.55)),
            crit: .init(a: Color(hex: 0xFB7185), b: Color(hex: 0xEF4444), glow: Color(hex: 0xF43F5E, opacity: 0.6)))
    }()

    static let lightTheme: CardTheme = {
        let fg = Color(hex: 0x16171C), ink = Color(hex: 0x0A1428)
        return CardTheme(
            dark: false, fg: fg, sub: fg.opacity(0.62), faint: fg.opacity(0.40),
            track: ink.opacity(0.09), line: ink.opacity(0.08), chip: ink.opacity(0.05),
            tintA: .white.opacity(0.80 * tint), tintB: Color(hex: 0xF0F2F8, opacity: 0.88 * tint),
            sheen: .white.opacity(0.6), body: Color(hex: 0xEEF0F5),
            ok: .init(a: Color(hex: 0x0D9488), b: Color(hex: 0x16A34A), glow: Color(hex: 0x0D9488, opacity: 0.35)),
            warn: .init(a: Color(hex: 0xD97706), b: Color(hex: 0xB45309), glow: Color(hex: 0xD97706, opacity: 0.35)),
            crit: .init(a: Color(hex: 0xE11D48), b: Color(hex: 0xB91C1C), glow: Color(hex: 0xE11D48, opacity: 0.35)))
    }()
}

/// Card measurements in points (DIPs on Windows).
enum Card {
    static let width: CGFloat = 360
    static let padX: CGFloat = 20
    static let padTop: CGFloat = 18
    static let padBottom: CGFloat = 14
    static let cw: CGFloat = width - 2 * padX // 320
    /// The card's own coordinate space, from its top-left corner.
    static let space = "card"

    /// The Windows card's easing, cubic-bezier(0.2, 0.8, 0.2, 1).
    static func ease(_ seconds: Double) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: seconds) }
}

extension Font {
    /// Windows sizes and weights on San Francisco, with tabular figures.
    static func card(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }
}

extension View {
    /// Places a view in a box at (x, y) from the top-left of the enclosing ZStack,
    /// the way the Windows card positions its text.
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ alignment: Alignment = .leading) -> some View {
        frame(width: w, height: h, alignment: alignment).offset(x: x, y: y)
    }
}

/// A number that counts up while its value animates.
struct CountingText: View, Animatable {
    var value: Double
    let render: (Int) -> Text

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View { render(Int(value.rounded())) }
}

/// Reports whether the hosting window is on screen, so the card can replay its
/// animations each time it opens and stop the repeating ones when it's closed.
struct WindowVisibility: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> Probe { Probe(changed) }
    func updateNSView(_ view: Probe, context: Context) { view.changed = changed }

    final class Probe: NSView {
        var changed: (Bool) -> Void
        private var observer: NSObjectProtocol?
        private var last: Bool?

        init(_ changed: @escaping (Bool) -> Void) {
            self.changed = changed
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            if let window {
                observer = NotificationCenter.default.addObserver(
                    forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
                ) { [weak self] _ in self?.report() }
            }
            report()
        }

        private func report() {
            let visible = window?.occlusionState.contains(.visible) ?? false
            guard visible != last else { return }
            last = visible
            DispatchQueue.main.async { [weak self] in self?.changed(visible) }
        }
    }
}
