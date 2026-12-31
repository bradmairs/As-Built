import SwiftUI

/// The first-run tour (0.4): what As-Built does, in five pages, then the demo archive or a start on your own. Shown
/// once, to a new archive; Settings → About → Take the tour shows it again.
enum Tour {
    static let doneKey = "tour.done"

    struct Page: Identifiable {
        let id: Int
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    static let pages: [Page] = [
        Page(id: 0, symbol: "building.2",
             title: "Your engineering archive",
             text: "Site photos and videos, drawings and their revisions, and the files that go with them, filed on the assets they belong to. On iPhone, iPad and Mac."),
        Page(id: 1, symbol: "location.viewfinder",
             title: "Photos file themselves",
             text: "Add photos and As-Built reads when and where each was taken, then files it on the nearest asset, or one named like its folder. Check them in Review."),
        Page(id: 2, symbol: "doc.richtext",
             title: "Drawings, read for you",
             text: "Split a drawing set into sheets and As-Built suggests each one's number, revision and title from its title block. Search finds the words inside every file."),
        Page(id: 3, symbol: "checklist",
             title: "Inspections, never missed",
             text: "Give an asset an inspection interval and what's due shows on the Dashboard, overdue first."),
        Page(id: 4, symbol: "lock.icloud",
             title: "Yours alone",
             text: "No account and no server: the archive stays on your devices and in your own iCloud, which keeps them in step. Pro adds As-Built Assistant, which you connect to your own AI, only if you want it."),
    ]

    /// Show it once, and only to an empty archive: someone whose archive synced from another device already knows it.
    static func due(archiveIsEmpty: Bool) -> Bool {
        !UserDefaults.standard.bool(forKey: doneKey) && archiveIsEmpty
    }

    static func markDone() { UserDefaults.standard.set(true, forKey: doneKey) }
}

struct TourSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        let p = Tour.pages[page]
        let last = page == Tour.pages.count - 1
        VStack(spacing: 24) {
            Spacer(minLength: 12)
            if page == 0 {
                LogoMark(size: 96)
            } else {
                Image(systemName: p.symbol)
                    .font(.system(.largeTitle).weight(.light))
                    .imageScale(.large)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 12) {
                Text(p.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(p.text).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: 460)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                ForEach(Tour.pages) { q in
                    Circle().fill(q.id == page ? Color.accentColor : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of \(Tour.pages.count)")
            if last {
                VStack(spacing: 10) {
                    if store.archive.liveAssets.isEmpty && store.archive.liveMedia.isEmpty {
                        Button { store.loadDemo(); finish() } label: {
                            Text("Try the demo archive").frame(maxWidth: 320)
                        }
                        .buttonStyle(.primaryPill).controlSize(.large)
                    }
                    Button { finish() } label: { Text("Start my own archive").frame(maxWidth: 320) }
                        .buttonStyle(.secondaryPill).controlSize(.large)
                }
            } else {
                HStack {
                    Button("Skip") { finish() }
                    Spacer()
                    if page > 0 { Button("Back") { withAnimation { page -= 1 } } }
                    Button("Next") { withAnimation { page += 1 } }
                        .buttonStyle(.primaryPill)
                        .keyboardShortcut(.defaultAction)
                }
                .frame(maxWidth: 460)
            }
        }
        .padding(28)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
        .interactiveDismissDisabled()
    }

    private func finish() {
        Tour.markDone()
        dismiss()
    }
}
