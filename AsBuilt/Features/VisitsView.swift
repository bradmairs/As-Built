import AsBuiltCore
import CoreLocation
import SwiftUI

/// Every site visit in one place (0.17): the one under way, somewhere to start one, and the ones that are done.
struct VisitsView: View {
    @Environment(Store.self) private var store
    @Environment(ProStore.self) private var pro
    @State private var opened: OpenVisit?
    @State private var choosing = false
    @State private var near: [NearbyAsset]?
    @State private var looking = false
    @State private var problem: String?
    @State private var toReportOnly = false

    var body: some View {
        let all = store.archive.allVisits, done = all.filter { $0.isFinished && (!toReportOnly || store.archive.needsReport($0)) }
        let now = VisitSession.shared.current(in: store.archive)
        let waiting = all.filter(store.archive.needsReport).count
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let now { CurrentVisitCard(visit: now) { opened = OpenVisit(id: now.id) } }
                else if pro.isPro { startCard }
                else { ProLock(feature: .visits).glassCard(radius: 20) }

                // Under way, but not on this device.
                let elsewhere = all.filter { !$0.isFinished && $0.id != now?.id }
                if !elsewhere.isEmpty { group("Under way", elsewhere) }

                if waiting > 0 {
                    FilterBar {
                        FilterPill(text: "All visits", on: !toReportOnly) { toReportOnly = false }
                        FilterPill(text: "Report to save (\(waiting))", symbol: "doc.badge.clock", on: toReportOnly) { toReportOnly = true }
                    }
                }
                ForEach(months(done), id: \.0) { month in group(month.0, month.1) }
                if all.isEmpty {
                    EmptyState(title: "No visits yet", symbol: Pro.Feature.visits.symbol,
                               message: "Start one when you get to site. Everything you capture is filed there, and a report is drafted when you finish.")
                        .frame(maxWidth: .infinity).padding(.top, 24)
                }
                #if os(iOS)
                if pro.isPro { ArrivalAlertsCard() }
                #endif
            }
            .padding(16)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .background(ArchiveWallpaper())
        .navigationTitle("Site visits")
        .inlineTitle()
        .sheet(item: $opened) { VisitView(id: $0.id) }
        .sheet(isPresented: $choosing) {
            AssetPickerSheet(current: nil, allowNone: false) { id in if let id { start(on: id) } }
        }
        .onChange(of: waiting) { _, n in if n == 0 { toReportOnly = false } }
        // Only where they've already said yes: the page opening is no time to ask.
        .task { if pro.isPro, near == nil, now == nil, Locator.isAllowed { await look() } }
    }

    // MARK: Starting

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                IconTile(symbol: Pro.Feature.visits.symbol, color: .green, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start a site visit").font(.title3.weight(.semibold))
                    Text("Photos, notes, checks and measurements file themselves there until you finish.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if let near, !near.isEmpty {
                VStack(spacing: 0) {
                    ForEach(near) { n in
                        Button { start(on: n.id) } label: { nearRow(n) }.buttonStyle(.plain)
                        if n.id != near.last?.id { Divider().padding(.leading, 46) }
                    }
                }
            } else if near != nil {
                Text(problem ?? String(localized: "No assets with a location within 25 km of here.")).font(.subheadline).foregroundStyle(.secondary)
            }
            FlowLayout(spacing: 10) {
                Button { choosing = true } label: { Label("Choose an asset", systemImage: "building.2") }.buttonStyle(.primaryPill)
                Button { Task { await look() } } label: { Label(looking ? "Looking…" : near == nil ? "Find what's near me" : "Look again", systemImage: "location") }
                    .buttonStyle(.secondaryPill).disabled(looking)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func nearRow(_ n: NearbyAsset) -> some View {
        let type = store.archive.type(of: n.asset)
        return HStack(spacing: 12) {
            IconTile(symbol: type?.glyph ?? TypeSymbol.fallback, color: type?.color.map { Color(hex: $0) } ?? .slate, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(n.asset.name).fontWeight(.medium).lineLimit(1)
                Text(n.text).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("Start").font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Start a visit to \(n.asset.name), \(n.text)")
    }

    private func look() async {
        looking = true
        problem = nil
        let here = (try? await Locator().current())?.coordinate
        looking = false
        guard let here else {
            near = []
            problem = String(localized: "As-Built doesn't know where you are. Allow it to use your location in Settings, or choose an asset.")
            return
        }
        near = store.archive.nearby(latitude: here.latitude, longitude: here.longitude)
    }

    private func start(on asset: ID) {
        guard let id = VisitSession.shared.start(on: asset, in: store) else { return }
        guard choosing else { opened = OpenVisit(id: id); return }
        // After the picker has gone: one sheet at a time.
        choosing = false
        Task { try? await Task.sleep(for: .milliseconds(600)); opened = OpenVisit(id: id) }
    }

    // MARK: Those before

    /// By month, newest first.
    private func months(_ visits: [Visit]) -> [(String, [Visit])] {
        var out: [(String, [Visit])] = []
        for v in visits {
            let title = v.startedAt.formatted(.dateTime.month(.wide).year())
            if out.last?.0 == title { out[out.count - 1].1.append(v) } else { out.append((title, [v])) }
        }
        return out
    }

    private func group(_ title: String, _ visits: [Visit]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 6).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(visits) { v in
                    Button { opened = OpenVisit(id: v.id) } label: { VisitRow(visit: v).padding(.horizontal, 14).padding(.vertical, 11) }.buttonStyle(.plain)
                    if v.id != visits.last?.id { Divider().padding(.leading, 62) }
                }
            }
            .glassCard(radius: 18)
        }
    }
}

/// A visit in a list: where, when, what was done, and whether its report is saved.
struct VisitRow: View {
    @Environment(Store.self) private var store
    let visit: Visit
    /// On the asset's own page the name goes without saying.
    var named = true

    var body: some View {
        let a = store.archive.assets[visit.assetID], type = a.flatMap { store.archive.type(of: $0) }, counts = store.archive.counts(of: visit)
        HStack(spacing: 12) {
            if named { IconTile(symbol: type?.glyph ?? TypeSymbol.fallback, color: type?.color.map { Color(hex: $0) } ?? .slate, size: 36) }
            VStack(alignment: .leading, spacing: 3) {
                Text(named ? a?.name ?? "An asset that's gone" : Format.day(visit.startedAt)).fontWeight(.medium).lineLimit(1)
                Text([named ? Format.day(visit.startedAt) : nil, visit.finishedAt.flatMap { VisitClock.length(from: visit.startedAt, to: $0) }, visit.visitor].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if !counts.isEmpty { Text(counts.summary()).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 6)
            if !visit.isFinished { Chip(text: "Under way", symbol: "circle.dotted", tone: .info) }
            else if store.archive.needsReport(visit) { Chip(text: "Draft", symbol: "pencil", tone: .warn) }
            else { Chip(text: "Report", symbol: "checkmark", tone: .good) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

enum VisitClock {
    /// "1 hr, 20 min". nil for less than a minute.
    static func length(from a: Date, to b: Date) -> String? {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .short
        return b.timeIntervalSince(a) < 60 ? nil : f.string(from: a, to: b)
    }
}

/// The figures of a visit, big: photos, notes, checks, measurements.
struct VisitFigures: View {
    let counts: VisitCounts
    var body: some View {
        HStack(spacing: 0) {
            figure(counts.photos + counts.videos, "Photos")
            Divider()
            figure(counts.notes, "Notes")
            Divider()
            figure(counts.inspections, "Checks")
            Divider()
            figure(counts.measurements, "Measured")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func figure(_ n: Int, _ what: LocalizedStringKey) -> some View {
        VStack(spacing: 1) {
            Text("\(n)").font(.title2.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
            Text(what).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct CurrentVisitCard: View {
    @Environment(Store.self) private var store
    let visit: Visit
    let open: () -> Void

    var body: some View {
        let place = store.archive.place(of: visit.id) ?? visit.assetID
        VStack(alignment: .leading, spacing: 16) {
            VisitHeader(visit: visit, title: store.archive.assets[visit.assetID]?.name ?? "Site visit",
                        detail: place == visit.assetID ? nil : store.archive.assets[place].map { "At \($0.name)" })
            VisitFigures(counts: store.archive.counts(of: visit))
            Button(action: open) { Label("Open the visit", systemImage: "arrow.right") }.buttonStyle(.primaryPill)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}

/// Where, and for how long: ticking while it's on.
struct VisitHeader: View {
    let visit: Visit
    let title: String
    var detail: String?

    var body: some View {
        HStack(spacing: 14) {
            IconTile(symbol: visit.isFinished ? "checkmark" : Pro.Feature.visits.symbol, color: visit.isFinished ? .slate : .green, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.semibold)).lineLimit(2)
                Text(detail ?? "Arrived \(visit.startedAt.formatted(date: Calendar.current.isDateInToday(visit.startedAt) ? .omitted : .abbreviated, time: .shortened))")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                if let end = visit.finishedAt {
                    Text(VisitClock.length(from: visit.startedAt, to: end) ?? "Under a minute").font(.subheadline.weight(.semibold))
                } else {
                    Text(visit.startedAt, style: .timer).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(.green).multilineTextAlignment(.trailing)
                    Text("On site").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// What happened, newest first, along a line.
struct VisitTimeline: View {
    @Environment(Store.self) private var store
    let visit: Visit
    let removable: Bool
    let check: (ID) -> Void
    /// Presented by the visit, once: here it would be once for every row.
    let view: (ViewerRequest) -> Void

    var body: some View {
        let all = store.archive.moments(of: visit)
        ForEach(all) { m in
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 5) {
                    Image(systemName: symbol(m)).font(.caption.weight(.semibold)).foregroundStyle(.white).frame(width: 26, height: 26).background(color(m), in: Circle())
                    Text(m.at.formatted(date: .omitted, time: .shortened)).font(.caption2).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).fixedSize()
                }
                .frame(minWidth: 54)
                VStack(alignment: .leading, spacing: 5) {
                    content(m)
                    if let p = m.place { Label(p, systemImage: "mappin").font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .contextMenu {
                if removable, case .note(let n) = m.what {
                    Button("Remove", role: .destructive) { store.change { $0.visits[visit.id]?.notes.removeAll { $0.id == n.id } } }
                }
            }
        }
    }

    @ViewBuilder private func content(_ m: VisitMoment) -> some View {
        switch m.what {
        case .note(let n): Text(n.text).textSelection(.enabled)
        case .media(let id):
            if let item = store.archive.media[id] {
                CaptionRow(item: item) { view(ViewerRequest(store.archive.media(of: visit.id).map { .media($0.id) }, start: .media(id))) }
                ForEach(item.measurements ?? []) { MeasurementLine(measurement: $0, imperial: item.measuredImperial == true) }
            }
        case .file(let id):
            Button { view(ViewerRequest(.file(id))) } label: {
                HStack(spacing: 12) {
                    if let image = Image(data: store.thumbnail(for: id)) {
                        image.resizable().scaledToFill().scaledSquare(56).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    Text(store.archive.files[id]?.fileName ?? "File").multilineTextAlignment(.leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        case .inspection(let id):
            if let i = store.archive.inspections[id] {
                Button { check(id) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.name).fontWeight(.medium)
                        Text(i.isRecord ? (i.conditionLabel ?? "Recorded") : i.isFinished ? i.summary : "Under way. Tap to carry on.").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func symbol(_ m: VisitMoment) -> String {
        switch m.what {
        case .note: "text.alignleft"
        case .media(let id): store.archive.media[id]?.measurements?.isEmpty == false ? Pro.Feature.measure.symbol : store.archive.media[id]?.kind == .video ? "video.fill" : "camera.fill"
        case .file(let id): store.archive.files[id].map { ModelPicture.canShow($0.fileName) } == true ? "cube" : "doc"
        case .inspection: "checklist"
        }
    }

    private func color(_ m: VisitMoment) -> Color {
        switch m.what {
        case .note: .amber
        case .media(let id): store.archive.media[id]?.measurements?.isEmpty == false ? .teal : .brand
        case .file: .slate
        case .inspection: .violet
        }
    }
}

#if os(iOS)
/// "Tell me when I arrive": off until it's turned on, and only while the phone may know where it is.
struct ArrivalAlertsCard: View {
    @Environment(Store.self) private var store
    @AppStorage(Reminders.arrivalsKey) private var on = false
    @State private var refused: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { on }, set: set)) {
                HStack(spacing: 12) {
                    IconTile(symbol: "location.fill", color: .brand, size: 34)
                    Text("Tell me when I arrive at an asset").fontWeight(.medium)
                }
            }
            Text(refused ?? String(localized: "A notification when you reach one of the 20 nearest assets with a location, to start a visit from. Your iPhone or iPad does the watching. As-Built isn't told where you go, and nothing is sent anywhere."))
                .font(.caption).foregroundStyle(refused == nil ? Color.secondary : Color.orange)
        }
        .padding(16)
        .glassCard(radius: 18)
    }

    private func set(_ wanted: Bool) {
        on = wanted
        refused = nil
        if !wanted { Reminders.shared.turnOffArrivals(); return }
        Task {
            // Asks for the location if it hasn't been asked for.
            _ = try? await Locator().current()
            guard Locator.isAllowed else {
                on = false
                refused = String(localized: "As-Built isn't allowed to use your location. Allow it in Settings, then turn this on.")
                return
            }
            if await !Reminders.shared.turnOnArrivals(store.archive) {
                on = false
                refused = String(localized: "Notifications for As-Built are turned off. Allow them in Settings, then turn this on.")
            }
        }
    }
}
#endif
