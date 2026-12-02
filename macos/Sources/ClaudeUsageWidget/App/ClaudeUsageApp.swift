import SwiftUI
import UsageCore

/// Entry point. `--version` and `--diagnose` run without any UI.
@main
@MainActor
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--version") {
            print(AppInfo.version)
            return
        }
        if args.contains("--diagnose") {
            exit(Diagnostics.run())
        }
        ClaudeUsageApp.main()
    }
}

struct ClaudeUsageApp: App {
    @StateObject private var store: UsageStore

    init() {
        let s = UsageStore(demo: CommandLine.arguments.contains("--demo"))
        _store = StateObject(wrappedValue: s)
        s.start() // poll from launch, not from the first popover open
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
                .preferredColorScheme(store.settings.theme.colorScheme)
                .background(WindowAppearance(theme: store.settings.theme))
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: store)
        }
    }
}

/// What sits in the menu bar: the ring, then "57%" (and "· 22%" with the weekly option).
struct MenuBarLabel: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let m = store.model
        let five = m.row("five_hour")
        let week = m.row("seven_day")
        let pct = five.flatMap { $0.pending ? nil : $0.pct }
        HStack(spacing: 4) {
            Image(nsImage: MenuBarIcon.image(pct: pct, level: five?.level ?? .ok, fresh: m.fresh.state))
            if let five {
                if store.settings.menuBarShowsWeekly, let week {
                    Text("\(five.pctText) · \(week.pctText)").monospacedDigit()
                } else {
                    Text(five.pctText).monospacedDigit()
                }
            }
        }
    }
}
