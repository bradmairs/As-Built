import SwiftUI

/// The web Duplicates page: photos and videos stored more than once (the same checksum).
struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
    @State private var data: DuplicatesResponse?
    @State private var error: String?
    @State private var action = Action()

    var body: some View {
        List {
            if let error { ErrorRow(message: error) { Task { await load() } } }
            if let data {
                if data.groups.isEmpty {
                    ContentUnavailableView("No duplicates", systemImage: "checkmark.seal", description: Text("Every photo and video is stored once."))
                } else {
                    Text("\(data.totalDuplicateFiles) extra copies, \(Format.bytes(data.wastedBytes)) that could be freed.")
                        .foregroundStyle(.secondary)
                }
                ForEach(data.groups) { group in
                    Section("\(group.count) copies · \(Format.bytes(group.items.first?.fileSize))") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(group.items) { item in
                                    VStack(alignment: .leading, spacing: 4) {
                                        NavigationLink(value: item) {
                                            MediaThumb(id: item.id, kind: item.kind).frame(width: 120, height: 120).clipShape(RoundedRectangle(cornerRadius: 8))
                                        }
                                        .buttonStyle(.plain)
                                        Text(item.relPath).font(.caption2).foregroundStyle(.secondary).lineLimit(2).frame(width: 120, alignment: .leading)
                                        if let asset = item.asset { Text(asset.name).font(.caption2).lineLimit(1) }
                                    }
                                }
                            }
                        }
                        if model.isAdmin {
                            Button("Keep the first, trash the other \(group.items.count - 1)", role: .destructive) {
                                let extra = group.items.dropFirst().map(\.id)
                                action.run {
                                    _ = try await model.client?.bulkDelete(Array(extra))
                                    model.changed()
                                }
                            }
                        }
                    }
                }
            } else if error == nil {
                ProgressView()
            }
        }
        .navigationTitle("Duplicates")
        .refreshable { await load() }
        .task(id: model.revision) { await load() }
        .errorAlert(action)
    }

    private func load() async {
        do { data = try await model.client?.duplicates(); error = nil } catch is CancellationError {
        } catch { self.error = error.localizedDescription }
    }
}
