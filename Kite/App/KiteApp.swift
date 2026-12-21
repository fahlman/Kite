import SwiftUI

@main
struct KiteApp: App {
    @State private var model = AppModel()
    @State private var loginItem = LoginItem()
    /// Kept for as long as Kite runs, because Sparkle stops with it.
    private let updater = AppUpdater()
    init() {
        // Before any Help click, so Help can find the book by name (AppHelp).
        AppHelp.register()
        let model = AppModel()
        _model = State(initialValue: model)
        Task { await model.start() }
    }
    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model, updater: updater)
                .task { await model.start(); await model.refresh() }
        } label: {
            Label { Text("Kite") } icon: { model.menuBarIcon }
        }
        .menuBarExtraStyle(.window)
        Settings {
            SettingsView(model: model, loginItem: loginItem)
                .task { await model.start(); await model.refresh() }
        }
        // A launch shows only the menu bar item. Settings opens from the panel, never by
        // itself at launch or from a previous session's windows.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appTermination) {
                Button { NSApplication.shared.terminate(nil) } label: {
                    if model.registration == .enabled { Text("Quit Kite; Keep Background On") }
                    else { Text("Quit Kite and Stop Updates") }
                }.keyboardShortcut("q")
            }
        }
    }
}
