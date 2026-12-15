import SwiftUI
import ServiceManagement

struct MenuContent: View {
    var model: AppModel
    @State private var showQuit = false
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label { Text("Aerostat") } icon: { Image.appSymbol }.font(.headline)
            Text(model.summary).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            if let date = model.status.lastCheck {
                LabeledContent("Last check") { Text(date, style: .relative) }
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let date = model.status.lastUpdate {
                LabeledContent("Last update") { Text(date, style: .relative) }
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.configuration.records.isEmpty {
                Text("Connect Cloudflare and choose existing records in Settings.")
                    .foregroundStyle(.secondary).font(.callout)
            } else {
                ForEach(model.configuration.records.prefix(4)) { record in
                    HStack { Text(record.name).lineLimit(1); Spacer(); Text(record.type.rawValue).foregroundStyle(.secondary) }
                        .font(.caption).accessibilityElement(children: .combine)
                }
            }
            if model.needsSetup {
                // A launch opens no window, so first-run setup starts here.
                Button(action: showSettings) { Label("Set Up…", systemImage: "gearshape").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
            } else {
                Button { Task { await model.check() } } label: {
                    Label("Check Now", systemImage: "arrow.clockwise").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).disabled(model.isChecking || model.isSaving)
                .keyboardShortcut("r", modifiers: .command)
            }
            Divider()
            HStack {
                Button(action: showSettings) { Label("Settings…", systemImage: "gearshape") }.keyboardShortcut(",")
                Spacer()
                Button("Quit") { showQuit = true }
            }.buttonStyle(.borderless)
        }
        .padding(20).frame(width: 320)
        .confirmationDialog("Quit Aerostat?", isPresented: $showQuit, titleVisibility: .visible) {
            Button("Quit Aerostat") { NSApplication.shared.terminate(nil) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.registration == .enabled ? "Background updates remain enabled while you are logged in and your Mac is awake." : "Updates stop until you open Aerostat again.")
        }
    }

    /// Opens Settings in front of the app the person was using. The panel opens over any app,
    /// but a window Aerostat opens stays behind that app unless Aerostat comes forward too.
    private func showSettings() {
        openSettings()
        Task { await OwnBundle.comeForward() }
    }
}
