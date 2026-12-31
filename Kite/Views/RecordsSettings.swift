import SwiftUI
import KiteCore
import KiteEngine

struct RecordsSettings: View {
    var model: AppModel
    @State private var editing: RecordConfiguration?
    @State private var deleting: RecordConfiguration?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Existing DNS Records").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { editing = RecordConfiguration() } label: { Label("Add Record", systemImage: "plus") }
                    .keyboardShortcut("n")
            }
            if model.configuration.records.isEmpty {
                ContentUnavailableView("No Records Yet", systemImage: "network", description: Text("Add an existing A or AAAA record from Cloudflare."))
                    .frame(maxHeight: .infinity)
            } else {
                List(model.configuration.records) { record in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(record.name).fontWeight(.medium)
                            Group {
                                if record.enabled { Text("\(record.type.rawValue) · Enabled") }
                                else { Text("\(record.type.rawValue) · Disabled") }
                            }.foregroundStyle(.secondary).font(.caption)
                        }
                        Spacer()
                        Button("Edit") { editing = record }
                            .accessibilityLabel("Edit \(record.name)")
                        Button { deleting = record } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel("Remove \(record.name) configuration")
                            .help("Remove \(record.name) configuration")
                    }.padding(.vertical, 4)
                }
            }
        }.padding(12)
        .settingsHelp(.records)
        .sheet(item: $editing) { record in
            RecordEditor(record: record) { edited in try await model.trySaving(model.configuration.saving(edited)) }
        }
        .confirmationDialog("Remove this record from Kite?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Remove Configuration", role: .destructive) {
                guard let deleting else { return }
                var config = model.configuration; config.records.removeAll { $0.id == deleting.id }
                self.deleting = nil; Task { if await model.save(config) { announce("Changes saved.") } }
            }
        } message: { Text("The record stays in Cloudflare. Kite will stop updating it.") }
    }
}

private struct RecordEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var record: RecordConfiguration
    /// Throws, and the sheet stays open with what was typed, if the record can't be saved.
    var save: @MainActor (RecordConfiguration) async throws -> Void
    @State private var error: LocalizedStringResource?
    @State private var saving = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("DNS Record").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Form {
                TextField("Zone ID", text: $record.zoneID)
                TextField("DNS name", text: $record.name, prompt: Text("home.example.com"))
                Picker("Type", selection: $record.type) { ForEach(RecordType.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Toggle("Enable updates", isOn: $record.enabled)
            }
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            HStack {
                // At the bottom left, where a dialog's Help button goes.
                HelpLink { AppHelp.open(.records) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    saving = true
                    Task {
                        defer { saving = false }
                        do { try await save(record); dismiss(); announce("Changes saved.") }
                        catch {
                            let message = DDNSError(error).message
                            self.error = message; announce(message)
                        }
                    }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 460)
        .disabled(saving)
    }
}
