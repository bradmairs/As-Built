import AsBuiltCore
import Charts
import SwiftUI

/// The Engineering Archive's dashboard, natively: a greeting with what needs attention, figures with 30-day
/// sparklines, and widgets for activity, organisation progress, the latest photos, assets by type, inspections,
/// storage, recent drawings and what changed.
struct DashboardView: View {
    /// 1 at the default text size, more at larger sizes: grid cells grow with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var gridScale: CGFloat = 1
    @Environment(Store.self) private var store
    let select: (AppSection) -> Void
    @State private var width: CGFloat = 800

    var body: some View {
        let s = store.archive.dashboard()
        let due = store.archive.inspectionsDue()
        let wide = width >= 820
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.archive.liveAssets.isEmpty && store.archive.liveMedia.isEmpty {
                    WelcomeCard()
                }
                hero(s, due: due)
                tiles(s)
                row(wide, [2, 1]) {
                    activity(s)
                    progress(s)
                }
                row(wide, [2, 1]) {
                    latestPhotos
                    assetsByType(s)
                }
                row(wide, [1, 1, 1]) {
                    inspections(due)
                    storage(s)
                    recentDrawings
                }
                recentActivity
            }
            .padding(wide ? 24 : 14)
            .frame(maxWidth: 1400)
            .frame(maxWidth: .infinity)
        }
        .background(ArchiveWallpaper())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .navigationTitle("Dashboard")
        .inlineTitle()
    }

    // MARK: Layout

    /// Side by side on a wide window (with relative widths), one under another on a narrow one.
    @ViewBuilder private func row<C: View>(_ wide: Bool, _ weights: [CGFloat], @ViewBuilder _ content: () -> C) -> some View {
        if wide {
            WeightedRow(weights: weights, spacing: 16) { content() }
        } else {
            VStack(spacing: 16) { content() }
        }
    }

    // MARK: Hero

    private func hero(_ s: DashboardStats, due: [Archive.InspectionDue]) -> some View {
        let overdue = due.filter(\.overdue)
        return VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 16) {
                    heroText(s).frame(minWidth: 380, alignment: .leading)
                    Spacer(minLength: 0)
                    HStack { actions }.fixedSize()
                }
                VStack(alignment: .leading, spacing: 14) {
                    heroText(s)
                    FlowLayout(spacing: 8) { actions }
                }
            }
            FlowLayout(spacing: 8) {
                if store.drawingDemo {
                    Chip(text: "Drawing the demo's photos and PDFs…", symbol: "hourglass", tone: .info)
                }
                if s.mediaToReview > 0 {
                    Button { select(.review) } label: { Chip(text: "\(s.mediaToReview) photos/videos to review", symbol: "exclamationmark.triangle", tone: .warn) }
                }
                if s.filesToReview > 0 {
                    Button { select(.review) } label: { Chip(text: "\(s.filesToReview) files to review", symbol: "exclamationmark.triangle", tone: .warn) }
                }
                if let first = overdue.first {
                    NavigationLink(value: AssetLink(id: first.id)) {
                        Chip(text: "\(overdue.count) inspection\(overdue.count == 1 ? "" : "s") overdue", symbol: "exclamationmark.octagon", tone: .bad)
                    }
                }
                if s.mediaToReview == 0 && s.filesToReview == 0 && overdue.isEmpty && s.totalItems > 0 && !store.drawingDemo {
                    Chip(text: "All caught up — nothing needs attention", symbol: "checkmark", tone: .good)
                }
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(alignment: .topTrailing) {
            Circle().fill(RadialGradient(colors: [Color(red: 0.37, green: 0.83, blue: 1).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 300).offset(x: 90, y: -110).blur(radius: 30)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .glassCard(radius: 26)
    }

    private func heroText(_ s: DashboardStats) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).year())).font(.subheadline).foregroundStyle(.primary).opacity(0.6)
            Text(greeting(Date())).font(.largeTitle.weight(.semibold))
            Text(s.totalItems == 0 ? "Your archive is empty — add photos, files or drawings to begin."
                 : "\(s.totalItems.formatted()) items across \(s.assets) assets · \(s.addedThisWeek) added this week")
                .font(.subheadline).foregroundStyle(.primary).opacity(0.6)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var actions: some View {
        Button { select(.add) } label: { Label("Add", systemImage: "square.and.arrow.down") }
            .buttonStyle(.primaryPill)
        Button { select(.visits) } label: { Label("Site visit", systemImage: Pro.Feature.visits.symbol) }
            .buttonStyle(.secondaryPill)
        Button { select(.drawings) } label: { Label("Drawings", systemImage: "square.stack.3d.up") }
            .buttonStyle(.secondaryPill)
        Button { select(.ask) } label: { Label(assistant: "Assistant") }
            .buttonStyle(.secondaryPill)
    }

    private func greeting(_ now: Date) -> String {
        let h = Calendar.current.component(.hour, from: now)
        return h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
    }

    // MARK: Figures

    private func tiles(_ s: DashboardStats) -> some View {
        let five = width >= 1100
        return VStack(spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: five ? 5 : 2), spacing: 14) {
                figureTiles(s)
                if five { reviewTile(s) }
            }
            if !five { reviewTile(s) }
        }
    }

    @ViewBuilder private func figureTiles(_ s: DashboardStats) -> some View {
        Group {
            StatTile(symbol: "photo.on.rectangle", label: "Photos & videos", value: s.totalMedia, color: .series1,
                     trend: s.days.map(\.media), sub: "\(s.photos) photos · \(s.videos) videos · +\(s.lastWeek(\.media)) this week") { select(.gallery) }
            StatTile(symbol: "doc.text", label: "Files", value: s.files, color: .series2,
                     trend: s.days.map(\.files), sub: "+\(s.lastWeek(\.files)) this week") { select(.files) }
            StatTile(symbol: "doc.richtext", label: "Drawings", value: s.drawings, color: .series3,
                     trend: s.days.map(\.drawings), sub: "\(s.drawingSets) set\(s.drawingSets == 1 ? "" : "s") · +\(s.lastWeek(\.drawings)) this week") { select(.drawings) }
            StatTile(symbol: "mappin.and.ellipse", label: "Assets", value: s.assets, color: .slate, trend: nil,
                     sub: "\(s.byType.filter { $0.id != nil }.count) asset types in use") { select(.assets) }
        }
    }

    private func reviewTile(_ s: DashboardStats) -> some View {
            StatTile(symbol: "checkmark.circle", label: "Waiting for review", value: s.mediaToReview + s.filesToReview,
                     color: s.mediaToReview + s.filesToReview > 0 ? .orange : .green, trend: nil,
                     sub: "\(s.mediaToReview) media · \(s.filesToReview) files") { select(.review) }
    }

    // MARK: Widgets

    private func activity(_ s: DashboardStats) -> some View {
        Widget("Archive activity · last 30 days") {
            Chart(s.days) { day in
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Added", day.media))
                    .foregroundStyle(by: .value("Kind", "Photos & videos"))
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Added", day.files))
                    .foregroundStyle(by: .value("Kind", "Files"))
                BarMark(x: .value("Day", day.date, unit: .day), y: .value("Added", day.drawings))
                    .foregroundStyle(by: .value("Kind", "Drawings"))
            }
            .chartForegroundStyleScale(["Photos & videos": Color.series1, "Files": Color.series2, "Drawings": Color.series3])
            .chartLegend(position: .top, alignment: .leading)
            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
            .frame(minHeight: 190)
        }
    }

    private func progress(_ s: DashboardStats) -> some View {
        Widget("Organisation progress") {
            Grid(horizontalSpacing: 12, verticalSpacing: 16) {
                GridRow {
                    ProgressRing(value: s.mediaReviewed, label: "Media reviewed", detail: "\(s.totalMedia - s.mediaToReview) of \(s.totalMedia)", color: .series1)
                    ProgressRing(value: s.mediaOnAsset, label: "Media on an asset", detail: "\(s.mediaNotOnAsset) not filed", color: .series1)
                }
                GridRow {
                    ProgressRing(value: s.filesReviewed, label: "Files reviewed", detail: "\(s.files - s.filesToReview) of \(s.files)", color: .series2)
                    ProgressRing(value: s.drawingsWithSheet, label: "Drawings with a sheet", detail: "\(s.drawingsWithFile) of \(s.drawings)", color: .series3)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var latestPhotos: some View {
        let recent = Array(store.archive.liveMedia.sorted { $0.importedAt > $1.importedAt }.prefix(10))
        return Widget("Latest photos & videos") {
            Button("Open gallery →") { select(.gallery) }.buttonStyle(.plain)
        } content: {
            if recent.isEmpty {
                Text("Nothing yet — add some photos.").font(.callout).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: ScaledGrid.columns(96, scale: gridScale, spacing: 8), spacing: 8) {
                    ForEach(recent) { m in
                        NavigationLink(value: MediaLink(id: m.id)) {
                            MediaThumb(item: m)
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(alignment: .bottomLeading) {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(store.archive.asset(m.assetID)?.name ?? "Unassigned").font(.caption2.weight(.medium)).lineLimit(1)
                                        Text(m.importedAt, format: .relative(presentation: .named)).font(.caption2).opacity(0.85).lineLimit(1)
                                    }
                                    .foregroundStyle(.white)
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .bottom, endPoint: .top))
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func assetsByType(_ s: DashboardStats) -> some View {
        Widget("Assets by type") {
            Button("All assets →") { select(.assets) }.buttonStyle(.plain)
        } content: {
            if s.byType.isEmpty {
                Text("Give your assets a type to see the mix here.").font(.callout).foregroundStyle(.secondary)
            } else {
                HStack(alignment: .center, spacing: 16) {
                    Chart(s.byType) { t in
                        SectorMark(angle: .value("Assets", t.count), innerRadius: .ratio(0.64), angularInset: 1.5)
                            .cornerRadius(3)
                            .foregroundStyle(Color(hex: t.color, fallback: .slate))
                    }
                    .chartBackground { _ in
                        VStack(spacing: 0) {
                            Text("\(s.assets)").font(.title2.weight(.semibold)).monospacedDigit()
                            Text("assets").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 130, height: 130)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(s.byType.prefix(7)) { t in
                            HStack(spacing: 6) {
                                Circle().fill(Color(hex: t.color, fallback: .slate)).frame(width: 9, height: 9)
                                Text(t.label).font(.caption).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(t.count)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
    }

    private func inspections(_ due: [Archive.InspectionDue]) -> some View {
        let overdue = due.filter(\.overdue).count
        return Widget("Inspections") {
            if overdue > 0 { Chip(text: "\(overdue) overdue", symbol: "exclamationmark.octagon", tone: .bad) }
        } content: {
            if due.isEmpty {
                Text("No inspection schedules set. Add one from an asset.").font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(due.prefix(6).enumerated()), id: \.element.id) { i, d in
                        NavigationLink(value: AssetLink(id: d.id)) {
                            HStack(alignment: .top, spacing: 12) {
                                VStack(spacing: 0) {
                                    Circle().fill(d.overdue ? Color.red : Color.brand).frame(width: 10, height: 10).padding(.top, 4)
                                    if i < min(due.count, 6) - 1 { Rectangle().fill(.quaternary).frame(width: 2).frame(maxHeight: .infinity) }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text("\(Format.day(d.dueAt)) · \(dueIn(d))")
                                        .font(.caption).foregroundStyle(d.overdue ? Color.red : .secondary)
                                }
                                .padding(.bottom, 12)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func dueIn(_ d: Archive.InspectionDue) -> String {
        let days = d.daysLeft(from: Date())
        if days < 0 { return "\(-days) day\(days == -1 ? "" : "s") overdue" }
        if days == 0 { return "due today" }
        return "in \(days) day\(days == 1 ? "" : "s")"
    }

    private func storage(_ s: DashboardStats) -> some View {
        Widget("Storage") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    DeviceGauge()
                    VStack(alignment: .leading, spacing: 8) {
                        figure(Format.bytes(s.mediaBytes), "media", .series1)
                        figure(Format.bytes(s.fileBytes), "files", .series2)
                    }
                }
                if let max = s.topAssets.first?.bytes, max > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(s.topAssets.prefix(4)) { a in
                            NavigationLink(value: AssetLink(id: a.id)) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(a.name).font(.caption).lineLimit(1)
                                        Spacer()
                                        Text(Format.bytes(a.bytes)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    }
                                    GeometryReader { g in
                                        Capsule().fill(.quaternary)
                                            .overlay(alignment: .leading) {
                                                Capsule().fill(Color.series1).frame(width: g.size.width * CGFloat(a.bytes) / CGFloat(max))
                                            }
                                    }
                                    .frame(height: 6)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func figure(_ value: String, _ label: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.headline).monospacedDigit()
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var recentDrawings: some View {
        let drawings = store.archive.recentDrawings()
        return Widget("Recent drawings") {
            Button("Drawings →") { select(.drawings) }.buttonStyle(.plain)
        } content: {
            if drawings.isEmpty {
                Text("No drawings yet.").font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(drawings) { d in
                        NavigationLink(value: DrawingLink(id: d.id)) {
                            HStack(spacing: 10) {
                                Group {
                                    if let f = d.fileID {
                                        StoredThumb(id: f, symbol: "doc.richtext")
                                    } else {
                                        Image(systemName: "doc.richtext").foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                                            .background(Color.series3)
                                    }
                                }
                                .frame(width: 38, height: 30).clipShape(RoundedRectangle(cornerRadius: 7))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(d.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                    Text([d.number, d.revision.map { "Rev \($0)" }, d.setID.flatMap { store.archive.drawingSets[$0]?.name }]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recentActivity: some View {
        let events = store.archive.activity(limit: 8)
        return Widget("Recent activity") {
            if events.isEmpty {
                Text("No activity yet.").font(.callout).foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(events) { e in
                        ActivityRow(event: e, select: select)
                        if e != events.last { Divider() }
                    }
                }
            }
        }
    }
}

/// One line of the activity feed, linking to what changed.
private struct ActivityRow: View {
    let event: ActivityEvent
    let select: (AppSection) -> Void

    var body: some View {
        Group {
            switch event.target {
            case .media(let id): NavigationLink(value: MediaLink(id: id)) { line }
            case .file(let id): NavigationLink(value: FileLink(id: id)) { line }
            case .drawing(let id): NavigationLink(value: DrawingLink(id: id)) { line }
            case .set(let id): NavigationLink(value: SetLink(id: id)) { line }
            case .asset(let id): NavigationLink(value: AssetLink(id: id)) { line }
            case .trash: Button { select(.trash) } label: { line }
            }
        }
        .buttonStyle(.plain)
    }

    private var line: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.caption).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(color, in: Circle())
            Text("\(Text(event.verb).foregroundStyle(.secondary)) \(Text(event.title).fontWeight(.medium))")
                .font(.subheadline).lineLimit(1)
            Spacer(minLength: 8)
            Text(event.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    private var symbol: String {
        switch event.kind {
        case .photoAdded: "photo"
        case .videoAdded: "video"
        case .fileAdded: "doc.text"
        case .drawingAdded: "doc.richtext"
        case .setAdded: "square.stack.3d.up"
        case .assetAdded: "mappin"
        case .inspected: "checkmark"
        case .trashed: "trash"
        }
    }

    private var color: Color {
        switch event.kind {
        case .photoAdded, .videoAdded: .series1
        case .fileAdded: .series2
        case .drawingAdded, .setAdded: .series3
        case .assetAdded: .slate
        case .inspected: .green
        case .trashed: .red
        }
    }
}

/// A figure with an icon badge and a 30-day sparkline, opening its section.
struct StatTile: View {
    let symbol: String
    let label: String
    let value: Int
    let color: Color
    let trend: [Int]?
    let sub: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(color, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    if let trend, trend.contains(where: { $0 > 0 }) { Sparkline(values: trend, color: color).frame(width: 80, height: 28) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(value.formatted()).font(.title.weight(.semibold)).monospacedDigit().tracking(-0.5)
                    Text(label).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 18)
            .offset(y: hovering ? -2 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

struct Sparkline: View {
    let values: [Int]
    let color: Color
    var body: some View {
        Chart(Array(values.enumerated()), id: \.offset) { i, v in
            AreaMark(x: .value("Day", i), y: .value("Added", v))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.3), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Day", i), y: .value("Added", v))
                .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 1.6)).interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}

struct ProgressRing: View {
    let value: Double
    let label: String
    let detail: String
    var color: Color = .series1

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 8)
                Circle().trim(from: 0, to: value).stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int((value * 100).rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            .frame(width: 70, height: 70)
            Text(label).font(.caption.weight(.medium)).multilineTextAlignment(.center)
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// How full this device is (the web app shows its server's volumes; here it's the device the archive lives on).
private struct DeviceGauge: View {
    @State private var used: Double?
    @State private var free: Int64 = 0
    var body: some View {
        VStack(spacing: 4) {
            Gauge(value: used ?? 0) {
                Text("Device")
            } currentValueLabel: {
                Text("\(Int(((used ?? 0) * 100).rounded()))%").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint((used ?? 0) > 0.9 ? Color.red : Color.brand)
            Text("\(Format.bytes(Int(free))) free").font(.caption2).foregroundStyle((used ?? 0) > 0.9 ? Color.red : .secondary)
        }
        .task {
            let url = URL(fileURLWithPath: NSHomeDirectory())
            if let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
               let total = v.volumeTotalCapacity, let avail = v.volumeAvailableCapacityForImportantUsage, total > 0 {
                free = avail
                used = 1 - Double(avail) / Double(total)
            }
        }
    }
}

/// Lays its children out side by side, in proportion to `weights`, all as tall as the tallest.
struct WeightedRow: Layout {
    let weights: [CGFloat]
    var spacing: CGFloat = 16

    private func widths(_ total: CGFloat, count: Int) -> [CGFloat] {
        let w = (0..<count).map { weights[safe: $0] ?? 1 }
        let sum = w.reduce(0, +)
        let avail = total - spacing * CGFloat(max(0, count - 1))
        return w.map { avail * $0 / sum }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 800
        let ws = widths(total, count: subviews.count)
        let h = zip(subviews, ws).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: total, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ws = widths(bounds.width, count: subviews.count)
        var x = bounds.minX
        for (v, w) in zip(subviews, ws) {
            v.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w + spacing
        }
    }
}

/// Wraps its children onto more lines as needed (the attention chips).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    /// One wider than the whole line is asked to fit it, by wrapping its text.
    private func size(_ v: LayoutSubview, in width: CGFloat) -> CGSize {
        let ideal = v.sizeThatFits(.unspecified)
        return ideal.width > width ? v.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = size(v, in: maxW)
            if x > 0 && x + s.width > maxW { y += line + spacing; x = 0; line = 0 }
            x += s.width + spacing; line = max(line, s.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxW), height: subviews.isEmpty ? 0 : y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for v in subviews {
            let s = size(v, in: bounds.width)
            if x > bounds.minX && x + s.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; line = max(line, s.height)
        }
    }
}

/// First run: what As-Built is, and a way to try it with the demo archive.
struct WelcomeCard: View {
    @Environment(Store.self) private var store
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                LogoMark(size: 44)
                Text("Welcome to As-Built").font(.title3.bold())
            }
            Text("Your engineering archive: site photos filed on the assets they show, drawings and their revisions, and the files that go with them. Everything stays on your devices and in your own iCloud — no account, no server.")
                .foregroundStyle(.secondary)
            Button("Try the demo archive") { store.loadDemo() }
                .buttonStyle(.primaryPill)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}
