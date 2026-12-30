import AsBuiltCore
import SwiftUI
import UserNotifications

@main
struct AsBuiltApp: App {
    init() { UNUserNotificationCenter.current().delegate = Reminders.shared }

    @State private var store = Store()
    @State private var pro = ProStore()
    @State private var assistant = AssistantModel()
    @State private var nav = Navigator()
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    #if os(macOS)
    @State private var watcher = FolderWatcher()
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(nav)
                .preferredColorScheme(appearance.scheme)
                .tint(.brand)
                .environment(store)
                .environment(pro)
                .environment(assistant)
                #if os(macOS)
                .environment(watcher)
                .task { watcher.start(store: store, isPro: { pro.isPro }) }
                #endif
        }
        .commands { AppCommands(nav: nav) }
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        #endif

        // 0.4: a record in a window of its own (Mac and iPad), from "Open in New Window".
        WindowGroup("Record", id: RecordWindow.sceneID, for: RecordLink.self) { $link in
            RecordWindow(link: link)
                .preferredColorScheme(appearance.scheme)
                .tint(.brand)
                .environment(nav)
                .environment(store)
                .environment(pro)
                .environment(assistant)
                #if os(macOS)
                .environment(watcher)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 720, height: 760)
        #endif

        #if os(macOS)
        Settings {
            NavigationStack { SettingsView() }
                .frame(minWidth: 520, minHeight: 600)
                .preferredColorScheme(appearance.scheme)
                .tint(.brand)
                .environment(nav)
                .environment(store)
                .environment(pro)
                .environment(assistant)
                .environment(watcher)
        }
        #endif
    }
}

/// The menus and keyboard shortcuts (Mac, and iPad with a keyboard): Go to each section with ⌘1 to ⌘9, Add with ⌘N,
/// Search the archive with ⇧⌘F.
struct AppCommands: Commands {
    let nav: Navigator

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add Photos and Files…") { nav.selection = .add }.keyboardShortcut("n")
        }
        CommandMenu("Go") {
            ForEach(Array(AppSection.shortcutted.enumerated()), id: \.element) { i, section in
                Button(section.title) { nav.selection = section }
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))))
            }
            Divider()
            Button("Site Visits") { nav.selection = .visits }.keyboardShortcut("v", modifiers: [.command, .shift])
            Button("Search the Archive") { nav.selection = .search }.keyboardShortcut("f", modifiers: [.command, .shift])
            Button("Ask") { nav.selection = .ask }.keyboardShortcut("k", modifiers: [.command, .shift])
            Button("Trash") { nav.selection = .trash }
        }
    }
}

extension AppSection {
    /// The sections with ⌘1 to ⌘9, in the sidebar's order.
    static let shortcutted: [AppSection] = [.dashboard, .gallery, .review, .map, .assets, .drawings, .files, .search, .add]
}
