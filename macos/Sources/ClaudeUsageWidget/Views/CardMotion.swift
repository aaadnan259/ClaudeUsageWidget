import AppKit
import SwiftUI

// The card's two repeating animations run in Core Animation: the render server moves
// them, so the app doesn't redraw while the card sits open. (Drawing them with a SwiftUI
// TimelineView cost about 15% of a CPU core on the Intel test Mac.)

/// A dot's halo, growing from 8 to 24 points across while fading out, every 1.8 s.
struct PulsingHalo: NSViewRepresentable {
    let color: Color

    func makeNSView(context: Context) -> HaloView { HaloView() }
    func updateNSView(_ view: HaloView, context: Context) { view.color = NSColor(color) }

    final class HaloView: NSView {
        private let circle = CALayer()
        var color = NSColor.clear { didSet { circle.backgroundColor = color.cgColor } }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(circle)
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            circle.bounds = CGRect(x: 0, y: 0, width: 24, height: 24)
            circle.cornerRadius = 12
            circle.position = CGPoint(x: bounds.midX, y: bounds.midY)
            CATransaction.commit()
            animate()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            animate()
        }

        private func animate() {
            guard window != nil, circle.animation(forKey: "halo") == nil else { return }
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 1.0 / 3
            grow.toValue = 1
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.7
            fade.toValue = 0
            let group = CAAnimationGroup()
            group.animations = [grow, fade]
            group.duration = 1.8
            group.repeatCount = .infinity
            group.isRemovedOnCompletion = false
            circle.add(group, forKey: "halo")
        }
    }
}

/// Fades its content between full and 55% on a 1.6 s cycle (a limit at 90% or more).
struct Pulsing<Content: View>: NSViewRepresentable {
    let content: Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let view = NSHostingView(rootView: content)
        view.wantsLayer = true
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.55
        pulse.duration = 0.8
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.isRemovedOnCompletion = false
        view.layer?.add(pulse, forKey: "pulse")
        return view
    }

    func updateNSView(_ view: NSHostingView<Content>, context: Context) { view.rootView = content }
}
