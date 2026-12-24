import AsBuiltCore
import CoreData
import Foundation
import Observation
import SwiftData

// As-Built's store, the SETSTRA way: no server and no account. SwiftData keeps one thin record per asset, type,
// photo, file, drawing, set and note, each holding the AsBuiltCore value as JSON, and the bytes of each photo, video
// and file in a blob record. Every property has a default, nothing is unique and there are no relationships, so the
// records are ready for CloudKit: with iCloud on, they sync through the person's own private database, and the
// bytes go up as CloudKit assets (external storage).

@Model final class ItemRecord {
    var id: String = ""
    /// Which AsBuiltCore type `payload` holds (`Kind`).
    var kind: String = ""
    var payload: Data = Data()
    var updatedAt: Date = Date.distantPast

    init(id: String, kind: String, payload: Data) {
        self.id = id
        self.kind = kind
        self.payload = payload
        self.updatedAt = Date()
    }
}

@Model final class BlobRecord {
    var id: String = ""
    @Attribute(.externalStorage) var data: Data?
    @Attribute(.externalStorage) var thumbnail: Data?
    var updatedAt: Date = Date.distantPast

    init(id: String, data: Data?, thumbnail: Data?) {
        self.id = id
        self.data = data
        self.thumbnail = thumbnail
        self.updatedAt = Date()
    }
}

enum Kind: String, CaseIterable {
    case assetType, asset, media, file, drawing, drawingSet, note, savedSearch, checklist, inspection, pin, visit, settings
}

/// The app's copy of the archive, saved to SwiftData whenever it changes, and reloaded when iCloud brings changes in.
@MainActor
@Observable
final class Store {
    private(set) var archive = Archive()
    /// Set when the store couldn't open (shown on screen, with what to do).
    private(set) var problem: String?
    /// Bumped whenever the archive changes, for views that cache something derived from it.
    private(set) var revision = 0
    /// Bumped when bytes or a thumbnail are saved, so pictures waiting for them redraw.
    private(set) var blobRevision = 0

    @ObservationIgnored private let container: ModelContainer?
    @ObservationIgnored private var context: ModelContext? { container?.mainContext }
    @ObservationIgnored private var remoteObserver: NSObjectProtocol?
    @ObservationIgnored private var thumbnailCache = NSCache<NSString, NSData>()

    static let cloudContainer = "iCloud.com.bradmairs.asbuilt"
    static let iCloudKey = "iCloudSync"
    /// iCloud sync is on unless the person turned it off (Settings); it takes effect at the next launch.
    static var iCloudEnabled: Bool {
        get { UserDefaults.standard.object(forKey: iCloudKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: iCloudKey) }
    }

    init(inMemory: Bool = false) {
        let schema = Schema([ItemRecord.self, BlobRecord.self])
        var opened: ModelContainer?
        var trouble: String?
        do {
            let config = inMemory
                ? ModelConfiguration("AsBuilt", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
                : ModelConfiguration("AsBuilt", schema: schema, cloudKitDatabase: Store.iCloudEnabled ? .private(Store.cloudContainer) : .none)
            opened = try ModelContainer(for: schema, configurations: config)
        } catch {
            // iCloud can refuse (not signed in, no entitlement in a local build): open on this device only instead.
            opened = try? ModelContainer(for: schema, configurations: ModelConfiguration("AsBuilt", schema: schema, cloudKitDatabase: .none))
            trouble = opened == nil
                ? "As-Built couldn't open its storage (\(error.localizedDescription)). Restart the app; if it keeps happening, free some space."
                : nil
        }
        container = opened
        problem = trouble
        thumbnailCache.countLimit = 800
        load()
        purgeTrash()
        change { $0.adoptLastInspections() }
        remoteObserver = NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleReload() }
        }
    }

    // MARK: Loading

    private func load() {
        guard let context else { return }
        var a = Archive()
        let records = (try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []
        // Two devices can each make the same record before they sync; keep the newest.
        var kept: [PersistentIdentifier: (updatedAt: Date, value: any Record)] = [:]
        kept.reserveCapacity(records.count)
        for r in records.sorted(by: { $0.updatedAt < $1.updatedAt }) {
            let key = r.persistentModelID
            guard let v = decoded[key].flatMap({ $0.updatedAt == r.updatedAt ? $0.value : nil }) ?? Self.decode(r) else { continue }
            kept[key] = (r.updatedAt, v)
            switch v {
            case let v as AssetType: a.assetTypes[v.id] = v
            case let v as Asset: a.assets[v.id] = v
            case let v as MediaItem: a.media[v.id] = v
            case let v as AsBuiltCore.FileDocument: a.files[v.id] = v
            case let v as Drawing: a.drawings[v.id] = v
            case let v as DrawingSet: a.drawingSets[v.id] = v
            case let v as NoteLink: a.notes[v.id] = v
            case let v as SavedSearch: a.savedSearches[v.id] = v
            case let v as Checklist: a.checklists[v.id] = v
            case let v as Inspection: a.inspections[v.id] = v
            case let v as DrawingPin: a.pins[v.id] = v
            case let v as Visit: a.visits[v.id] = v
            case let v as ArchiveSettings: a.settings = v
            default: continue
            }
        }
        decoded = kept
        // The system says something changed after every save, this app's own included.
        guard a != archive else { return }
        archive = a
        revision += 1
    }

    /// What each saved record held when it was last read, so only those changed since are read again.
    @ObservationIgnored private var decoded: [PersistentIdentifier: (updatedAt: Date, value: any Record)] = [:]

    private static func decode(_ r: ItemRecord) -> (any Record)? {
        switch Kind(rawValue: r.kind) {
        case .assetType: try? Records.decode(AssetType.self, from: r.payload)
        case .asset: try? Records.decode(Asset.self, from: r.payload)
        case .media: try? Records.decode(MediaItem.self, from: r.payload)
        case .file: try? Records.decode(AsBuiltCore.FileDocument.self, from: r.payload)
        case .drawing: try? Records.decode(Drawing.self, from: r.payload)
        case .drawingSet: try? Records.decode(DrawingSet.self, from: r.payload)
        case .note: try? Records.decode(NoteLink.self, from: r.payload)
        case .savedSearch: try? Records.decode(SavedSearch.self, from: r.payload)
        case .checklist: try? Records.decode(Checklist.self, from: r.payload)
        case .inspection: try? Records.decode(Inspection.self, from: r.payload)
        case .pin: try? Records.decode(DrawingPin.self, from: r.payload)
        case .visit: try? Records.decode(Visit.self, from: r.payload)
        case .settings: try? Records.decode(ArchiveSettings.self, from: r.payload)
        case nil: nil // a kind from a newer version
        }
    }

    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            load()
        }
    }

    // MARK: Changing the archive

    /// Changes the archive and saves the records that changed.
    func change(_ edit: (inout Archive) -> Void) {
        let before = archive
        var after = archive
        edit(&after)
        guard after != before else { return }
        archive = after
        revision += 1
        persist(before: before, after: after)
    }

    private func persist(before: Archive, after: Archive) {
        guard let context else { return }
        func sync<T: Record & Equatable>(_ kind: Kind, _ old: [ID: T], _ new: [ID: T]) {
            for (id, value) in new where old[id] != value { upsert(kind, id: id, value: value, in: context) }
            for id in old.keys where new[id] == nil { removeRecord(id: id, in: context) }
        }
        sync(.assetType, before.assetTypes, after.assetTypes)
        sync(.asset, before.assets, after.assets)
        sync(.media, before.media, after.media)
        sync(.file, before.files, after.files)
        sync(.drawing, before.drawings, after.drawings)
        sync(.drawingSet, before.drawingSets, after.drawingSets)
        sync(.note, before.notes, after.notes)
        sync(.savedSearch, before.savedSearches, after.savedSearches)
        sync(.checklist, before.checklists, after.checklists)
        sync(.inspection, before.inspections, after.inspections)
        sync(.pin, before.pins, after.pins)
        sync(.visit, before.visits, after.visits)
        if before.settings != after.settings { upsert(.settings, id: "settings", value: after.settings, in: context) }
        try? context.save()
    }

    private func upsert<T: Record>(_ kind: Kind, id: ID, value: T, in context: ModelContext) {
        guard let payload = try? Records.encode(value) else { return }
        var fetch = FetchDescriptor<ItemRecord>(predicate: #Predicate { $0.id == id })
        fetch.fetchLimit = 1
        if let existing = try? context.fetch(fetch).first {
            existing.payload = payload
            existing.kind = kind.rawValue
            existing.updatedAt = Date()
        } else {
            context.insert(ItemRecord(id: id, kind: kind.rawValue, payload: payload))
        }
    }

    private func removeRecord(id: ID, in context: ModelContext) {
        try? context.delete(model: ItemRecord.self, where: #Predicate { $0.id == id })
        try? context.delete(model: BlobRecord.self, where: #Predicate { $0.id == id })
        thumbnailCache.removeObject(forKey: id as NSString)
    }

    // MARK: Bytes

    func saveBlob(id: ID, data: Data?, thumbnail: Data?) {
        guard let context else { return }
        var fetch = FetchDescriptor<BlobRecord>(predicate: #Predicate { $0.id == id })
        fetch.fetchLimit = 1
        if let existing = try? context.fetch(fetch).first {
            if let data { existing.data = data }
            if let thumbnail { existing.thumbnail = thumbnail }
            existing.updatedAt = Date()
        } else {
            context.insert(BlobRecord(id: id, data: data, thumbnail: thumbnail))
        }
        if let thumbnail { thumbnailCache.setObject(thumbnail as NSData, forKey: id as NSString) }
        try? context.save()
        blobRevision += 1
    }

    private func blobRecord(_ id: ID) -> BlobRecord? {
        var fetch = FetchDescriptor<BlobRecord>(predicate: #Predicate { $0.id == id })
        fetch.fetchLimit = 1
        return try? context?.fetch(fetch).first
    }

    func data(for id: ID) -> Data? { blobRecord(id)?.data }
    func hasData(for id: ID) -> Bool { blobRecord(id)?.data != nil }

    /// Told when someone opened something whose original isn't on this device.
    @ObservationIgnored var whenMissing: ((ID) -> Void)?
    /// The original, for a screen about to show it. If it isn't here yet, `blobRevision` changes when it arrives.
    func original(for id: ID) -> Data? {
        if let data = data(for: id) { return data }
        whenMissing?(id)
        return nil
    }

    func thumbnail(for id: ID) -> Data? {
        if let hit = thumbnailCache.object(forKey: id as NSString) { return hit as Data }
        guard let t = blobRecord(id)?.thumbnail else { return nil }
        thumbnailCache.setObject(t as NSData, forKey: id as NSString)
        return t
    }

    /// The bytes as a file with the right name, for Quick Look, video playback, sharing and saving.
    func fileURL(for id: ID, name: String) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Open/\(id)", isDirectory: true)
        let url = dir.appendingPathComponent(name.isEmpty ? "file" : name)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        guard let data = data(for: id) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (try? data.write(to: url)) != nil ? url : nil
    }

    // MARK: Trash

    /// Removes for good what has been in the Trash past its time (at launch), and its bytes.
    func purgeTrash(everything: Bool = false) {
        var gone: Set<ID> = []
        change { gone = $0.purge(everything: everything) }
        guard let context, !gone.isEmpty else { return }
        for id in gone { try? context.delete(model: BlobRecord.self, where: #Predicate { $0.id == id }) }
        try? context.save()
    }

    // MARK: Demo archive

    /// Set while the demo's pictures and PDFs are being drawn (a few seconds), for a progress note.
    private(set) var drawingDemo = false

    func loadDemo() {
        change { Demo.merge(into: &$0) }
        let demo = Demo.archive()
        let photos = demo.media.values.filter { thumbnail(for: $0.id) == nil }
        let files = demo.files.values.filter { thumbnail(for: $0.id) == nil }
        guard !photos.isEmpty || !files.isEmpty else { return }
        drawingDemo = true
        Task {
            // Drawn off the main thread, a few at a time, so the screens fill in as they're ready.
            for item in photos {
                let made = await Task.detached(priority: .userInitiated) { () -> (Data?, Data?) in
                    let image = DemoArt.photo(for: item)
                    return (image, image.flatMap { Thumbnails.jpeg(fromImageData: $0, maxPixels: 480) })
                }.value
                saveBlob(id: item.id, data: made.0, thumbnail: made.1)
            }
            for file in files {
                let made = await Task.detached(priority: .userInitiated) { DemoArt.file(file, in: demo) }.value
                if let made { saveBlob(id: file.id, data: made.data, thumbnail: made.thumbnail) }
            }
            drawingDemo = false
        }
    }

    func removeDemo() {
        let ids = Set(archive.media.keys.filter(Demo.isDemo) + archive.files.keys.filter(Demo.isDemo))
        change { Demo.remove(from: &$0) }
        guard let context else { return }
        for id in ids { try? context.delete(model: BlobRecord.self, where: #Predicate { $0.id == id }) }
        try? context.save()
    }

    var hasDemo: Bool { archive.assets.keys.contains(where: Demo.isDemo) }
}
