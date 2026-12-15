import SwiftUI

@main
struct AsBuiltApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.restore() }
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Sign Out") { Task { await model.signOut() } }
                    .disabled(model.user == nil)
            }
        }
        #endif
    }
}
