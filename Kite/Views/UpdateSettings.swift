import SwiftUI
import KiteCore
import KiteEngine

struct UpdateSettings: View {
    var model: AppModel
    var loginItem: LoginItem
    var updater: AppUpdater
    @Environment(\.scenePhase) private var scenePhase
    @Binding var edits: UpdateEdits
    var body: some View {
        Form {
            // Apply at once, outside Save Changes: macOS and Sparkle keep these settings, not the
            // configuration.
            Section {
                Toggle(isOn: Binding(
                    // A registration waiting for approval can still be turned off here.
                    get: { loginItem.state == .on || loginItem.state == .needsApproval },
                    set: { opens in
                        Task {
                            await loginItem.setOpensAtLogin(opens)
                            if opens, loginItem.state == .needsApproval { announce("Allow Kite in Login Items to finish turning this on.") }
                        }
                    }
                )) {
                    Text("Open at Login")
                    Text("Show Kite in the menu bar when you log in to your Mac.")
                }
                .accessibilityValue(Text("Status unavailable"), isEnabled: loginItem.state == .unavailable)
                .disabled(loginItem.isChanging)
                .onChange(of: loginItem.changeFailed) { _, failed in
                    if failed { announce("macOS couldn’t confirm the change to Open at Login.") }
                }
                if loginItem.changeFailed {
                    Text("macOS couldn’t confirm the change to Open at Login.").font(.callout).foregroundStyle(.secondary)
                } else if loginItem.state == .unavailable {
                    Text("macOS can’t tell whether Kite opens at login.").font(.callout).foregroundStyle(.secondary)
                }
                if loginItem.state == .needsApproval {
                    Text("Allow Kite in Login Items to finish turning this on.").font(.callout).foregroundStyle(.secondary)
                    Button("Open Login Items Settings") { model.openLoginItems() }
                }
                if updater.isOn {
                    Toggle(isOn: Binding(get: { updater.checksAutomatically }, set: { updater.setChecksAutomatically($0) })) {
                        // The same words in every app of Ryan's. The second line says which
                        // updates, because the rest of this tab is about DNS updates.
                        Text("Check for updates automatically")
                        Text("Look for a new version of Kite once a day.")
                    }
                }
            }
            Section("Schedule") {
                TextField("Check interval (seconds)", text: $edits.interval)
                Toggle("Keep updating when Kite is closed", isOn: $edits.backgroundUpdatesRequested)
                Text(model.helperMessage).font(.callout).foregroundStyle(.secondary)
                if model.registration == .requiresApproval {
                    Button("Open Login Items Settings") { model.openLoginItems() }
                }
            }
            Section("Connection") {
                Picker("Update on", selection: $edits.restrictsNetwork) {
                    Text("Follow current connection").tag(false)
                    Text("Designated network only").tag(true)
                }
                if edits.restrictsNetwork {
                    if let network = edits.network {
                        LabeledContent("Designated network") {
                            Text(network.kind.name)
                        }
                    } else { Text("Choose your current network before saving.").foregroundStyle(.secondary) }
                    Button("Use Current Network") {
                        Task {
                            guard let binding = await model.identifyNetwork() else { return }
                            edits.network = binding
                            announce(binding.kind.name)
                        }
                    }
                }
            }
            Section("Preview") {
                Toggle("Dry run — preview changes without updating DNS", isOn: $edits.dryRun)
            }
            HStack {
                Spacer()
                Button("Save Changes") {
                    guard let settings = edits.applied(to: model.configuration) else { model.errorMessage = "Choose an identifiable network first."; return }
                    Task {
                        guard await model.save(settings) else { return }
                        // Shows what was saved, such as the interval with the region's separators.
                        edits = UpdateEdits(model.configuration)
                        // The line under the switch says these too, but this answers the click.
                        if model.helperRefused { model.errorMessage = model.helperMessage }
                        else if model.registration == .requiresApproval { announce(model.helperMessage) }
                        else { announce("Changes saved.") }
                    }
                }.keyboardShortcut("s")
            }
        }.formStyle(.grouped)
        .settingsHelp(.updates)
        .onAppear { loginItem.refresh() }
        // Someone may have changed Open at Login in System Settings meanwhile.
        .onChange(of: scenePhase) { _, phase in if phase == .active { loginItem.refresh() } }
    }
}
