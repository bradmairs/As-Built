import AsBuiltCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @State private var showingTour = false
    @Environment(Store.self) private var store
    @State private var iCloud = Store.iCloudEnabled
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @State private var confirmingDemoRemoval = false
    @State private var showingPaywall = false
    @State private var choosingFolder = false
    @Environment(ProStore.self) private var pro
    #if os(macOS)
    @Environment(FolderWatcher.self) private var watcher
    #endif

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        GlassForm {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            } header: {
                Text("Appearance")
            } footer: {
                Text("Automatic follows this device's light and dark setting.")
            }

            Section {
                Toggle("Sync with iCloud", isOn: $iCloud)
                    .onChange(of: iCloud) { _, on in Store.iCloudEnabled = on }
            } header: {
                Text("Storage")
            } footer: {
                Text("Your archive lives on this device and, with sync on, in your own private iCloud, so your iPhone, iPad and Mac share it. There's no As-Built account or server. Changing this takes effect next time As-Built opens.")
            }

            Section {
                if pro.isPro {
                    Label(pro.forTesters ? "Pro, unlocked for testing" : "Pro is unlocked", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    Button { showingPaywall = true } label: { Label("Get As-Built Pro", systemImage: "star.circle") }
                }
                if pro.canTestUnlock { ProTestSwitch() }
                NavigationLink { AssistantSettingsView() } label: { Label(assistant: "As-Built Assistant") }
            } header: {
                Text("Pro")
            }

            Section {
                Toggle("Tag photos and videos automatically", isOn: Binding(get: { AutoTagger.shared.enabled }, set: { AutoTagger.shared.enabled = $0 }))
                if AutoTagger.shared.left > 0 {
                    LabeledContent("Looking through your photos", value: "\(AutoTagger.shared.left) to go").foregroundStyle(.secondary)
                }
            } header: {
                Text("Tags")
            } footer: {
                Text("Adds tags for what's in each picture, like Pipe, Reservoir or Bridge, and for words on signs and nameplates. It's done on this device, and nothing is sent. A tag you remove isn't put back. As-Built Assistant (Pro) recognises much more.")
            }

            #if os(macOS)
            Section {
                if let folder = watcher.folder {
                    LabeledContent("Watching", value: folder.path)
                    Toggle("Import other files too", isOn: Binding(get: { watcher.includeFiles }, set: { watcher.includeFiles = $0 }))
                    if let last = watcher.lastLook {
                        Text("Last looked \(Format.dateTime(last)): \(watcher.lastCount) added").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(watcher.looking ? "Looking…" : "Look now") { Task { await watcher.look(store: store) } }
                        .disabled(watcher.looking || !pro.isPro)
                    Button("Stop watching", role: .destructive) { watcher.stop() }
                } else if pro.isPro {
                    Button("Choose a folder to watch…") { choosingFolder = true }
                } else {
                    ProLock(feature: .folderWatch)
                }
            } header: {
                Text("Watched folder")
            } footer: {
                Text("New photos and videos in the folder (and the folders inside it) are added every few minutes while As-Built is open, filed by location or folder name.")
            }
            #endif

            RemindersSection()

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

            Section {
                ImportAssetsButton()
            } header: {
                Text("Import")
            } footer: {
                Text("A CSV with a name column, and any of type, parent, address, lat and lon (or latitude and longitude), description or notes, and inspection_interval_days. An asset with the same name is updated; types are matched by name. The Engineering Archive's asset export and As-Built's own both work.")
            }

            Section {
                csvLink("Assets (CSV)", "Assets.csv", CSV.assets(store.archive))
                csvLink("Photos and videos (CSV)", "Photos.csv", CSV.media(store.archive))
                csvLink("Drawings (CSV)", "Drawings.csv", CSV.drawings(store.archive))
                csvLink("Files (CSV)", "Files.csv", CSV.files(store.archive))
                csvLink("Inspections (CSV)", "Inspections.csv", CSV.inspections(store.archive))
                ExportArchiveButton()
                RestoreArchiveButton()
            } header: {
                Text("Export")
            } footer: {
                Text("The whole archive as one zip: the registers, and every photo, video and file in a folder for its asset. Keep it as a backup: Restore puts back anything in it that's missing here, and never changes what is here.")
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
                LabeledContent { Text(version) } label: {
                    HStack(spacing: 10) { LogoMark(size: 32); Text("Version") }
                }
                NavigationLink("What's new") { WhatsNewLog() }
                Button("Take the tour") { showingTour = true }
                LabeledContent("Privacy", value: "Data Not Collected")
                Link("Source code", destination: URL(string: "https://github.com/bradmairs/As-Built")!)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .sheet(isPresented: $showingTour) { TourSheet() }
        .sheet(isPresented: $showingPaywall) { PaywallView() }
        #if os(macOS)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                watcher.watch(url)
                Task { await watcher.look(store: store) }
            }
        }
        #endif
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

/// Imports assets from a CSV file (0.6, the web app's "Import CSV"), then says what it did. Its own view, so its file
/// importer doesn't clash with Settings' other one.
struct ImportAssetsButton: View {
    @Environment(Store.self) private var store
    @State private var choosing = false
    @State private var result: AssetImport?
    @State private var failed = false

    var body: some View {
        Button { choosing = true } label: { Label("Import assets from CSV…", systemImage: "square.and.arrow.down") }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText]) { picked in
                guard case .success(let url) = picked else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url),
                      let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) else {
                    failed = true
                    return
                }
                var outcome = AssetImport()
                store.change { outcome = $0.importAssets(csv: text) }
                result = outcome
            }
            .alert("Assets imported", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } }), presenting: result) { _ in
                Button("OK") {}
            } message: { r in
                Text(summary(r))
            }
            .alert("Couldn't read that file", isPresented: $failed) { Button("OK") {} } message: {
                Text("Choose a CSV file saved as text (UTF-8).")
            }
    }

    private func summary(_ r: AssetImport) -> String {
        var lines = [String(localized: "\(r.created) added, \(r.updated) updated.")]
        if !r.warnings.isEmpty {
            lines.append("")
            lines.append(contentsOf: r.warnings.prefix(8))
            if r.warnings.count > 8 { lines.append(String(localized: "…and \(r.warnings.count - 8) more.")) }
        }
        return lines.joined(separator: "\n")
    }
}

/// The whole archive as one zip (0.7), written a file at a time to a temporary file so it needn't fit in memory, then
/// saved where the person chooses.
struct ExportArchiveButton: View {
    @Environment(Store.self) private var store
    @State private var making = false
    @State private var made: URLDocument?
    @State private var problem: String?

    var body: some View {
        Button(action: make) {
            HStack {
                Label(making ? "Making the zip…" : "Everything (zip)", systemImage: "doc.zipper")
                if making { Spacer(); ProgressView() }
            }
        }
        .disabled(making)
        .fileExporter(isPresented: Binding(get: { made != nil }, set: { if !$0 { made = nil } }), document: made,
                      contentType: .zip, defaultFilename: made?.url.lastPathComponent ?? "As-Built.zip") { _ in
            if let url = made?.url { try? FileManager.default.removeItem(at: url) }
            made = nil
        }
        if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
    }

    private func make() {
        making = true
        problem = nil
        Task { @MainActor in
            defer { making = false }
            await Task.yield()  // let the button show it's working first
            let day = Date().formatted(.iso8601.year().month().day())
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("As-Built \(day).zip")
            do {
                let missing = try write(to: url)
                if missing > 0 {
                    problem = String(localized: "\(missing) photos or files aren't on this device yet, so they're not in this zip. Wait for iCloud to finish, then export again.")
                }
                made = URLDocument(url: url)
            } catch {
                try? FileManager.default.removeItem(at: url)
                problem = String(localized: "Couldn't make the zip: \(error.localizedDescription)")
            }
        }
    }

    /// Writes the zip, and says how many photos and files it had to leave out because their bytes aren't here.
    private func write(to url: URL) throws -> Int {
        let plan = store.archive.exportPlanAll()
        try Data().write(to: url)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var zip = Zip.Writer { try handle.write(contentsOf: $0) }
        var missing = 0
        var names: [ID: String] = [:]
        for c in plan.csv { try zip.add(c.name, Data(c.text.utf8)) }
        for e in plan.entries {
            try autoreleasepool {
                if let data = store.data(for: e.id) { try zip.add(e.name, data, modified: e.modified); names[e.id] = e.name } else { missing += 1 }
            }
        }
        try zip.add(Backup.fileName, try Backup(of: store.archive, names: names).data())
        try zip.finish()
        return missing
    }
}

/// Puts back what's in an "Everything" zip and missing here (0.13).
struct RestoreArchiveButton: View {
    @Environment(Store.self) private var store
    @State private var choosing = false
    @State private var working = false
    @State private var progress = 0.0
    @State private var outcome: String?

    var body: some View {
        Button { choosing = true } label: {
            HStack {
                Label(working ? "Restoring…" : "Restore from a zip", systemImage: "arrow.counterclockwise")
                if working { Spacer(); ProgressView(value: progress).frame(maxWidth: 120) }
            }
        }
        .disabled(working)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip]) { result in
            guard case .success(let url) = result else { return }
            working = true
            outcome = nil
            progress = 0
            Task {
                outcome = await Importer(store: store).restore(from: url) { progress = $0 }
                working = false
            }
        }
        if let outcome { Text(outcome).font(.caption).foregroundStyle(.secondary) }
    }
}

/// A file already on disk, handed to the Save dialog without reading it into memory.
struct URLDocument: SwiftUI.FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }
    var url: URL
    init(url: URL) { self.url = url }
    init(configuration: ReadConfiguration) throws { throw CocoaError(.featureUnsupported) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { try FileWrapper(url: url) }
}

/// Notifications when inspections are due (0.12).
private struct RemindersSection: View {
    @Environment(Store.self) private var store
    @AppStorage(Reminders.enabledKey) private var on = false
    @State private var refused = false

    var body: some View {
        Section {
            Toggle("Tell me when inspections are due", isOn: Binding(get: { on }, set: set))
            if refused {
                Text("Notifications for As-Built are turned off. Allow them in this device's settings, then turn this on.")
                    .font(.caption).foregroundStyle(.orange)
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("A notification on this device at 9 in the morning of the day an inspection falls due, once for each. Made here; nothing is sent anywhere.")
        }
    }

    private func set(_ wanted: Bool) {
        on = wanted
        refused = false
        if !wanted { Reminders.shared.turnOff(); return }
        Task {
            if await !Reminders.shared.turnOn(store.archive) { on = false; refused = true }
        }
    }
}
