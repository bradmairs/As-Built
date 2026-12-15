import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard, gallery, review, map, assets, files, drawings, duplicates, search, upload, account
    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .gallery: "Gallery"
        case .review: "Review"
        case .map: "Map"
        case .assets: "Assets"
        case .files: "Files"
        case .drawings: "Drawings"
        case .duplicates: "Duplicates"
        case .search: "Search"
        case .upload: "Upload"
        case .account: "Account"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .gallery: "photo.on.rectangle"
        case .review: "checklist"
        case .map: "map"
        case .assets: "building.2"
        case .files: "folder"
        case .drawings: "doc.richtext"
        case .duplicates: "square.on.square"
        case .search: "magnifyingglass"
        case .upload: "square.and.arrow.up"
        case .account: "person.crop.circle"
        }
    }

    /// Viewers can't change anything on the server (blockViewerWrites), so writing sections are admin-only.
    var adminOnly: Bool { self == .upload || self == .review }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.phase {
        case .starting:
            ProgressView("Connecting…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .signedOut:
            LoginView()
        case .signedIn:
            MainView()
        }
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var model
    @State private var selection: AppSection? = .dashboard

    private var sections: [AppSection] { AppSection.allCases.filter { !$0.adminOnly || model.isAdmin } }

    var body: some View {
        NavigationSplitView {
            List(sections, selection: $selection) { section in
                NavigationLink(value: section) { Label(section.title, systemImage: section.symbol) }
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
                    case .gallery: GalleryView()
                    case .review: ReviewView()
                    case .map: ArchiveMapView()
                    case .assets: AssetsView()
                    case .files: FilesView()
                    case .drawings: DrawingsView()
                    case .duplicates: DuplicatesView()
                    case .search: SearchView()
                    case .upload: UploadView()
                    case .account: AccountView()
                    }
                }
                .archiveDestinations()
            }
            .id(selection)
        }
    }
}

extension View {
    /// Where a tapped photo, asset, file or drawing goes, in every section.
    func archiveDestinations() -> some View {
        navigationDestination(for: MediaItem.self) { MediaDetailView(mediaId: $0.id) }
            .navigationDestination(for: Asset.self) { AssetDetailView(assetId: $0.id, title: $0.name) }
            .navigationDestination(for: AssetRef.self) { AssetDetailView(assetId: $0.id, title: $0.name) }
            .navigationDestination(for: FileDocument.self) { FileDetailView(file: $0) }
            .navigationDestination(for: Drawing.self) { DrawingDetailView(drawingId: $0.id, title: $0.title) }
            .navigationDestination(for: MediaLink.self) { MediaDetailView(mediaId: $0.id) }
            .navigationDestination(for: DrawingLink.self) { DrawingDetailView(drawingId: $0.id, title: $0.title) }
    }
}

/// A photo or video known only by id (from the dashboard, map or search).
struct MediaLink: Hashable { let id: String }
