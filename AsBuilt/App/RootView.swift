import AsBuiltCore
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard, gallery, review, map, assets, drawings, files, search, ask, add, duplicates, trash, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .gallery: "Gallery"
        case .review: "Review"
        case .map: "Map"
        case .assets: "Assets"
        case .drawings: "Drawings"
        case .files: "Files"
        case .search: "Search"
        case .ask: "Ask"
        case .add: "Add"
        case .duplicates: "Duplicates"
        case .trash: "Trash"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .gallery: "photo.on.rectangle"
        case .review: "checklist"
        case .map: "map"
        case .assets: "building.2"
        case .drawings: "doc.richtext"
        case .files: "folder"
        case .search: "magnifyingglass"
        case .ask: "sparkles"
        case .add: "plus.circle"
        case .duplicates: "square.on.square"
        case .trash: "trash"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var selection: AppSection? = .dashboard

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach([AppSection.dashboard, .gallery, .review, .map]) { row($0) }
                }
                Section("Archive") {
                    ForEach([AppSection.assets, .drawings, .files, .search, .ask]) { row($0) }
                }
                Section {
                    ForEach([AppSection.add, .duplicates, .trash, .settings]) { row($0) }
                }
            }
            .navigationTitle("As-Built")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
            #endif
        } detail: {
            NavigationStack {
                Group {
                    switch selection ?? .dashboard {
                    case .dashboard: DashboardView(select: { selection = $0 })
                    case .gallery: GalleryView(reviewOnly: false)
                    case .review: GalleryView(reviewOnly: true)
                    case .map: ArchiveMapView()
                    case .assets: AssetsView()
                    case .drawings: DrawingsView()
                    case .files: FilesView()
                    case .search: SearchView()
                    case .ask: AskView()
                    case .add: AddView()
                    case .duplicates: DuplicatesView()
                    case .trash: TrashView()
                    case .settings: SettingsView()
                    }
                }
                .archiveDestinations()
            }
            .id(selection)
        }
        .overlay(alignment: .top) {
            if let problem = store.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10)).padding()
            }
        }
    }

    private func row(_ section: AppSection) -> some View {
        NavigationLink(value: section) {
            Label(section.title, systemImage: section.symbol)
                .badge(badgeCount(section))
        }
    }

    private func badgeCount(_ section: AppSection) -> Int {
        switch section {
        case .review: store.archive.liveMedia.filter(\.needsReview).count
        default: 0
        }
    }
}

/// Links by id, so a screen always shows the record as it is now.
struct MediaLink: Hashable { let id: ID }
struct AssetLink: Hashable { let id: ID }
struct FileLink: Hashable { let id: ID }
struct DrawingLink: Hashable { let id: ID }
struct SetLink: Hashable { let id: ID }

extension View {
    /// Where a tapped photo, asset, file or drawing goes, in every section.
    func archiveDestinations() -> some View {
        navigationDestination(for: MediaLink.self) { MediaDetailView(id: $0.id) }
            .navigationDestination(for: AssetLink.self) { AssetDetailView(id: $0.id) }
            .navigationDestination(for: FileLink.self) { FileDetailView(id: $0.id) }
            .navigationDestination(for: DrawingLink.self) { DrawingDetailView(id: $0.id) }
            .navigationDestination(for: SetLink.self) { DrawingSetView(id: $0.id) }
    }
}
