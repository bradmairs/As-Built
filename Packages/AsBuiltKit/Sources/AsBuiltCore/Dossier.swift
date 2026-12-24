import Foundation

/// An asset dossier (Pro): the asset as one handover pack, made from what the archive already holds. The app lays it
/// out as a PDF (a cover with the details and inspections, the parts, a register of drawings and files, the photos with
/// their captions) and appends the current drawings themselves. Nothing here is new data: the archive, every file and
/// the CSV export stay free; the dossier is a document made from them.
public struct Dossier: Sendable {
    public struct Row: Hashable, Sendable {
        public let label: String
        public let value: String
    }

    public var assetID: ID
    public var title: String
    public var path: String
    public var typeLabel: String?
    public var details: [Row] = []
    public var notes: String?
    public var inspection: Archive.InspectionDue?
    public var parts: [Row] = []
    /// The current revision of each drawing number on the asset (superseded ones are in the register, not appended).
    public var drawings: [Drawing] = []
    public var supersededDrawings: [Drawing] = []
    /// The latest revision of each file.
    public var files: [FileDocument] = []
    public var photos: [MediaItem] = []
    public var photoTotal = 0
    public var noteLinks: [NoteLink] = []
    public var generatedAt: Date

    /// Drawings to append after the register: current revisions that have a file.
    public var drawingsToAppend: [Drawing] { drawings.filter { $0.fileID != nil } }
}

extension Archive {
    /// The dossier for an asset and its parts, or nil if the asset is gone. Photos are the newest `photoLimit`, from the
    /// asset and its parts.
    public func dossier(for assetID: ID, now: Date = Date(), photoLimit: Int = 36) -> Dossier? {
        guard let a = asset(assetID) else { return nil }
        let tree = subtree(of: assetID)
        var d = Dossier(assetID: assetID, title: a.name, path: path(of: assetID), typeLabel: type(of: a)?.label, generatedAt: now)

        func add(_ label: String, _ value: String?) {
            guard let v = value?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return }
            d.details.append(.init(label: label, value: v))
        }
        add("Type", d.typeLabel)
        if let p = a.parentID.flatMap({ asset($0) }) { add("Part of", path(of: p.id)) }
        add("Address", a.address)
        if let lat = a.latitude, let lon = a.longitude { add("Location", String(format: "%.5f, %.5f", lat, lon)) }
        if let days = a.inspectionIntervalDays, days > 0 { add("Inspection interval", "Every \(days) days") }
        d.notes = a.notes?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        d.inspection = assets[assetID].flatMap { inspectionDue(for: $0, now: now) }

        d.parts = liveAssets.filter { tree.contains($0.id) && $0.id != assetID }
            .sorted { path(of: $0.id).localizedStandardCompare(path(of: $1.id)) == .orderedAscending }
            .map { .init(label: path(of: $0.id).replacingOccurrences(of: path(of: assetID) + " › ", with: ""), value: type(of: $0)?.label ?? "") }

        let drawings = liveDrawings.filter { !Set($0.assetIDs).isDisjoint(with: tree) }
        var current: [Drawing] = [], superseded: [Drawing] = []
        for group in Dictionary(grouping: drawings, by: { $0.number?.uppercased() ?? $0.id }).values {
            let sorted = group.sorted { Revision.order($0.revision, $1.revision) == .orderedDescending }
            if let first = sorted.first { current.append(first) }
            superseded += sorted.dropFirst()
        }
        let byNumber: (Drawing, Drawing) -> Bool = {
            ($0.number ?? $0.title).localizedStandardCompare($1.number ?? $1.title) == .orderedAscending
        }
        d.drawings = current.sorted(by: byNumber)
        d.supersededDrawings = superseded.sorted(by: byNumber)

        // Drawing sheets and set files are in the drawing register already.
        let drawingFiles = Set(liveDrawings.compactMap(\.fileID) + drawingSets.values.compactMap(\.fileID))
        let assetFiles = liveFiles.filter { ($0.assetID.map(tree.contains) ?? false) && !drawingFiles.contains($0.id) }
        d.files = Dictionary(grouping: assetFiles, by: { $0.revisionOfID ?? $0.id }).values
            .compactMap { $0.max(by: { $0.importedAt < $1.importedAt }) }
            .sorted { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }

        let photos = liveMedia.filter { $0.assetID.map(tree.contains) ?? false && $0.kind == .photo }
        d.photoTotal = photos.count
        d.photos = Array(photos.prefix(photoLimit))
        d.noteLinks = notes(assetID: assetID)
        return d
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
