import AsBuiltCore
import SwiftUI

/// A record in a window of its own (0.4): on the Mac and on iPad, open an asset, drawing, file or photo beside the main
/// window to compare or refer to it. The system saves and restores these windows by their `RecordLink`.
struct RecordWindow: View {
    @Environment(Store.self) private var store
    let link: RecordLink?

    var body: some View {
        NavigationStack {
            if let link, store.archive.title(of: link) != nil {
                RecordView(link: link)
                    .archiveDestinations()
            } else {
                EmptyState(title: "Not in the archive", symbol: "questionmark.folder",
                           message: "This record was deleted, or hasn't synced to this device yet.")
            }
        }
        .navigationTitle(link.flatMap { store.archive.title(of: $0) } ?? "As-Built")
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }
}

/// "Open in New Window", for a record's toolbar and context menus. Only where the device has windows (Mac, iPad).
struct OpenInWindowButton: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    let link: RecordLink

    var body: some View {
        if supportsMultipleWindows {
            Button { openWindow(id: RecordWindow.sceneID, value: link) } label: {
                Label("Open in New Window", systemImage: "macwindow.badge.plus")
            }
        }
    }
}

extension RecordWindow {
    static let sceneID = "record"
}

extension View {
    /// Adds "Open in New Window" to a record screen's toolbar.
    func recordWindowButton(_ link: RecordLink) -> some View {
        toolbar {
            ToolbarItem(placement: .secondaryAction) { OpenInWindowButton(link: link) }
        }
    }

    /// Adds "Open in New Window" to a row's context menu.
    func recordContextMenu(_ link: RecordLink) -> some View {
        contextMenu { OpenInWindowButton(link: link) }
    }
}
