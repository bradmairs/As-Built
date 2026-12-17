import AsBuiltCore
import Charts
import SwiftUI

struct DashboardView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Store.self) private var store
    let select: (AppSection) -> Void

    var body: some View {
        let s = store.archive.dashboard()
        let due = store.archive.inspectionsDue()
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if store.archive.liveAssets.isEmpty && store.archive.liveMedia.isEmpty {
                    WelcomeCard()
                }
                LazyVGrid(columns: ScaledGrid.columns(150, scale: gridScale, spacing: 12), spacing: 12) {
                    tile("Photos & videos", "\(s.totalMedia)", "photo.on.rectangle", .gallery)
                    tile("To review", "\(s.mediaToReview)", "checklist", .review, highlight: s.mediaToReview > 0)
                    tile("Assets", "\(s.assets)", "building.2", .assets)
                    tile("Drawings", "\(s.drawings)", "doc.richtext", .drawings)
                    tile("Files", "\(s.files)", "folder", .files)
                    tile("Storage", Format.bytes(s.storageBytes), "internaldrive", .settings)
                }

                if !s.days.isEmpty {
                    GroupBox("Added in the last 30 days") {
                        Chart(s.days) { day in
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Photos & videos", day.media))
                                .foregroundStyle(by: .value("Kind", "Photos & videos"))
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Files", day.files))
                                .foregroundStyle(by: .value("Kind", "Files"))
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Drawings", day.drawings))
                                .foregroundStyle(by: .value("Kind", "Drawings"))
                        }
                        .frame(height: 160)
                    }
                }

                if !s.byType.isEmpty {
                    GroupBox("Assets by type") {
                        ForEach(s.byType) { t in
                            HStack {
                                Circle().fill(Color(hex: t.color, fallback: .gray)).frame(width: 10, height: 10)
                                Text(t.label)
                                Spacer()
                                Text("\(t.count)").foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }

                if !due.isEmpty {
                    GroupBox("Inspections due") {
                        ForEach(due.prefix(8)) { d in
                            NavigationLink(value: AssetLink(id: d.id)) {
                                // At the accessibility text sizes the due date goes under the name, not beside it.
                                let layout = typeSize.isAccessibilitySize
                                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
                                layout {
                                    Label {
                                        Text(d.name)
                                    } icon: {
                                        Image(systemName: d.overdue ? "exclamationmark.circle.fill" : "clock")
                                            .foregroundStyle(d.overdue ? Color.red : Color.orange)
                                    }
                                    if !typeSize.isAccessibilitySize { Spacer() }
                                    Text(d.overdue ? "Overdue \(-d.daysLeft(from: Date())) d" : "In \(d.daysLeft(from: Date())) d")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                let recent = Array(store.archive.liveMedia.sorted { $0.importedAt > $1.importedAt }.prefix(12))
                if !recent.isEmpty {
                    GroupBox("Recently added") {
                        LazyVGrid(columns: ScaledGrid.columns(90, scale: gridScale), spacing: 4) {
                            ForEach(recent) { m in
                                NavigationLink(value: MediaLink(id: m.id)) {
                                    MediaThumb(item: m).aspectRatio(1, contentMode: .fit)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Dashboard")
    }

    private func tile(_ title: LocalizedStringKey, _ value: String, _ symbol: String, _ section: AppSection, highlight: Bool = false) -> some View {
        Button { select(section) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.title2.bold()).monospacedDigit().foregroundStyle(highlight ? Color.orange : .primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// First run: what As-Built is, and a way to try it with the demo archive.
struct WelcomeCard: View {
    @Environment(Store.self) private var store
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("Welcome to As-Built").font(.title3.bold())
                Text("Your engineering archive: site photos filed on the assets they show, drawings and their revisions, and the files that go with them. Everything stays on your devices and in your own iCloud — no account, no server.")
                    .foregroundStyle(.secondary)
                Button("Try the demo archive") { store.loadDemo() }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
