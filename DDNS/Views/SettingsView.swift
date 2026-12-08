import SwiftUI
import DDNSCore

struct SettingsView: View {
    @Bindable var model: AppModel
    var loginItem: LoginItem
    var body: some View {
        TabView {
            CloudflareSettings(model: model).tabItem { Label("Cloudflare", systemImage: "key") }
            RecordsSettings(model: model).tabItem { Label("DNS Records", systemImage: "list.bullet.rectangle") }
            UpdateSettings(model: model, loginItem: loginItem).tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
            DiagnosticsSettings(model: model).tabItem { Label("Diagnostics", systemImage: "waveform.path.ecg") }
        }
        .padding(16).frame(width: 640, height: 520)
        .disabled(model.isSaving)
        .alert("Aerostat", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: { if let message = model.errorMessage { Text(message) } }
    }
}

private struct CloudflareSettings: View {
    var model: AppModel
    @State private var token = ""
    @State private var remove = false
    var body: some View {
        Form {
            Section("Cloudflare API Token") {
                Label(model.tokenPresent ? "Token saved in Keychain" : "No token saved", systemImage: model.tokenPresent ? "key.fill" : "key")
                SecureField(model.tokenPresent ? "Replacement token" : "API token", text: $token)
                    .textContentType(.password)
                HStack {
                    Button(model.tokenPresent ? "Replace Token" : "Save Token") {
                        let value = token.trimmingCharacters(in: .whitespacesAndNewlines)
                        token = ""
                        Task { await model.save(model.configuration, token: value) }
                    }.disabled(token.isEmpty)
                    Button("Test Saved Token") { Task { await model.testToken() } }
                        .disabled(!model.tokenPresent || model.isChecking)
                    Spacer()
                    Button("Remove…", role: .destructive) { remove = true }.disabled(!model.tokenPresent)
                }
                if let message = model.tokenTestMessage { Text(message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
            }
            Section {
                // Say what Aerostat needs, in its own words, and leave the steps to Cloudflare's guide:
                // Cloudflare changes its screens, and repeating them here would go out of date (fahlman/DDNS#8).
                Text("Aerostat needs a token that can edit DNS records, limited to the zones you want it to update. Your token stays in this Mac’s Keychain.")
                HStack {
                    Link("Create a Cloudflare API token", destination: URL(string: "https://dash.cloudflare.com/profile/api-tokens")!)
                    Spacer()
                    HelpLink(destination: URL(string: "https://developers.cloudflare.com/fundamentals/api/get-started/create-token/")!)
                        .help("Open Cloudflare’s guide to creating API tokens")
                }
                Text("Testing checks token validity and access to your records. It does not change DNS or prove editing permission.")
            }.font(.callout)
            Section("Privacy") {
                Text("Aerostat contacts Cloudflare to read and update your selected records and ipify to discover this Mac’s public addresses. No analytics or iCloud sync.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
        .confirmationDialog("Remove the saved token?", isPresented: $remove, titleVisibility: .visible) {
            Button("Remove Token", role: .destructive) { Task { await model.save(model.configuration, removeToken: true) } }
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
                if let date = model.status.cooldownUntil, date > Date() { LabeledContent("Waiting until", value: date.formatted()) }
                Toggle("Show observed public addresses", isOn: $showAddresses)
            }
            Section("Records") {
                if model.status.outcomes.isEmpty { Text("No record results yet.").foregroundStyle(.secondary) }
                ForEach(model.status.outcomes) { outcome in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.configuration.records.first { $0.id == outcome.id }?.name ?? "Removed record").fontWeight(.medium)
                        Text(outcome.result.message).foregroundStyle(outcome.kind == .failed ? .red : .secondary)
                        if showAddresses, let address = outcome.address { Text(address).monospaced().textSelection(.enabled) }
                    }.accessibilityElement(children: .combine)
                }
            }
            Button("Refresh Status") { Task { await model.refresh() } }
        }.formStyle(.grouped)
    }
}
