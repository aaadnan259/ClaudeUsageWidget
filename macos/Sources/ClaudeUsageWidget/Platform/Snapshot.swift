import AppKit
import SwiftUI
import UsageCore

/// `--snapshot <folder>`: renders the card with demo data to PNG files, to compare the
/// design with the Windows screenshots. Reads and sends nothing.
enum Snapshot {
    @MainActor
    static func write(to folder: URL) -> Int32 {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = UsageStore(demo: true)
        store.fillDemo()
        let shots: [(String, String, Bool, FetchStatus?)] = [
            ("rings", "rings", false, nil), ("bars", "bars", false, nil), ("settings", "rings", true, nil),
            ("setup", "rings", false, .setup), ("signin", "rings", false, .signin),
            ("expired", "rings", false, .expired), ("denied", "rings", false, .denied),
        ]
        for (name, view, settings, screen) in shots {
            if store.cardView != view { store.toggleCardView() }
            if let screen { store.showDemoScreen(screen) }
            for (suffix, scheme) in [("dark", ColorScheme.dark), ("light", ColorScheme.light)] {
                let card = CardView(store: store, snapshot: true, settingsInitiallyOpen: settings)
                    .environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 2
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { return 1 }
                let url = folder.appendingPathComponent("card-\(name)-\(suffix).png")
                do { try png.write(to: url) } catch { return 1 }
                print(url.path)
            }
        }
        return 0
    }
}
