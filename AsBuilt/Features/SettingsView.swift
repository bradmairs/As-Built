import AsBuiltCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var iCloud = Store.iCloudEnabled
    @State private var confirmingDemoRemoval = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        Form {
            Section {
                Toggle("Sync with iCloud", isOn: $iCloud)
                    .onChange(of: iCloud) { _, on in Store.iCloudEnabled = on }
            } header: {
                Text("Storage")
            } footer: {
                Text("Your archive lives on this device and, with sync on, in your own private iCloud, so your iPhone, iPad and Mac share it. There's no As-Built account or server. Changing this takes effect next time As-Built opens.")
            }

            Section("Filing") {
                Stepper("Match photos within \(Int(store.archive.settings.matchRadiusMeters)) m",
                        value: Binding(get: { store.archive.settings.matchRadiusMeters },
                                       set: { v in store.change { $0.settings.matchRadiusMeters = v } }),
                        in: 25...5000, step: 25)
                Stepper("Keep the Trash \(store.archive.settings.trashRetentionDays) days",
                        value: Binding(get: { store.archive.settings.trashRetentionDays },
                                       set: { v in store.change { $0.settings.trashRetentionDays = v } }),
                        in: 1...365)
            }

            Section("Export") {
                csvLink("Assets (CSV)", "Assets.csv", CSV.assets(store.archive))
                csvLink("Photos and videos (CSV)", "Photos.csv", CSV.media(store.archive))
                csvLink("Drawings (CSV)", "Drawings.csv", CSV.drawings(store.archive))
            }

            Section {
                if store.hasDemo {
                    Button("Remove the demo archive", role: .destructive) { confirmingDemoRemoval = true }
                } else {
                    Button("Add the demo archive") { store.loadDemo() }
                }
            } header: {
                Text("Demo")
            } footer: {
                Text("A few sample assets, photos and drawings to try As-Built with. Removing them leaves your own things alone.")
            }

            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("Privacy", value: "Data Not Collected")
                Link("Source code", destination: URL(string: "https://github.com/bradmairs/As-Built")!)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .confirmationDialog("Remove the demo archive?", isPresented: $confirmingDemoRemoval) {
            Button("Remove", role: .destructive) { store.removeDemo() }
        }
    }

    private func csvLink(_ title: String, _ name: String, _ text: String) -> some View {
        ShareLink(item: CSVFile(name: name, text: text), preview: SharePreview(name)) {
            Label(title, systemImage: "tablecells")
        }
    }
}

struct CSVFile: Transferable {
    let name: String
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url)
            return SentTransferredFile(url)
        }
    }
}
