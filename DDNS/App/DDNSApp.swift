import SwiftUI

@main
struct DDNSApp: App {
    @State private var model = AppModel()
    init() {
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
            SettingsView(model: model)
                .task { await model.start(); await model.refresh() }
        }
        .defaultLaunchBehavior(.presented)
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
