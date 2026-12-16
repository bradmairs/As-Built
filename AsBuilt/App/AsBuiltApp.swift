import SwiftUI

@main
struct AsBuiltApp: App {
    @State private var store = Store()
    @State private var pro = ProStore()
    @State private var assistant = AssistantModel()
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    #if os(macOS)
    @State private var watcher = FolderWatcher()
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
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
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        #endif
    }
}
