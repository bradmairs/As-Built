#if os(macOS)
import AsBuiltCore
import Foundation
import Observation

/// Watching a folder on the Mac (Pro): a NAS share, Dropbox or a camera's import folder. New photos and videos (and,
/// if chosen, other files) are imported as they land, filed by AsBuiltCore's matching, with their folder names. The
/// folder is remembered with a security-scoped bookmark; it's looked at on launch and every few minutes while
/// As-Built is open. Which files are new is AsBuiltCore's `FolderWatch`.
@MainActor @Observable
final class FolderWatcher {
    private(set) var folder: URL?
    var includeFiles: Bool {
        didSet { UserDefaults.standard.set(includeFiles, forKey: Self.filesKey) }
    }
    private(set) var lastLook: Date?
    private(set) var lastCount = 0
    private(set) var looking = false

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var seen: Set<String>
    private static let bookmarkKey = "watch.bookmark"
    private static let seenKey = "watch.seen"
    private static let filesKey = "watch.includeFiles"
    static let interval: TimeInterval = 300

    init() {
        includeFiles = UserDefaults.standard.bool(forKey: Self.filesKey)
        seen = Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? [])
        if let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) {
            var stale = false
            folder = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale)
        }
    }

    func watch(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        folder = url
        seen = []
        UserDefaults.standard.set([String](), forKey: Self.seenKey)
    }

    func stop() {
        UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
        folder = nil
        timer?.invalidate()
        timer = nil
    }

    /// Starts looking every few minutes (only with Pro).
    func start(store: Store, isPro: @escaping @MainActor () -> Bool) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in if isPro() { await self?.look(store: store) } }
        }
        Task { if isPro() { await look(store: store) } }
    }

    func look(store: Store) async {
        guard let root = folder, !looking else { return }
        looking = true
        defer { looking = false; lastLook = Date() }
        let access = root.startAccessingSecurityScopedResource()
        defer { if access { root.stopAccessingSecurityScopedResource() } }
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let prefix = root.standardizedFileURL.path + "/"
        var listed: [FolderWatch.Entry] = []
        var urls: [String: URL] = [:]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
        while let url = walker?.nextObject() as? URL {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.path.replacingOccurrences(of: prefix, with: "")
            listed.append(FolderWatch.Entry(path: path, size: v.fileSize ?? 0, modified: v.contentModificationDate ?? .distantPast))
            urls[path] = url
        }
        let new = FolderWatch.toImport(listed, seen: seen, includeFiles: includeFiles)
        let importer = Importer(store: store)
        var done: [FolderWatch.Entry] = []
        for e in new {
            guard let url = urls[e.path], let data = try? Data(contentsOf: url) else { continue }
            let folderPath = [root.lastPathComponent, e.folder].compactMap { $0 }.joined(separator: "/")
            if FileNames.mediaKind(e.fileName) != nil {
                await importer.addMedia(data, fileName: e.fileName, folder: folderPath, fileDate: Importer.fileDate(url))
            } else {
                await importer.addFile(data, fileName: e.fileName)
            }
            done.append(e)
        }
        lastCount = done.count
        seen = FolderWatch.remembered(seen, imported: done, listed: listed)
        UserDefaults.standard.set(Array(seen), forKey: Self.seenKey)
    }
}
#endif
