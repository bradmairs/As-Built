import Foundation

/// 0.15: a visit to an asset. While it's under way, what's captured on that device files itself where the person is, and
/// finishing it drafts the report. The photos and files say which visit they came from, so two devices adding to one
/// visit never undo each other's.
public struct Visit: Record, Hashable, Identifiable {
    public struct Note: Codable, Hashable, Identifiable, Sendable {
        public var id: ID
        public var at: Date
        public var text: String
        /// The part they were at, when it wasn't the asset itself.
        public var assetID: ID?
        public init(id: ID = newID(), at: Date, text: String, assetID: ID? = nil) { self.id = id; self.at = at; self.text = text; self.assetID = assetID }
    }

    public init() {}
    public var id: ID = newID()
    public var assetID: ID = ""
    /// Where they are now: the asset, or one of its parts.
    public var placeID: ID?
    public var visitor: String?
    public var startedAt: Date = Date()
    public var finishedAt: Date?
    public var notes: [Note] = []
    /// The report's words: drafted when the visit finishes, then the person's to edit.
    public var report: String?
    /// The PDF made from it, a file on the asset.
    public var reportFileID: ID?

    public var isFinished: Bool { finishedAt != nil }
}

extension Archive {
    public enum VisitProblem: Error, Equatable { case noAsset }

    /// An asset's visits, newest first, one under way before the rest.
    public func visits(on assetID: ID) -> [Visit] {
        visits.values.filter { $0.assetID == assetID }.sorted {
            $0.isFinished == $1.isFinished ? ($0.startedAt, $0.id) > ($1.startedAt, $1.id) : !$0.isFinished
        }
    }

    @discardableResult
    public mutating func startVisit(on assetID: ID, by visitor: String? = nil, now: Date = Date()) throws -> ID {
        guard asset(assetID) != nil else { throw VisitProblem.noAsset }
        var v = Visit()
        v.assetID = assetID; v.startedAt = now
        let who = (visitor ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        v.visitor = who.isEmpty ? nil : who
        visits[v.id] = v
        return v.id
    }

    /// Where a capture goes: the part they're at, or the asset if that part has gone. nil when the visit is over, or its
    /// asset has been deleted.
    public func place(of visitID: ID?) -> ID? {
        guard let v = visitID.flatMap({ visits[$0] }), !v.isFinished, asset(v.assetID) != nil else { return nil }
        if let p = v.placeID, asset(p) != nil, subtree(of: v.assetID).contains(p) { return p }
        return v.assetID
    }

    /// The asset and its parts, to say where they are.
    public func places(of visitID: ID) -> [Asset] {
        guard let v = visits[visitID], let a = asset(v.assetID) else { return [] }
        let inside = subtree(of: a.id)
        return [a] + liveAssets.filter { $0.id != a.id && inside.contains($0.id) }
    }

    public mutating func move(visit id: ID, to placeID: ID) {
        guard let v = visits[id], !v.isFinished, subtree(of: v.assetID).contains(placeID) else { return }
        visits[id]?.placeID = placeID == v.assetID ? nil : placeID
    }

    public mutating func addNote(_ text: String, to visitID: ID, now: Date = Date()) {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, let v = visits[visitID], !v.isFinished else { return }
        let p = place(of: visitID)
        visits[visitID]?.notes.append(.init(at: now, text: words, assetID: p == v.assetID ? nil : p))
    }

    /// A photo, video or file added during a visit belongs to it, if it's on the asset or one of its parts.
    public mutating func capture(_ id: ID, on visitID: ID?) {
        guard let visitID, let v = visits[visitID], !v.isFinished else { return }
        let inside = subtree(of: v.assetID)
        // One from an earlier visit stays with it.
        if let m = media[id], m.visitID == nil, let a = m.assetID, inside.contains(a) { media[id]?.visitID = visitID }
        if let f = files[id], f.visitID == nil, let a = f.assetID, inside.contains(a) { files[id]?.visitID = visitID }
    }

    /// In the order they were taken.
    public func media(of visitID: ID) -> [MediaItem] {
        media.values.filter { $0.visitID == visitID && $0.deletedAt == nil }.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }
    public func files(of visitID: ID) -> [FileDocument] {
        files.values.filter { $0.visitID == visitID && $0.deletedAt == nil }.sorted { ($0.importedAt, $0.id) < ($1.importedAt, $1.id) }
    }
    /// Inspections of the asset and its parts carried out while the visit was on.
    public func inspections(of v: Visit) -> [Inspection] {
        let inside = subtree(of: v.assetID), end = v.finishedAt ?? .distantFuture
        return inspections.values.filter { i in
            guard inside.contains(i.assetID) else { return false }
            return (i.startedAt >= v.startedAt && i.startedAt <= end) || (i.finishedAt.map { $0 >= v.startedAt && $0 <= end } ?? false)
        }.sorted { ($0.startedAt, $0.id) < ($1.startedAt, $1.id) }
    }

    /// When something was last added to it.
    public func lastActivity(of v: Visit) -> Date {
        let added = media.values.lazy.filter { $0.visitID == v.id }.map(\.importedAt).max()
        let files = files.values.lazy.filter { $0.visitID == v.id }.map(\.importedAt).max()
        let checks = inspections(of: v).map(\.date).max()
        return ([v.startedAt, v.notes.map(\.at).max(), added, files, checks].compactMap { $0 }).max() ?? v.startedAt
    }

    /// Nothing for eight hours: they've probably left without finishing it.
    public func looksForgotten(_ v: Visit, now: Date = Date()) -> Bool { !v.isFinished && now.timeIntervalSince(lastActivity(of: v)) > 8 * 3600 }

    /// Finishes a visit and drafts its report. A forgotten one ended when something was last added, not now.
    @discardableResult
    public mutating func finishVisit(_ id: ID, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard var v = visits[id], !v.isFinished else { return false }
        v.finishedAt = looksForgotten(v, now: now) ? lastActivity(of: v) : max(now, v.startedAt)
        v.placeID = nil
        v.report = visitDraft(v, calendar: calendar)
        visits[id] = v
        return true
    }

    /// Removes the visit. What was captured stays where it was filed, and so does its report.
    public mutating func deleteVisit(_ id: ID) {
        visits[id] = nil
        for m in media.values where m.visitID == id { media[m.id]?.visitID = nil }
        for f in files.values where f.visitID == id { files[f.id]?.visitID = nil }
    }

    /// A draft made on the device from what was recorded, with nothing added to it.
    public func visitDraft(_ v: Visit, calendar: Calendar = .current) -> String {
        func time(_ d: Date) -> String {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        }
        func at(_ id: ID?) -> String { id.flatMap { $0 == v.assetID ? nil : assets[$0]?.name }.map { " (\($0))" } ?? "" }
        let shots = media(of: v.id), checks = inspections(of: v), papers = files(of: v.id)
        var out = ["## Summary"]
        var had: [String] = []
        func count(_ n: Int, _ one: String, _ many: String) { if n > 0 { had.append("\(n) \(n == 1 ? one : many)") } }
        count(v.notes.count, "note", "notes"); count(shots.filter { $0.kind == .photo }.count, "photo", "photos")
        count(shots.filter { $0.kind == .video }.count, "video", "videos"); count(shots.reduce(0) { $0 + ($1.measurements?.count ?? 0) }, "measurement", "measurements"); count(checks.count, "inspection", "inspections"); count(papers.count, "file", "files")
        out.append("Visited \(assets[v.assetID]?.name ?? "the asset")" + (had.isEmpty ? ". Nothing was recorded." : " and recorded " + Self.list(had) + "."))

        // A measured photo is under Measurements, unless its caption says more than the figures.
        func figures(_ m: MediaItem) -> String { SiteMeasurement.caption(m.measurements ?? [], imperial: m.measuredImperial == true) }
        let captions = shots.enumerated().filter { $0.element.caption?.isEmpty == false && $0.element.caption != figures($0.element) }
        let measured = shots.filter { $0.measurements?.isEmpty == false }
        if !v.notes.isEmpty || !captions.isEmpty {
            out.append("## Observations")
            out += v.notes.sorted { $0.at < $1.at }.map { "- \(time($0.at))\(at($0.assetID)) \($0.text.replacingOccurrences(of: "\n", with: " "))" }
            out += captions.map { "- \($0.element.caption!)\(at($0.element.assetID)) [media:\($0.element.id)]" }
        }
        if !measured.isEmpty {
            out.append("## Measurements")
            for m in measured {
                let imperial = m.measuredImperial == true
                out += m.measurements!.map { "- \($0.name)\(at(m.assetID)): \($0.text(imperial: imperial))" + ($0.detail(imperial: imperial).map { " (\($0.prefix(1).lowercased() + $0.dropFirst()))" } ?? "") + " [media:\(m.id)]" }
            }
        }
        if !checks.isEmpty {
            out.append("## Inspections")
            out += checks.map { i in
                let result = i.isRecord ? [i.conditionLabel, i.notes].compactMap { $0 }.joined(separator: ", ") : i.isFinished ? i.summary : "not finished"
                return "- \(i.name)\(at(i.assetID))" + (result.isEmpty ? "" : ": \(result)")
            }
        }
        let failed = checks.flatMap { i in i.items.filter { $0.result == .fail }.map { (i, $0) } }
        if !failed.isEmpty {
            out.append("## Follow-up actions")
            out += failed.map { "- \($0.1.text)\(at($0.0.assetID))" + ($0.1.note.map { ": \($0)" } ?? "") }
        }
        if !papers.isEmpty { out.append("## Files"); out += papers.map { "- \($0.fileName)" } }
        return out.joined(separator: "\n")
    }

    private static func list(_ s: [String]) -> String { s.count < 2 ? s.joined() : s.dropLast().joined(separator: ", ") + " and " + s.last! }

    /// The report's file name.
    public func visitReportName(_ v: Visit, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: v.startedAt)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        var used = Set(liveFiles.map(\.fileName))
        return FileNames.unique((FileNames.sanitize("\(assets[v.assetID]?.name ?? "Asset") site visit \(day)") ?? "Site visit \(day)") + ".pdf", among: &used)
    }
}

/// A report's words laid out: the little Markdown the draft and the assistants use.
public enum VisitReport {
    public enum Block: Equatable, Sendable { case heading(String), bullet(String), paragraph(String) }

    /// References to the photos in the report become their numbers ("photo 3"); any other reference is left out.
    public static func blocks(_ text: String, photos: [ID]) -> [Block] {
        text.split(separator: "\n").compactMap { raw in
            let line = plain(raw.trimmingCharacters(in: .whitespaces), photos: photos)
            if let r = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) { return some(String(line[r.upperBound...])).map(Block.heading) }
            if let r = line.range(of: #"^[-*•]\s+"#, options: .regularExpression) { return some(String(line[r.upperBound...])).map(Block.bullet) }
            return some(line).map(Block.paragraph)
        }
    }

    /// The words alone, for search.
    public static func plainText(_ text: String, photos: [ID]) -> String {
        blocks(text, photos: photos).map { b in
            switch b { case .heading(let s), .bullet(let s), .paragraph(let s): return s }
        }.joined(separator: "\n")
    }

    private static func some(_ s: String) -> String? { let t = s.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : t }

    private static func plain(_ line: String, photos: [ID]) -> String {
        AssistantLinks.pieces(line).map { p -> String in
            switch p {
            case .text(let s): return s
            case .link(.media, let id): return photos.firstIndex(of: id).map { "(photo \($0 + 1))" } ?? ""
            case .link: return ""
            }
        }.joined().replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "((photo", with: "(photo").replacingOccurrences(of: "  ", with: " ")
    }
}
