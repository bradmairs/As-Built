import SwiftUI

/// Runs an async action and shows its error, for buttons that change something on the server.
@MainActor
@Observable
final class Action {
    var running = false
    var error: String?

    func run(_ work: @escaping @MainActor () async throws -> Void) {
        guard !running else { return }
        running = true
        error = nil
        Task {
            do { try await work() } catch { self.error = error.localizedDescription }
            running = false
        }
    }
}

struct ErrorRow: View {
    let message: String
    var retry: (() -> Void)?
    var body: some View {
        VStack(spacing: 8) {
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            if let retry { Button("Try again", action: retry) }
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}

extension View {
    func errorAlert(_ action: Action) -> some View {
        alert("Something went wrong", isPresented: Binding(get: { action.error != nil }, set: { if !$0 { action.error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(action.error ?? "")
        }
    }

    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

extension Color {
    init(hex: String?, fallback: Color = .accentColor) {
        if let c = Format.rgb(hex: hex) { self.init(red: c.r, green: c.g, blue: c.b) } else { self = fallback }
    }
}

struct InfoRow: View {
    let label: String
    let value: String?
    init(_ label: String, _ value: String?) { self.label = label; self.value = value }
    var body: some View {
        if let value, !value.isEmpty {
            LabeledContent(label) { Text(value).textSelection(.enabled).multilineTextAlignment(.trailing) }
        }
    }
}

/// Thumbnail for a photo/video, with a play badge on videos.
struct MediaThumb: View {
    @Environment(AppModel.self) private var model
    let id: String
    let kind: MediaKind
    var body: some View {
        RemoteImage(url: model.client?.mediaThumbnailURL(id), placeholderSymbol: kind == .VIDEO ? "video" : "photo")
            .overlay(alignment: .bottomLeading) {
                if kind == .VIDEO {
                    Image(systemName: "play.circle.fill").font(.title3).foregroundStyle(.white).shadow(radius: 2).padding(6)
                }
            }
            .clipped()
    }
}

/// A searchable picker of assets, for assigning photos and files.
struct AssetPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let current: String?
    let onPick: (Asset?) -> Void
    @State private var assets: [Asset] = []
    @State private var query = ""
    @State private var error: String?

    private var filtered: [Asset] {
        query.isEmpty ? assets : assets.filter { $0.name.localizedCaseInsensitiveContains(query) || ($0.address ?? "").localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let error { ErrorRow(message: error) }
                Button("No asset") { onPick(nil); dismiss() }
                ForEach(filtered) { asset in
                    Button {
                        onPick(asset); dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(asset.name).foregroundStyle(.primary)
                                if let t = asset.assetType?.label { Text(t).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if asset.id == current { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            .searchable(text: $query)
            .navigationTitle("Choose asset")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task {
                do { assets = try await model.client?.assets() ?? [] } catch { self.error = error.localizedDescription }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 480)
        #endif
    }
}
