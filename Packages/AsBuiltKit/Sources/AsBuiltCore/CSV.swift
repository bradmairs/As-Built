import Foundation

/// Exports as CSV, so nothing is ever locked in the app.
public enum CSV {
    public static func field(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "" }
        if s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    public static func table(_ header: [String], _ rows: [[String?]]) -> String {
        ([header.map(field).joined(separator: ",")] + rows.map { $0.map(field).joined(separator: ",") }).joined(separator: "\r\n") + "\r\n"
    }

    static func day(_ d: Date?) -> String? {
        guard let d else { return nil }
        let f = ISO8601DateFormatter()
        return f.string(from: d)
    }
    static func num(_ d: Double?) -> String? { d.map { String($0) } }

    public static func assets(_ archive: Archive) -> String {
        table(["name", "type", "parent", "address", "latitude", "longitude", "inspection_interval_days", "last_inspected", "notes"],
              archive.liveAssets.map { a in
                  [a.name, archive.type(of: a)?.label, a.parentID.flatMap { archive.assets[$0]?.name }, a.address, num(a.latitude),
                   num(a.longitude), a.inspectionIntervalDays.map(String.init), day(a.lastInspectedAt), a.notes]
              })
    }

    public static func media(_ archive: Archive) -> String {
        table(["file_name", "kind", "taken", "added", "asset", "latitude", "longitude", "place", "camera", "tags", "caption", "size_bytes", "sha256"],
              archive.liveMedia.map { m in
                  [m.fileName, m.kind.rawValue, day(m.capturedAt), day(m.importedAt), archive.asset(m.assetID)?.name, num(m.latitude),
                   num(m.longitude), m.placeName, [m.cameraMake, m.cameraModel].compactMap { $0 }.joined(separator: " "),
                   m.tags.joined(separator: "; "), m.caption, String(m.fileSize), m.checksum]
              })
    }

    /// The files register, as the web app's `/api/files/export.csv` (with the date as a day).
    public static func files(_ archive: Archive) -> String {
        table(["file_name", "category", "asset", "notes", "revision", "size_bytes", "modified"],
              archive.liveFiles.map { f in
                  [f.fileName, f.category, archive.asset(f.assetID)?.name, f.notes, f.revisionLabel, String(f.fileSize), day(f.modifiedAt)]
              })
    }

    public static func drawings(_ archive: Archive) -> String {
        table(["number", "title", "revision", "discipline", "status", "date", "assets", "asset_types", "file"],
              archive.liveDrawings.map { d in
                  [d.number, d.title, d.revision, d.discipline, d.status, day(d.drawingDate),
                   d.assetIDs.compactMap { archive.asset($0)?.name }.joined(separator: "; "),
                   d.assetTypeIDs.compactMap { archive.assetTypes[$0]?.label }.joined(separator: "; "),
                   d.fileID.flatMap { archive.files[$0]?.fileName }]
              })
    }
}
