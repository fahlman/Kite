import SwiftUI

/// The Updates page in Settings, the same in every app that uses Sparkle. Change it only with the
/// shared guide it's copied from
/// (https://github.com/fahlman/AgentGuidelines/blob/main/guides/workflows/updates-page.md).
struct UpdatesPage: View {
    /// Sparkle's own saved choice, `automaticallyChecksForUpdates`. Setting it answers Sparkle's question.
    @Binding var checksAutomatically: Bool
    /// The app's name, as its menu shows it.
    let appName: String

    var body: some View {
        Form {
            Toggle(isOn: $checksAutomatically) {
                Text("Check for updates automatically")
                Text("Look for a new version of \(appName) once a day.")
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 450)
        .fixedSize(horizontal: false, vertical: true)
    }
}
