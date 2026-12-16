import AsBuiltCore
import SwiftUI

struct TrashView: View {
    @Environment(Store.self) private var store
    @State private var confirming = false

    var body: some View {
        let t = store.archive.trashContents
        List {
            if t.isEmpty {
                EmptyState(title: "Trash is empty", symbol: "trash",
                           message: "Deleted things stay here for \(store.archive.settings.trashRetentionDays) days, then go for good.")
            }
            if !t.assets.isEmpty {
                Section("Assets") { ForEach(t.assets) { a in row(a.name, a.id, a.deletedAt) } }
            }
            if !t.drawings.isEmpty {
                Section("Drawings") { ForEach(t.drawings) { d in row(d.displayName, d.id, d.deletedAt) } }
            }
            if !t.files.isEmpty {
                Section("Files") { ForEach(t.files) { f in row(f.fileName, f.id, f.deletedAt) } }
            }
            if !t.media.isEmpty {
                Section("Photos and videos") {
                    ForEach(t.media) { m in
                        HStack {
                            MediaThumb(item: m).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                            row(m.fileName, m.id, m.deletedAt)
                        }
                    }
                }
            }
        }
        .archiveBackground()
        .navigationTitle("Trash")
        .toolbar {
            Button("Empty Trash", role: .destructive) { confirming = true }.disabled(t.isEmpty)
        }
        .confirmationDialog("Delete everything in the Trash for good?", isPresented: $confirming) {
            Button("Empty Trash", role: .destructive) { store.purgeTrash(everything: true) }
        }
    }

    private func row(_ title: String, _ id: ID, _ deleted: Date?) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title).lineLimit(1)
                Text("Deleted \(Format.day(deleted))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Restore") { store.change { $0.restore(id) } }.buttonStyle(.bordered)
        }
    }
}

/// Photos and videos stored more than once; keep the oldest, trash the rest.
struct DuplicatesView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let groups = store.archive.duplicates()
        List {
            if groups.isEmpty {
                EmptyState(title: "No duplicates", symbol: "square.on.square", message: "Nothing is stored twice.")
            } else {
                Section {
                    Button("Trash all extra copies (\(Format.bytes(groups.reduce(0) { $0 + $1.wastedBytes })))", role: .destructive) {
                        store.change { a in for g in groups { a.trash(media: g.items.dropFirst().map(\.id)) } }
                    }
                }
            }
            ForEach(groups) { g in
                Section("\(g.items.count) copies · \(Format.bytes(g.wastedBytes)) extra") {
                    ForEach(Array(g.items.enumerated()), id: \.element.id) { i, m in
                        HStack {
                            NavigationLink(value: MediaLink(id: m.id)) {
                                HStack {
                                    MediaThumb(item: m).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
                                    VStack(alignment: .leading) {
                                        Text(m.fileName)
                                        Text((i == 0 ? "Keep · " : "") + (store.archive.asset(m.assetID)?.name ?? "No asset"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            if i > 0 { Button("Trash") { store.change { $0.trash(media: [m.id]) } }.buttonStyle(.bordered) }
                        }
                    }
                }
            }
        }
        .archiveBackground()
        .navigationTitle("Duplicates")
    }
}
