import SwiftUI

@main
struct AsBuiltApp: App {
    @State private var store = Store()
    @State private var pro = ProStore()
    @State private var assistant = AssistantModel()
    #if os(macOS)
    @State private var watcher = FolderWatcher()
    #endif

    var body: some Scene {
        WindowGroup {
            RootView()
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
