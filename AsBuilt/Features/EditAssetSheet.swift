import SwiftUI

/// Edit an asset's details, as on the web asset page (admins). PATCH /api/assets/:id sends only what changed.
struct EditAssetSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let asset: Asset
    let onSaved: (Asset) -> Void
    let onDeleted: () -> Void

    @State private var types: [AssetType] = []
    @State private var name = ""
    @State private var typeId: String?
    @State private var parent: AssetRef?
    @State private var description = ""
    @State private var address = ""
    @State private var inspect = false
    @State private var interval = 365
    @State private var moveHere = false
    @State private var pickingParent = false
    @State private var confirmDelete = false
    @State private var action = Action()
    @State private var locator = Locator()

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Type", selection: $typeId) {
                    Text("None").tag(String?.none)
                    ForEach(types) { Text($0.label).tag(String?.some($0.id)) }
                }
                LabeledContent("Part of") {
                    Button(parent?.name ?? "Nothing") { pickingParent = true }
                }
                TextField("Address", text: $address)
                TextField("Description", text: $description, axis: .vertical).lineLimit(3...8)
                Section("Inspections") {
                    Toggle("Inspect regularly", isOn: $inspect)
                    if inspect { Stepper("Every \(interval) days", value: $interval, in: 1...3650, step: interval < 30 ? 1 : 30) }
                }
                Section {
                    Toggle("Move the pin to where I am", isOn: $moveHere)
                } footer: {
                    if let lat = asset.lat, let lon = asset.lon {
                        Text(String(format: "Now at %.5f, %.5f", lat, lon))
                    }
                }
                Section {
                    Button("Delete asset", role: .destructive) { confirmDelete = true }
                } footer: {
                    Text("It goes to the Trash; its photos and files stay in the archive, unassigned.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit asset")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || action.running)
                }
            }
            .sheet(isPresented: $pickingParent) {
                AssetPickerSheet(current: parent?.id) { picked in
                    parent = picked.flatMap { $0.id == asset.id ? nil : AssetRef(id: $0.id, name: $0.name) }
                }
            }
            .confirmationDialog("Delete \(asset.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    action.run {
                        try await model.client?.deleteAsset(asset.id)
                        model.changed()
                        dismiss()
                        onDeleted()
                    }
                }
            }
            .errorAlert(action)
            .task {
                types = (try? await model.client?.assetTypes()) ?? []
            }
            .onAppear {
                name = asset.name
                typeId = asset.assetTypeId
                parent = asset.parent
                description = asset.description ?? ""
                address = asset.address ?? ""
                inspect = asset.inspectionIntervalDays != nil
                interval = asset.inspectionIntervalDays ?? 365
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 520)
        #endif
    }

    private func save() {
        action.run {
            var body: [String: Any] = [:]
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            if trimmed != asset.name { body["name"] = trimmed }
            if typeId != asset.assetTypeId { body["assetTypeId"] = typeId.map { $0 as Any } ?? NSNull() }
            if parent?.id != asset.parentId { body["parentId"] = parent.map { $0.id as Any } ?? NSNull() }
            if description != (asset.description ?? "") { body["description"] = description.isEmpty ? NSNull() : description }
            if address != (asset.address ?? "") { body["address"] = address.isEmpty ? NSNull() : address }
            let days: Int? = inspect ? interval : nil
            if days != asset.inspectionIntervalDays { body["inspectionIntervalDays"] = days.map { $0 as Any } ?? NSNull() }
            if moveHere, let here = try await locator.current() {
                body["lat"] = here.coordinate.latitude
                body["lon"] = here.coordinate.longitude
            }
            guard let client = model.client else { return }
            let saved = body.isEmpty ? asset : try await client.updateAsset(asset.id, body)
            model.changed()
            onSaved(saved)
            dismiss()
        }
    }
}

/// Obsidian notes linked to an asset or drawing: open them, and (admins) add or remove links.
struct NoteLinksSection: View {
    @Environment(AppModel.self) private var model
    var assetId: String?
    var drawingId: String?
    @Binding var notes: [NoteLink]
    @State private var adding = false
    @State private var url = ""
    @State private var label = ""
    @State private var action = Action()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(notes) { note in
                HStack {
                    if let link = URL(string: note.url) {
                        Link(destination: link) { Label(note.label, systemImage: "note.text") }
                    }
                    Spacer()
                    if model.isAdmin {
                        Button(role: .destructive) {
                            action.run {
                                try await model.client?.deleteNoteLink(note.id)
                                notes.removeAll { $0.id == note.id }
                            }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                    }
                }
            }
            if model.isAdmin {
                Button { url = ""; label = ""; adding = true } label: { Label("Link an Obsidian note", systemImage: "plus") }
                    .buttonStyle(.borderless)
            }
        }
        .alert("Link an Obsidian note", isPresented: $adding) {
            TextField("obsidian://open?vault=…", text: $url)
            TextField("Label (optional)", text: $label)
            Button("Link") {
                let u = url.trimmingCharacters(in: .whitespaces), l = label
                action.run {
                    if let link = try await model.client?.createNoteLink(assetId: assetId, drawingId: drawingId, url: u, label: l) {
                        notes.append(link)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("In Obsidian: right-click the note, Copy Obsidian URL.")
        }
        .errorAlert(action)
    }
}
