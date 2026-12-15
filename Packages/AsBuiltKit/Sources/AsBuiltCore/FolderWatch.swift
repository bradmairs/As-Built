import Foundation

/// Watching a folder (Pro, Mac): which files in it are new since the last look. The web app's scheduled scan of a NAS
/// folder, on the Mac instead. A file is known by its path, size and modification time, so one that's replaced is
/// looked at again (and skipped if its bytes are already in the archive).
public enum FolderWatch {
    public struct Entry: Hashable, Sendable {
        /// Relative to the watched folder, e.g. "Site visits/Reservoir 2/IMG_0001.JPG".
        public let path: String
        public let size: Int
        public let modified: Date
        public init(path: String, size: Int, modified: Date) { self.path = path; self.size = size; self.modified = modified }
        public var fingerprint: String { "\(path)|\(size)|\(Int(modified.timeIntervalSince1970))" }
        /// The folders it's in, for matching an asset by name ("Site visits/Reservoir 2").
        public var folder: String? {
            let parts = path.split(separator: "/").dropLast()
            return parts.isEmpty ? nil : parts.joined(separator: "/")
        }
        public var fileName: String { String(path.split(separator: "/").last ?? "") }
    }

    /// Files still being written (changed in the last `settle` seconds) wait for the next look.
    public static let settle: TimeInterval = 30

    /// The files to import now, oldest first: photos and videos always; other files only when `includeFiles`. Hidden
    /// files and those already seen are left out.
    public static func toImport(_ listed: [Entry], seen: Set<String>, includeFiles: Bool, now: Date = Date()) -> [Entry] {
        listed.filter { e in
            !e.fileName.hasPrefix(".") && !e.path.split(separator: "/").contains { $0.hasPrefix(".") }
                && !seen.contains(e.fingerprint)
                && now.timeIntervalSince(e.modified) >= settle
                && (FileNames.mediaKind(e.fileName) != nil || includeFiles)
        }
        .sorted { ($0.modified, $0.path) < ($1.modified, $1.path) }
    }

    /// What's remembered after a look: the fingerprints of files still there (so the list doesn't grow for ever).
    public static func remembered(_ seen: Set<String>, imported: [Entry], listed: [Entry]) -> Set<String> {
        let present = Set(listed.map(\.fingerprint))
        return seen.intersection(present).union(imported.map(\.fingerprint))
    }
}
