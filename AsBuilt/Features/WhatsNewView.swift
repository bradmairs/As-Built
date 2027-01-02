import AsBuiltCore
import SwiftUI

/// What's New, as in SETSTRA: once after an update, everything since the version you last had
/// (0.17.4; it was only the newest version's); and from Settings, every version's
/// changes. Built from the release notes (`scripts/build-whats-new.py` writes WhatsNew.json).
struct ReleaseNotes: Decodable {
    struct Version: Decodable, Identifiable {
        struct Item: Decodable, Hashable {
            var kind: String
            var text: String
            /// A picture of it: see WhatsNewArt.
            var art: String?
        }
        var version: String
        var summary: String
        var items: [Item]
        var id: String { version }
    }

    var versions: [Version]

    static let all: [Version] = {
        guard let url = Bundle.main.url(forResource: "WhatsNew", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let notes = try? JSONDecoder().decode(ReleaseNotes.self, from: data) else { return [] }
        return notes.versions
    }()

    static var current: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    static let seenKey = "whatsNew.seen"

    /// Every version since the one last seen, newest first.
    static var missed: [Version] {
        let seen = UserDefaults.standard.string(forKey: seenKey) ?? ""
        let due = Set(Updates.since(seen, current: current, in: all.map(\.version)))
        return all.filter { due.contains($0.version) }
    }

    /// Due after an update with notes for it, or for one missed on the way. A new install doesn't need one.
    static var due: Bool {
        let seen = UserDefaults.standard.string(forKey: seenKey) ?? ""
        if seen.isEmpty {
            UserDefaults.standard.set(current, forKey: seenKey)
            return false
        }
        return !missed.isEmpty
    }

    static func markSeen() { UserDefaults.standard.set(current, forKey: seenKey) }
}

struct NoteRow: View {
    let item: ReleaseNotes.Version.Item
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let art = item.art { WhatsNewArt(name: art) }
            words
        }
    }

    private var words: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.kind == "fixed" ? "wrench.adjustable" : item.kind == "changed" ? "arrow.triangle.2.circlepath" : "sparkle")
                .foregroundStyle(Color.accentColor).frame(width: 22)
                .accessibilityHidden(true)
            Text(.init(item.text)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// Kept from when it opened: seeing it empties `missed`.
    @State private var news = ReleaseNotes.missed

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("What's new").font(.largeTitle.weight(.bold))
                        Text(news.count > 1 ? "\(news.count) updates since you were last here" : "Version \(news.first?.version ?? ReleaseNotes.current)").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                    }
                    ForEach(news) { notes in
                        if news.count > 1 {
                            Text("Version \(notes.version)").font(.headline).foregroundStyle(Color.accentColor)
                                .padding(.top, 8).accessibilityAddTraits(.isHeader)
                        }
                        if !notes.summary.isEmpty { Text(.init(notes.summary)).font(.title3.weight(.semibold)) }
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(notes.items, id: \.self) { NoteRow(item: $0) }
                        }
                        .card()
                    }
                    NavigationLink { WhatsNewLog() } label: {
                        Label("Every update", systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.secondaryPill)
                }
                .padding()
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Continue") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 560)
        #endif
    }
}

/// Every version's changes, newest first.
struct WhatsNewLog: View {
    var body: some View {
        List(ReleaseNotes.all) { v in
            Section {
                if !v.summary.isEmpty { Text(.init(v.summary)).font(.subheadline.weight(.semibold)) }
                ForEach(v.items, id: \.self) { NoteRow(item: $0) }
            } header: {
                Text("Version \(v.version)")
            }
        }
        .navigationTitle("What's new")
    }
}
