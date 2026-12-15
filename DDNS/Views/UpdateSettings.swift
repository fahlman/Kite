import SwiftUI
import DDNSCore

struct UpdateSettings: View {
    var model: AppModel
    @State private var draft = Configuration()
    @State private var restrict = false
    var body: some View {
        Form {
            Section("Schedule") {
                TextField("Check interval (seconds)", value: $draft.updateIntervalSeconds, format: .number)
                Text("Between 60 seconds and 24 hours. Missed checks are combined when your Mac wakes.").font(.caption).foregroundStyle(.secondary)
                Toggle("Keep updating when Aerostat is closed", isOn: $draft.backgroundUpdatesRequested)
                Text(model.helperMessage).font(.callout).foregroundStyle(.secondary)
                if model.registration == .requiresApproval {
                    Button("Open Login Items Settings") { model.openLoginItems() }
                }
            }
            Section("Connection") {
                Picker("Update on", selection: $restrict) {
                    Text("Follow current connection").tag(false)
                    Text("Designated network only").tag(true)
                }
                if restrict {
                    if case .designated(let binding) = draft.networkPolicy {
                        LabeledContent("Designated network") {
                            switch binding.kind {
                            case .wifi: Text("Wi-Fi")
                            case .ethernet: Text("Ethernet")
                            }
                        }
                    } else { Text("Choose your current network before saving.").foregroundStyle(.secondary) }
                    Button("Use Current Network") { Task { await model.identifyNetwork(); if let binding = model.currentNetwork { draft.networkPolicy = .designated(binding) } } }
                    Text("Updates run only on the connection and router you chose. Unknown or ambiguous connections pause updates. If you replace your router, choose the network again.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Addresses follow macOS routing, including a VPN or proxy. This Mac’s observed IPv6 address does not identify another device on your network.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Preview") {
                Toggle("Dry run — preview changes without updating DNS", isOn: $draft.dryRun)
            }
            HStack {
                Spacer()
                Button("Save Changes") {
                    if !restrict { draft.networkPolicy = .followCurrent }
                    if restrict, case .followCurrent = draft.networkPolicy { model.errorMessage = "Choose an identifiable network first."; return }
                    Task { await model.save(draft) }
                }.keyboardShortcut("s")
            }
        }.formStyle(.grouped)
        .onAppear { reset() }
        .onChange(of: model.configuration.revision) { reset() }
    }
    private func reset() {
        draft = model.configuration
        if case .designated = draft.networkPolicy { restrict = true } else { restrict = false }
    }
}
