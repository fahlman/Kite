import SwiftUI

/// The menu bar panel, laid out like SwiftGuard's: a header with Help, then the status and
/// records, then commands in menu-style rows.
struct MenuContent: View {
    var model: AppModel
    var updater: AppUpdater
    @State private var showQuit = false
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label { Text("Kite") } icon: { Image.appSymbol.accessibilityHidden(true) }
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                HelpLink { AppHelp.open(.start) }
                    .accessibilityLabel("Kite Help")
                    .help("Kite Help")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Divider()
            if model.needsSetup {
                Text(model.summary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(.secondary)
                    .padding(12)
            } else {
                status
                Divider()
                ViewThatFits(in: .vertical) {
                    recordRows.fixedSize(horizontal: false, vertical: true)
                    ScrollView { recordRows }
                }
                .frame(maxHeight: 220)
            }
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                if model.needsSetup {
                    // A launch opens no window, so first-run setup starts here.
                    Button("Set Up…", action: showSettings)
                } else {
                    Button("Check Now") { Task { await model.check(); announce(model.summary) } }
                        .keyboardShortcut("r")
                        .disabled(model.isChecking || model.isSaving || !model.ready)
                }
                Button("Settings…", action: showSettings)
                    .keyboardShortcut(",")
                if updater.isOn {
                    // Every app of Ryan's uses these words. "Updates" elsewhere in Kite are DNS
                    // updates, so the help tag says which ones these are.
                    Button { updater.check() } label: {
                        if updater.hasNewVersion { Text("Update Kite…") } else { Text("Check for Updates…") }
                    }
                    .help("Look for a new version of Kite")
                    .disabled(!updater.canCheck)
                }
                Button("Quit Kite") { showQuit = true }
                    .keyboardShortcut("q")
            }
            .buttonStyle(MenuCommandRowStyle())
            .padding(6)
        }
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .confirmationDialog("Quit Kite?", isPresented: $showQuit, titleVisibility: .visible) {
            Button("Quit Kite") { NSApplication.shared.terminate(nil) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.helperChecks ? "Background updates remain enabled while you are logged in and your Mac is awake." : "Updates stop until you open Kite again.")
        }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.summary)
                .fontWeight(.medium)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                if let date = model.status.lastCheck {
                    LabeledContent("Last check") { Text(.currentDate, format: Self.elapsed(since: date)) }
                }
                if let date = model.status.lastUpdate {
                    LabeledContent("Last update") { Text(.currentDate, format: Self.elapsed(since: date)) }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(12)
    }

    private var recordRows: some View {
        VStack(spacing: 0) {
            ForEach(model.configuration.records) { record in
                HStack {
                    Text(record.name).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(record.type.rawValue).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }

    /// Whole minutes, hours or days, such as “2 minutes ago” or “yesterday”. The text updates
    /// while the panel is open but never counts seconds.
    private static func elapsed(since date: Date) -> SystemFormatStyle.DateReference {
        SystemFormatStyle.DateReference(to: date, allowedFields: [.day, .hour, .minute], maxFieldCount: 1)
    }

    /// Opens Settings in front of the app the person was using. The panel opens over any app,
    /// but a window Kite opens stays behind that app unless Kite comes forward too.
    private func showSettings() {
        openSettings()
        Task { await OwnBundle.comeForward() }
    }
}

/// A command as a whole-width row with its shortcut on the right, like a menu item.
/// Copied from SwiftGuard's panel so the two apps' panels match.
private struct MenuCommandRowStyle: PrimitiveButtonStyle {
    @Environment(\.keyboardShortcut) private var shortcut
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            HStack {
                configuration.label
                Spacer(minLength: 12)
                if let shortcut, shortcut.modifiers == .command {
                    Text(verbatim: "⌘" + shortcut.key.character.uppercased())
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }
}
