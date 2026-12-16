import SwiftUI

@main
struct DDNSApp: App {
    @State private var model = AppModel()
    @State private var loginItem = LoginItem()
    init() {
        // AppKit, because SwiftUI's HelpLink opens Aerostat Help but can't register it.
        // macOS indexes a newly registered book in the background, which took about 20
        // seconds in fahlman/DDNS#11's runs, and a Help click before then doesn't reach its
        // topic. Registering at launch starts that work before anyone clicks.
        _ = NSHelpManager.shared.registerBooks(in: .main)
        let model = AppModel()
        _model = State(initialValue: model)
        Task { await model.start() }
    }
    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
                .task { await model.start(); await model.refresh() }
        } label: {
            Label { Text("Aerostat") } icon: { model.menuBarIcon }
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
                    if model.registration == .enabled { Text("Quit Aerostat; Keep Background On") }
                    else { Text("Quit Aerostat and Stop Updates") }
                }.keyboardShortcut("q")
            }
        }
    }
}
