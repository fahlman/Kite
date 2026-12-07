import SwiftUI
import DDNSCore

struct RecordsSettings: View {
    var model: AppModel
    @State private var editing: RecordConfiguration?
    @State private var deleting: RecordConfiguration?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Existing DNS Records").font(.headline)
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
                        Button { deleting = record } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel("Remove \(record.name) configuration")
                    }.padding(.vertical, 4)
                }
            }
            Text("Aerostat updates record addresses only. It never creates or deletes records, or changes their TTL or proxy settings.")
                .font(.callout).foregroundStyle(.secondary)
        }.padding(12)
        .sheet(item: $editing) { record in
            RecordEditor(record: record) { saved in
                var config = model.configuration
                if let index = config.records.firstIndex(where: { $0.id == saved.id }) { config.records[index] = saved }
                else { config.records.append(saved) }
                Task { await model.save(config) }
            }
        }
        .confirmationDialog("Remove this record from Aerostat?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Remove Configuration", role: .destructive) {
                guard let deleting else { return }
                var config = model.configuration; config.records.removeAll { $0.id == deleting.id }
                self.deleting = nil; Task { await model.save(config) }
            }
        } message: { Text("The record stays in Cloudflare. Aerostat will stop updating it.") }
    }
}

private struct RecordEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var record: RecordConfiguration
    var save: (RecordConfiguration) -> Void
    @State private var error: LocalizedStringResource?
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("DNS Record").font(.title2.bold())
            Form {
                TextField("Zone ID", text: $record.zoneID)
                TextField("DNS name", text: $record.name, prompt: Text("home.example.com"))
                Picker("Type", selection: $record.type) { ForEach(RecordType.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Toggle("Enable updates", isOn: $record.enabled)
            }
            Text("Copy the zone ID from your domain’s overview in Cloudflare. The exact record must already exist.")
                .font(.callout).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do { save(try record.validated()); dismiss() }
                    catch { self.error = DDNSError(error).message }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 460)
    }
}
