import AsBuiltCore
import SwiftUI

/// "Measure or scan" for an asset (0.17, Pro). Only on a device with the sensor, except where it `explains` which ones
/// have it. The Mac shows what's been measured.
struct MeasureButton: View {
    @Environment(ProStore.self) private var pro
    let assetID: ID?
    var title: LocalizedStringKey = "Measure or scan with LiDAR"
    /// A big tile on the visit, or a row on a page.
    var tile = false
    var explains = false
    @State private var showing = false

    var body: some View {
        #if os(iOS)
        if !LiDAR.isAvailable && !explains {
            EmptyView()
        } else if pro.isPro {
            Button { showing = true } label: {
                if tile { ActionTile(title: "Measure", symbol: Pro.Feature.measure.symbol, color: .teal) } else { Label(title, systemImage: Pro.Feature.measure.symbol) }
            }
            .fullScreenCover(isPresented: $showing) { MeasureView(assetID: assetID) }
        } else if !tile {
            ProLock(feature: .measure).listRowInsets(EdgeInsets())
        }
        #endif
    }
}

/// What's been measured on an asset and its parts, and the way to measure more.
struct MeasurementsSection: View {
    @Environment(Store.self) private var store
    let assetID: ID
    @State private var showingAll = false

    var body: some View {
        let all = store.archive.measured(on: assetID), shown = showingAll ? all : Array(all.prefix(3))
        #if os(macOS)
        if !all.isEmpty { section(all, shown) }
        #else
        if !all.isEmpty || LiDAR.isAvailable { section(all, shown) }
        #endif
    }

    private func section(_ all: [MediaItem], _ shown: [MediaItem]) -> some View {
        Section {
            ForEach(shown) { m in
                NavigationLink(value: MediaLink(id: m.id)) {
                    HStack(alignment: .top, spacing: 12) {
                        MediaThumb(item: m).scaledSquare(56).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach((m.measurements ?? []).prefix(3)) { MeasurementLine(measurement: $0, imperial: m.measuredImperial == true, compact: true) }
                            Text(Format.day(m.date)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if all.count > 3 && !showingAll { Button("Show all \(all.count)") { showingAll = true } }
            MeasureButton(assetID: assetID)
        } header: {
            Text(all.isEmpty ? "Measurements" : "Measurements (\(all.reduce(0) { $0 + ($1.measurements?.count ?? 0) }))")
        }
    }
}

/// One measurement: what it is, its figure, and its fall or edge.
struct MeasurementLine: View {
    let measurement: SiteMeasurement
    var imperial = false
    var compact = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: measurement.kind.symbol).font(.caption).foregroundStyle(Color.brand).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(measurement.name).font(compact ? .subheadline : .body).lineLimit(1)
                if !compact, let d = measurement.detail(imperial: imperial) { Text(d).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            Text(measurement.text(imperial: imperial)).font((compact ? Font.subheadline : .body).weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// A big button with a coloured tile, for the things done most on a visit.
struct ActionTile: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color

    var body: some View {
        VStack(spacing: 7) {
            IconTile(symbol: symbol, color: color, size: 40)
            Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(.primary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background { GlassRow().clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) }
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.brand.opacity(0.16), lineWidth: 1) }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#if os(iOS)
/// The camera with the sensor's readings on it: aim, tap to put points down, save the picture with its figures. Or walk
/// around something and keep it as a 3D model.
struct MeasureView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let assetID: ID?
    @State private var lidar: LiDARSession?
    @State private var shot: Shot?
    @State private var model: ScannedModel?
    @State private var making = false
    @State private var problem: String?
    @State private var confirmingClose = false

    struct Shot: Identifiable { let id = UUID(); let image: UIImage; let measurements: [SiteMeasurement]; let imperial: Bool }
    struct ScannedModel: Identifiable { let id = UUID(); let data: Data; let picture: Data? }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if !LiDAR.isAvailable {
                NoLiDAR(close: { dismiss() })
            } else if let lidar {
                SensorView(session: lidar).ignoresSafeArea()
                    .accessibilityLabel("Camera")
                    .accessibilityHint("Aim the middle of the screen at a surface, then add a point")
                controls(lidar)
            }
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task {
            guard LiDAR.isAvailable, lidar == nil else { return }
            let s = LiDARSession()
            lidar = s
            await s.start()
        }
        .onDisappear { lidar?.stop() }
        .sheet(item: $shot) { s in
            SaveMeasurements(shot: s, assetID: assetID) { lidar?.clear(); shot = nil }
        }
        .sheet(item: $model) { m in SaveModel(model: m, assetID: assetID) { model = nil } }
        .alert("Not saved", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK", role: .cancel) {} } message: { Text(problem ?? "") }
        .confirmationDialog("Leave without saving?", isPresented: $confirmingClose, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { dismiss() }
        } message: {
            Text("What you've measured or scanned here hasn't been saved.")
        }
    }

    // MARK: Controls

    private func controls(_ l: LiDARSession) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                round("xmark", "Close") { if l.finished.isEmpty && l.points.isEmpty && !l.scanning { dismiss() } else { confirmingClose = true } }
                Spacer(minLength: 0)
                Text(store.archive.asset(assetID)?.name ?? String(localized: "LiDAR")).font(.subheadline.weight(.semibold)).lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .liquidGlass(in: Capsule(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial))
                Spacer(minLength: 0)
                round(l.torch ? "flashlight.on.fill" : "flashlight.off.fill", l.torch ? "Torch off" : "Torch on") { l.setTorch(!l.torch) }
            }
            if let text = l.problem ?? l.hint {
                Label(text, systemImage: l.problem == nil ? "viewfinder" : "exclamationmark.triangle").font(.footnote.weight(.medium))
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .liquidGlass(in: Capsule(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial))
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if l.problem != nil, let settings = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: settings).buttonStyle(.borderedProminent)
            }
            Spacer()
            if l.mode == .measure { measuring(l) } else { scanning(l) }
            Picker("Mode", selection: Binding(get: { l.mode }, set: { l.mode = $0 })) {
                Text("Measure").tag(LiDARSession.Mode.measure)
                Text("3D scan").tag(LiDARSession.Mode.scan)
            }
            .pickerStyle(.segmented).frame(maxWidth: 280)
            .disabled(l.scanning || making)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    @ViewBuilder private func measuring(_ l: LiDARSession) -> some View {
        if !l.points.isEmpty {
            LiveReading(session: l)
        } else {
            Text(l.finished.isEmpty ? Self.start(l.kind) : "\(l.finished.count) measured. Add another, or save.").font(.footnote).opacity(0.9).shadow(radius: 3)
        }
        FilterBar {
            ForEach(SiteMeasurement.Kind.allCases, id: \.self) { k in
                FilterPill(text: k.title, symbol: k.symbol, on: l.kind == k) { l.kind = k }
            }
            FilterPill(text: l.imperial ? "ft" : "m", symbol: "arrow.left.arrow.right", on: false) { l.imperial.toggle() }
                .accessibilityLabel(l.imperial ? "Feet and inches. Change to metres" : "Metres. Change to feet and inches")
        }
        HStack {
            round("arrow.uturn.backward", "Undo", size: 52) { l.undo() }.disabled(!l.canUndo).opacity(l.canUndo ? 1 : 0.4)
            Spacer()
            Button { l.addPoint() } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 4).frame(width: 78, height: 78)
                    Circle().fill(Color.brandFill).frame(width: 64, height: 64)
                    Image(systemName: "plus").font(.title.bold())
                }
            }
            .buttonStyle(.plain).disabled(!l.canAdd).opacity(l.canAdd ? 1 : 0.45)
            .accessibilityLabel("Add a point")
            Spacer()
            if l.canFinish {
                round("checkmark", "Finish this shape", size: 52, tint: .green) { l.finishShape() }
            } else {
                round("square.and.arrow.down", "Save", size: 52, tint: l.finished.isEmpty ? nil : .brandFill) {
                    shot = Shot(image: l.picture(), measurements: l.finished, imperial: l.imperial)
                }
                .disabled(l.finished.isEmpty).opacity(l.finished.isEmpty ? 0.4 : 1)
            }
        }
        .frame(maxWidth: 420)
    }

    private static func start(_ k: SiteMeasurement.Kind) -> String {
        switch k {
        case .distance: String(localized: "Aim at one end and tap +")
        case .height: String(localized: "Aim at the bottom and tap +, then the top")
        case .path: String(localized: "Tap + at each bend, then the tick")
        case .area: String(localized: "Tap + at each corner, then the tick")
        }
    }

    @ViewBuilder private func scanning(_ l: LiDARSession) -> some View {
        Group {
            if making { Label("Making the model…", systemImage: "cube.transparent") }
            else if l.scanning { ScanCount(session: l) }
            else { Text("Tap to start, then walk slowly around it. You get its shape, without colours.") }
        }
        .font(.footnote.weight(.medium)).monospacedDigit().multilineTextAlignment(.center)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .liquidGlass(in: Capsule(), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial))
        HStack {
            round("arrow.uturn.backward", "Cancel the scan", size: 52) { l.cancelScan() }.disabled(!l.scanning).opacity(l.scanning ? 1 : 0)
            Spacer()
            Button { l.scanning ? finish(l) : l.startScan() } label: {
                ZStack {
                    Circle().strokeBorder(.white, lineWidth: 4).frame(width: 78, height: 78)
                    RoundedRectangle(cornerRadius: l.scanning ? 8 : 32, style: .continuous).fill(.red)
                        .frame(width: l.scanning ? 32 : 64, height: l.scanning ? 32 : 64)
                    if making { ProgressView().tint(.white) }
                }
                .animation(.snappy, value: l.scanning)
            }
            .buttonStyle(.plain).disabled(making || !l.ready && !l.scanning)
            .accessibilityLabel(l.scanning ? "Finish the scan" : "Start the scan")
            Spacer()
            Color.clear.frame(width: 52, height: 52)
        }
        .frame(maxWidth: 420)
    }

    private func finish(_ l: LiDARSession) {
        making = true
        Task {
            let data = await l.finishScan()
            let picture = await Task.detached(priority: .userInitiated) { data.flatMap { ModelPicture.thumbnail(of: $0) } }.value
            making = false
            if let data { model = ScannedModel(data: data, picture: picture) } else { problem = String(localized: "There was nothing to save. Move slowly around it, a metre or two away, and try again.") }
        }
    }

    private func round(_ symbol: String, _ label: LocalizedStringKey, size: CGFloat = 44, tint: Color? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold)).frame(width: size, height: size)
                .liquidGlass(in: Circle(), tint: tint, otherwise: RoundFill(tint: tint))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// The figure as you aim. A view of its own, so only it is redrawn as the figure changes, and not every control.
private struct LiveReading: View {
    let session: LiDARSession
    var body: some View {
        if let r = session.reading {
            VStack(spacing: 2) {
                Text(r.text).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                if let d = r.detail { Text(d).font(.footnote).opacity(0.85) }
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false, otherwise: Rectangle().fill(.ultraThinMaterial))
        }
    }
}

/// How much of the model there is so far, by itself for the same reason.
private struct ScanCount: View {
    let session: LiDARSession
    var body: some View { Text("\(session.triangles.formatted()) surfaces. Move slowly, and go all the way around.") }
}

private struct RoundFill: View {
    let tint: Color?
    var body: some View { if let tint { tint } else { Rectangle().fill(.ultraThinMaterial) } }
}

private struct SensorView: UIViewRepresentable {
    let session: LiDARSession
    func makeUIView(context: Context) -> UIView { session.view }
    func updateUIView(_ view: UIView, context: Context) {}
}

private struct NoLiDAR: View {
    let close: () -> Void
    var body: some View {
        ContentUnavailableView {
            Label("This device has no LiDAR sensor", systemImage: "ruler")
        } description: {
            Text("Measuring and 3D scans need an iPhone Pro or Pro Max from the iPhone 12 Pro on, or an iPad Pro from 2020 on. What's measured there opens here too.")
        } actions: {
            Button("Close", action: close).buttonStyle(.primaryPill)
        }
        .foregroundStyle(.white)
    }
}

/// The picture and its figures, to name before they're kept.
private struct SaveMeasurements: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let shot: MeasureView.Shot
    let saved: () -> Void
    @State private var all: [SiteMeasurement]
    @State private var note = ""
    @State private var asset: ID?
    @State private var picking = false
    @State private var saving = false
    @State private var problem: String?

    init(shot: MeasureView.Shot, assetID: ID?, saved: @escaping () -> Void) {
        self.shot = shot; self.saved = saved
        _all = State(initialValue: shot.measurements)
        _asset = State(initialValue: assetID)
    }

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    Image(uiImage: shot.image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 340).listRowInsets(EdgeInsets())
                        .accessibilityLabel("The picture with its measurements")
                }
                Section {
                    ForEach($all) { $m in
                        HStack {
                            Image(systemName: m.kind.symbol).foregroundStyle(Color.brand).frame(width: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                TextField(m.kind.title, text: Binding(get: { m.label ?? "" }, set: { m.label = $0.isEmpty ? nil : $0 }))
                                if let d = m.detail(imperial: shot.imperial) { Text(d).font(.caption).foregroundStyle(.secondary) }
                            }
                            Text(m.text(imperial: shot.imperial)).fontWeight(.semibold).monospacedDigit()
                        }
                    }
                } header: {
                    Text("Measurements")
                } footer: {
                    Text("Name them if you like: Inlet pipe, Lid, Wall. They're a guide, from the sensor in this device: don't set out or order from them without checking.")
                }
                Section {
                    TextField("Note", text: $note, axis: .vertical)
                    Button { picking = true } label: { LabeledContent("Asset", value: store.archive.asset(asset)?.name ?? "None") }.buttonStyle(.plain)
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
            .navigationTitle("Save measurements")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(saving ? "Saving…" : "Save", action: save).disabled(saving) }
            }
            .sheet(isPresented: $picking) { AssetPickerSheet(current: asset) { asset = $0 } }
        }
        .interactiveDismissDisabled(saving)
    }

    private func save() {
        guard let jpeg = shot.image.jpegData(compressionQuality: 0.9) else { return }
        saving = true
        Task {
            let importer = Importer(store: store), now = Date()
            var id: ID?
            if let asset {
                let done = await importer.capture(jpeg, ext: "jpg", at: now, on: asset)
                id = done.id
                problem = done.problem
            } else if case .added(let new) = await importer.addMedia(jpeg, fileName: FileNames.capture(asset: nil, date: now) + ".jpg", fileDate: now) {
                id = new
            }
            saving = false
            guard let id else { problem = problem ?? String(localized: "It couldn't be saved. Try again."); return }
            store.change { $0.measure(all, on: id, note: note, imperial: shot.imperial) }
            saved()
        }
    }
}

/// A finished scan, to name before it's kept as a file.
private struct SaveModel: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let model: MeasureView.ScannedModel
    let saved: () -> Void
    @State private var name = ""
    @State private var asset: ID?
    @State private var picking = false
    @State private var saving = false
    @State private var confirmingDiscard = false

    init(model: MeasureView.ScannedModel, assetID: ID?, saved: @escaping () -> Void) {
        self.model = model; self.saved = saved
        _asset = State(initialValue: assetID)
    }

    var body: some View {
        NavigationStack {
            GlassForm {
                Section {
                    if let image = Image(data: model.picture) { image.resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 300).listRowInsets(EdgeInsets()).accessibilityLabel("The model") }
                    TextField(suggested, text: $name)
                    Button { picking = true } label: { LabeledContent("Asset", value: store.archive.asset(asset)?.name ?? "None") }.buttonStyle(.plain)
                    LabeledContent("Size", value: Format.bytes(model.data.count))
                } footer: {
                    Text("Saved as a USDZ model. It opens here and on any iPhone, iPad or Mac.")
                }
            }
            .navigationTitle("Save 3D scan")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Discard", role: .destructive) { confirmingDiscard = true } }
                ToolbarItem(placement: .confirmationAction) { Button(saving ? "Saving…" : "Save", action: save).disabled(saving) }
            }
            .confirmationDialog("Discard this scan?", isPresented: $confirmingDiscard, titleVisibility: .visible) { Button("Discard", role: .destructive) { dismiss() } }
            .sheet(isPresented: $picking) { AssetPickerSheet(current: asset) { asset = $0 } }
        }
        .interactiveDismissDisabled()
    }

    private var suggested: String { FileNames.capture(asset: store.archive.asset(asset)?.name, date: Date()) + " scan" }

    private func save() {
        saving = true
        Task {
            let base = FileNames.sanitize(name.trimmingCharacters(in: .whitespaces)) ?? suggested
            let id = await Importer(store: store).addFile(model.data, fileName: base + ".usdz", assetID: asset)
            store.change { a in
                a.files[id]?.category = "Model"
                a.capture(id, on: VisitSession.shared.id)
            }
            saving = false
            saved()
        }
    }
}
#endif
