import Charts
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    let select: (AppSection) -> Void
    @State private var stats: Stats?
    @State private var activity: ActivityStats?
    @State private var inspections: [InspectionDue] = []
    @State private var error: String?
    @State private var scanning = Action()

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(Date.now.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                if let error { ErrorRow(message: error) { Task { await load() } } }
                if let stats {
                    attention(stats)
                    LazyVGrid(columns: columns, spacing: 12) {
                        tile("Photos & videos", "\(stats.totalMedia)", "\(stats.totalPhotos) photos · \(stats.totalVideos) videos", "photo.on.rectangle", .gallery)
                        tile("Files", "\(stats.totalFiles)", "\(stats.filesNeedReview) to review", "folder", .files)
                        tile("Drawings", "\(stats.totalDrawings ?? 0)", "\(stats.totalDrawingSets ?? 0) sets", "doc.richtext", .drawings)
                        tile("Assets", "\(stats.totalAssets)", "\(stats.byAssetType.count) types", "building.2", .assets)
                    }
                }
                if let activity, !activity.days.isEmpty { activityChart(activity) }
                if let activity, !activity.recentMedia.isEmpty { recentMedia(activity) }
                if !inspections.isEmpty { inspectionList }
                if let stats, !stats.byAssetType.isEmpty { assetTypes(stats) }
                if model.isAdmin { scans }
            }
            .padding()
        }
        .navigationTitle("Hello, \(model.user?.username ?? "")")
        .refreshable { await load() }
        .task(id: model.revision) { await load() }
        .errorAlert(scanning)
    }

    private func load() async {
        guard let c = model.client else { return }
        do {
            async let s = c.stats()
            async let a = c.activity()
            async let i = c.inspectionsDue()
            (stats, activity, inspections) = try await (s, a, i)
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    @ViewBuilder private func attention(_ s: Stats) -> some View {
        let overdue = inspections.filter(\.overdue).count
        let candidates: [(String, String, AppSection)?] = [
            s.needsReview > 0 ? ("\(s.needsReview) photos to review", "checklist", .review) : nil,
            s.unassignedMedia > 0 ? ("\(s.unassignedMedia) not on an asset", "questionmark.folder", .gallery) : nil,
            s.filesNeedReview > 0 ? ("\(s.filesNeedReview) files to review", "doc.badge.ellipsis", .files) : nil,
            overdue > 0 ? ("\(overdue) inspections overdue", "exclamationmark.triangle", .assets) : nil,
        ]
        let chips = candidates.compactMap { $0 }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                if chips.isEmpty { Label("All caught up", systemImage: "checkmark.seal").padding(8).background(.green.opacity(0.15), in: Capsule()) }
                ForEach(chips, id: \.0) { chip in
                    Button { select(chip.2 == .review && !model.isAdmin ? .gallery : chip.2) } label: {
                        Label(chip.0, systemImage: chip.1).padding(.horizontal, 10).padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .background(.orange.opacity(0.15), in: Capsule())
                }
            }
        }
    }

    private func tile(_ title: String, _ value: String, _ detail: String, _ symbol: String, _ section: AppSection) -> some View {
        Button { select(section) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol).font(.subheadline).foregroundStyle(.secondary)
                Text(value).font(.largeTitle.bold()).monospacedDigit()
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }

    private func activityChart(_ a: ActivityStats) -> some View {
        card("Added in the last 30 days") {
            Chart {
                ForEach(a.days) { day in
                    let date = Format.date(day.date) ?? .now
                    BarMark(x: .value("Day", date, unit: .day), y: .value("Count", day.media)).foregroundStyle(by: .value("Kind", "Photos & videos"))
                    BarMark(x: .value("Day", date, unit: .day), y: .value("Count", day.files)).foregroundStyle(by: .value("Kind", "Files"))
                    BarMark(x: .value("Day", date, unit: .day), y: .value("Count", day.drawings)).foregroundStyle(by: .value("Kind", "Drawings"))
                }
            }
            .chartLegend(position: .bottom)
            .frame(height: 180)
        }
    }

    private func recentMedia(_ a: ActivityStats) -> some View {
        card("Latest photos & videos") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(a.recentMedia) { m in
                        NavigationLink(value: MediaLink(id: m.id)) {
                            MediaThumb(id: m.id, kind: m.kind)
                                .frame(width: 110, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var inspectionList: some View {
        card("Inspections") {
            ForEach(inspections.prefix(8)) { i in
                NavigationLink(value: AssetRef(id: i.id, name: i.name)) {
                    HStack {
                        Text(i.name)
                        Spacer()
                        Text(i.overdue ? "Overdue · \(Format.day(i.dueAt))" : "Due \(Format.day(i.dueAt))")
                            .font(.caption)
                            .foregroundStyle(i.overdue ? .red : .secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func assetTypes(_ s: Stats) -> some View {
        card("Assets by type") {
            Chart(s.byAssetType) { t in
                SectorMark(angle: .value("Assets", t._count.assets), innerRadius: .ratio(0.6))
                    .foregroundStyle(by: .value("Type", t.label))
            }
            .frame(height: 200)
        }
    }

    private var scans: some View {
        card("Scan the archive") {
            Text("Look for new or changed files on the NAS.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Scan media") { scanning.run { _ = try await model.client?.startScan("MEDIA") } }
                Button("Scan files") { scanning.run { _ = try await model.client?.startScan("FILES") } }
            }
            .buttonStyle(.bordered)
            .disabled(scanning.running)
        }
    }
}
