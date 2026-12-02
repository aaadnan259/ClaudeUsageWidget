import SwiftUI
import UsageCore

struct SettingsView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        Form {
            Section("Menu bar") {
                Toggle("Show weekly % next to the session %", isOn: binding(\.menuBarShowsWeekly))
            }
            Section("Data") {
                Picker("Refresh every", selection: binding(\.limitsRefreshSeconds)) {
                    ForEach(AppSettings.refreshChoices, id: \.self) { s in
                        Text(s < 120 ? "\(s) seconds" : "\(s / 60) minutes").tag(s)
                    }
                }
                Toggle("Show per-model weekly limits", isOn: binding(\.showModelLimits))
            }
            Section("Appearance") {
                Picker("Theme", selection: binding(\.theme)) {
                    Text("Dark").tag(AppSettings.Theme.dark)
                    Text("Light").tag(AppSettings.Theme.light)
                    Text("Match System").tag(AppSettings.Theme.auto)
                }
            }
            Section("Sign-in") {
                LabeledContent("Claude Code sign-in", value: signInText)
                Text("The widget reads Claude Code's existing sign-in and never changes it. If it has expired, run `claude` in Terminal; Claude Code renews it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Version", value: AppInfo.version + (store.demo ? " (demo)" : ""))
                Button("Open Data Folder") { NSWorkspace.shared.open(Paths.dataDir) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .background(WindowAppearance(theme: store.settings.theme))
    }

    private var signInText: String {
        if store.demo { return "Demo data" }
        switch store.model.status {
        case .signin: return "Not found"
        case .expired: return "Expired"
        default: return store.credentialSource == .none ? "—" : "Found in \(store.credentialSource.rawValue)"
        }
    }

    private func binding<T: Equatable>(_ kp: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: kp] }, set: { v in store.update { $0[keyPath: kp] = v } })
    }
}
