import AsBuiltCore
import CoreSpotlight
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard, visits, gallery, review, map, assets, drawings, files, search, ask, add, duplicates, trash, settings
    var id: String { rawValue }

    /// Localised: String(localized:) puts each title in the string catalogue.
    var title: String {
        switch self {
        case .dashboard: String(localized: "Dashboard")
        case .visits: String(localized: "Site visits")
        case .gallery: String(localized: "Gallery")
        case .review: String(localized: "Review")
        case .map: String(localized: "Map")
        case .assets: String(localized: "Assets")
        case .drawings: String(localized: "Drawings")
        case .files: String(localized: "Files")
        case .search: String(localized: "Search")
        case .ask: String(localized: "Assistant")
        case .add: String(localized: "Add")
        case .duplicates: String(localized: "Duplicates")
        case .trash: String(localized: "Trash")
        case .settings: String(localized: "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .visits: Pro.Feature.visits.symbol
        case .gallery: "photo.on.rectangle"
        case .review: "checklist"
        case .map: "map"
        case .assets: "building.2"
        case .drawings: "doc.richtext"
        case .files: "folder"
        case .search: "magnifyingglass"
        case .ask: TypeSymbol.assistant
        case .add: "plus.circle"
        case .duplicates: "square.on.square"
        case .trash: "trash"
        case .settings: "gearshape"
        }
    }

    /// Each section's tile colour in the sidebar.
    var color: Color {
        switch self {
        case .dashboard: .brand
        case .visits: .green
        case .gallery: .series1
        case .review: .orange
        case .map: .mint
        case .assets: .teal
        case .drawings: .series3
        case .files: .series2
        case .search: .slate
        case .ask: .violet
        case .add: .brand
        case .duplicates: .amber
        case .trash: .rose
        case .settings: .gray
        }
    }
}

/// Where the window is: the sidebar section, and a record opened from outside (a widget, Spotlight, a link). The Mac's
/// menus and keyboard shortcuts move it too.
@MainActor @Observable
final class Navigator {
    var selection: AppSection? = .dashboard
    var opened: RecordLink?

    func open(_ link: RecordLink) {
        opened = nil
        Task { @MainActor in self.opened = link }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Navigator.self) private var nav
    @Environment(AssistantModel.self) private var assistant
    @Environment(ProStore.self) private var pro
    @State private var showingWhatsNew = false
    @State private var showingTour = false

    var body: some View {
        @Bindable var nav = nav
        NavigationSplitView {
            List(selection: $nav.selection) {
                Section {
                    ForEach([AppSection.dashboard, .visits, .gallery, .review, .map]) { row($0) }
                }
                Section("Archive") {
                    ForEach([AppSection.assets, .drawings, .files, .search, .ask]) { row($0) }
                }
                Section {
                    ForEach([AppSection.add, .duplicates, .trash, .settings]) { row($0) }
                }
            }
            .navigationTitle("As-Built")
            .toolbar {
                #if os(iOS)
                // Not a button, so without the glass one gets.
                if #available(iOS 26, *) {
                    ToolbarItem(placement: .topBarLeading) { LogoMark(size: 38) }.sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) { LogoMark(size: 32) }
                }
                #endif
                ToolbarItem { AppearanceMenu() }
            }
            #if os(macOS)
            .safeAreaInset(edge: .top, alignment: .leading) { LogoMark(size: 40).padding(.horizontal, 16).padding(.bottom, 4) }
            #endif
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 180, ideal: 210)
            #endif
        } detail: {
            NavigationStack {
                Group {
                    switch nav.selection ?? .dashboard {
                    case .dashboard: DashboardView(select: { nav.selection = $0 })
                    case .visits: VisitsView()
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
                .navigationDestination(item: $nav.opened) { RecordView(link: $0) }
            }
            .id(nav.selection)
        }
        // Under every screen while a visit is on (0.15).
        .safeAreaInset(edge: .bottom, spacing: 0) { VisitBar() }
        .onOpenURL { url in if let link = RecordLink(url: url) { nav.open(link) } }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String, let link = RecordLink(identifier: id) {
                nav.open(link)
            }
        }
        .task { Reminders.shared.open = { nav.open($0) } }
        .task { await Importer(store: store).readLongDocuments(); await Importer(store: store).turnSidewaysThumbnails() }
        // New photos, and once through the ones already here. Waits for a pause, so an import isn't slowed down.
        .task(id: Tagging(untagged: store.archive.media.values.lazy.filter { $0.autoTaggedAt == nil && $0.deletedAt == nil }.count, on: AutoTagger.shared.enabled, assistant: assistant.settings.tagsNewPhotos)) {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            Task { await AutoTagger.shared.run(store: store, assistant: assistant, pro: pro) }
        }
        .onChange(of: store.revision, initial: true) { _, _ in SystemIntegration.shared.archiveChanged(store.archive) }
        .task {
            // A new archive gets the tour; an update gets What's New. Never both at once.
            if Tour.due(archiveIsEmpty: store.archive.liveAssets.isEmpty && store.archive.liveMedia.isEmpty) {
                showingTour = true
            } else if ReleaseNotes.due {
                showingWhatsNew = true
            }
        }
        .sheet(isPresented: $showingWhatsNew, onDismiss: ReleaseNotes.markSeen) { WhatsNewSheet() }
        .sheet(isPresented: $showingTour, onDismiss: { Tour.markDone(); ReleaseNotes.markSeen() }) { TourSheet() }
        .overlay(alignment: .top) {
            if let problem = store.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10)).padding()
            }
        }
    }

    private struct Tagging: Hashable { let untagged: Int; let on: Bool; let assistant: Bool }

    private func row(_ section: AppSection) -> some View {
        NavigationLink(value: section) {
            // Not a Label: a list's Label leaves the app's own symbols (the Assistant's) blank, and wraps large text under the icon.
            HStack(spacing: 12) {
                IconTile(symbol: section.symbol, color: section.color, size: 28).accessibilityHidden(true)
                Text(section.title)
            }
            .badge(badgeCount(section))
        }
    }

    private func badgeCount(_ section: AppSection) -> Int {
        switch section {
        case .review: store.archive.toReview
        default: 0
        }
    }
}

/// A record opened by a link: its screen.
struct RecordView: View {
    let link: RecordLink
    var body: some View {
        switch link.kind {
        case .asset: AssetDetailView(id: link.id)
        case .drawing: DrawingDetailView(id: link.id)
        case .file: FileDetailView(id: link.id)
        case .media: MediaDetailView(id: link.id)
        }
    }
}

/// Links by id, so a screen always shows the record as it is now.
struct MediaLink: Hashable { let id: ID }
struct AssetLink: Hashable { let id: ID }
struct FileLink: Hashable { let id: ID }
/// The files waiting, from Review. By value, as the files opened from it are: a link that holds its view stays on top of them.
struct FilesToReviewLink: Hashable {}
struct DrawingLink: Hashable { let id: ID }
struct SetLink: Hashable { let id: ID }

extension View {
    /// Where a tapped photo, asset, file or drawing goes, in every section.
    func archiveDestinations() -> some View {
        navigationDestination(for: MediaLink.self) { MediaDetailView(id: $0.id) }
            .navigationDestination(for: AssetLink.self) { AssetDetailView(id: $0.id) }
            .navigationDestination(for: FileLink.self) { FileDetailView(id: $0.id) }
            .navigationDestination(for: FilesToReviewLink.self) { _ in FilesView(reviewOnly: true) }
            .navigationDestination(for: DrawingLink.self) { DrawingDetailView(id: $0.id) }
            .navigationDestination(for: SetLink.self) { DrawingSetView(id: $0.id) }
    }
}
