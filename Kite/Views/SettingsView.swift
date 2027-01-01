import SwiftUI
import KiteCore
import KiteEngine

struct SettingsView: View {
    @Bindable var model: AppModel
    var loginItem: LoginItem
    var updater: AppUpdater
    /// The General tab's unsaved changes. The window keeps them, because the tab appears anew each time
    /// someone comes back to it from another.
    @State private var edits = UpdateEdits(Configuration())
    var body: some View {
        TabView {
            Tab("Cloudflare", systemImage: "key") { settingsPage(CloudflareSettings(model: model)) }
            Tab("DNS Records", systemImage: "list.bullet.rectangle") { settingsPage(RecordsSettings(model: model)) }
            Tab("General", systemImage: "gearshape") {
                settingsPage(GeneralSettings(model: model, loginItem: loginItem, edits: $edits))
            }
            Tab("Diagnostics", systemImage: "waveform.path.ecg") { settingsPage(DiagnosticsSettings(model: model)) }
            // Always last, with nothing of Kite's own on it, as in every app that uses Sparkle.
            if updater.isOn {
                Tab("Updates", systemImage: "arrow.down.circle") {
                    UpdatesPage(checksAutomatically: Binding(get: { updater.checksAutomatically }, set: { updater.setChecksAutomatically($0) }),
                                appName: "Kite")
                }
            }
        }
        .onAppear { edits = UpdateEdits(model.configuration) }
        // Unsaved changes give way only when the settings they're about have changed, not when a record
        // or a token was saved.
        .onChange(of: model.configuration) { old, new in
            let saved = UpdateEdits(new)
            if UpdateEdits(old) != saved { edits = saved }
        }
        .alert("Kite", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: { if let message = model.errorMessage { Text(message) } }
    }

    /// A page about Kite's own settings. They wait until Kite has read them, and while it saves.
    private func settingsPage(_ page: some View) -> some View {
        page.padding(16).frame(width: 640, height: 520)
            .disabled(model.isSaving || !model.ready)
    }
}

extension View {
    /// Puts a Help button for a Settings tab at the tab's bottom right, where System Settings
    /// puts its own. Explanations live in Kite Help, so Settings holds settings and status.
    func settingsHelp(_ page: HelpPage) -> some View {
        VStack(spacing: 0) {
            self
            HStack {
                Spacer()
                HelpLink { AppHelp.open(page) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }
}

private struct CloudflareSettings: View {
    var model: AppModel
    @State private var token = ""
    @State private var remove = false
    private var tokenState: LocalizedStringResource { model.tokenPresent ? "Token saved in Keychain" : "No token saved" }
    var body: some View {
        Form {
            Section("Cloudflare API Token") {
                Label(tokenState, systemImage: model.tokenPresent ? "key.fill" : "key")
                SecureField(model.tokenPresent ? "Replacement token" : "API token", text: $token)
                    .textContentType(.password)
                HStack {
                    Button(model.tokenPresent ? "Replace Token" : "Save Token") {
                        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
                        // Cloudflare shows a token only once, so it stays here if it couldn't be saved.
                        Task { if await model.save(model.configuration, token: value) { token = ""; announce(tokenState) } }
                    }.disabled(token.isEmpty)
                    Button("Test Saved Token") {
                        Task {
                            await model.testToken()
                            if let message = model.tokenTestMessage { announce(message) }
                        }
                    }
                        .disabled(!model.tokenPresent || model.isChecking)
                    Spacer()
                    Button("Remove…", role: .destructive) { remove = true }.disabled(!model.tokenPresent)
                }
                if let message = model.tokenTestMessage { Text(message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
            }
            Section {
                Link("Create a Cloudflare API token", destination: URL(string: "https://dash.cloudflare.com/profile/api-tokens")!)
            }
        }.formStyle(.grouped)
        .settingsHelp(.cloudflare)
        .confirmationDialog("Remove the saved token?", isPresented: $remove, titleVisibility: .visible) {
            Button("Remove Token", role: .destructive) {
                Task { if await model.save(model.configuration, removeToken: true) { announce(tokenState) } }
            }
        } message: { Text("Updates stop until you save another token. Your DNS records stay unchanged.") }
    }
}

private struct DiagnosticsSettings: View {
    var model: AppModel
    @AppStorage("showObservedAddresses") private var showAddresses = false
    var body: some View {
        Form {
            Section("Latest Check") {
                Text(model.summary).textSelection(.enabled)
                if model.isHistorical { Label("Saved results are historical", systemImage: "clock").foregroundStyle(.secondary) }
                if let date = model.status.lastCheck { LabeledContent("Checked", value: date.formatted()) }
                if let date = model.status.lastSuccessfulCheck { LabeledContent("Last successful check", value: date.formatted()) }
                if let date = model.status.lastUpdate { LabeledContent("Last actual update", value: date.formatted()) }
                if let date = model.status.serviceWait(for: model.configuration) { LabeledContent("Waiting until", value: date.formatted()) }
                Toggle("Show observed public addresses", isOn: $showAddresses)
            }
            Section("Records") {
                if model.status.outcomes.isEmpty { Text("No record results yet.").foregroundStyle(.secondary) }
                ForEach(model.status.outcomes) { outcome in
                    VStack(alignment: .leading, spacing: 4) {
                        Group {
                            if let record = model.configuration.records.first(where: { $0.id == outcome.id }) { Text(record.name) }
                            else { Text("Removed record") }
                        }.fontWeight(.medium)
                        Text(outcome.result.message).foregroundStyle(outcome.kind == .failed ? .red : .secondary)
                        if showAddresses, let address = outcome.address { Text(address).monospaced().textSelection(.enabled) }
                    }.accessibilityElement(children: .combine)
                }
            }
            Button("Refresh Status") { Task { await model.refresh(); announce(model.summary) } }
        }.formStyle(.grouped)
        .settingsHelp(.diagnostics)
    }
}
