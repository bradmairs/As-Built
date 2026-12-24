import Foundation

/// A ZIP writer (stored entries, no compression: photos, videos and PDFs barely shrink). Enough for the web app's
/// asset export, `/api/assets/:id/export`, without a third-party library. ZIP64 records are
/// written where a size, an offset or the number of entries needs them, so a big archive stays readable.
public enum Zip {
    public struct Entry: Hashable, Sendable {
        public var name: String
        public var data: Data
        public var modified: Date
        public init(name: String, data: Data, modified: Date = Date()) {
            self.name = name
            self.data = data
            self.modified = modified
        }
    }

    public static func archive(_ entries: [Entry]) -> Data {
        var out = Data()
        var w = Writer { out.append($0) }
        // Appending to memory can't fail; only a file's sink throws.
        do {
            for e in entries { try w.add(e.name, e.data, modified: e.modified) }
            try w.finish()
        } catch { assertionFailure("\(error)") }
        return out
    }

    /// Writes a ZIP an entry at a time to `sink` (a file handle, say), so a whole archive needn't fit in memory. An
    /// error from the sink (a full disk) stops it: the ZIP isn't usable then.
    public struct Writer {
        private let sink: (Data) throws -> Void
        private let limit32: Int
        private let limit16: Int
        private var central = Data()
        private var offset = 0
        private var count = 0

        public init(sink: @escaping (Data) throws -> Void) { self.init(limit32: 0xFFFF_FFFF, limit16: 0xFFFF, sink: sink) }

        /// The limits past which ZIP64 is used, lowered by the tests.
        init(limit32: Int, limit16: Int, sink: @escaping (Data) throws -> Void) {
            self.limit32 = limit32; self.limit16 = limit16; self.sink = sink
        }

        public mutating func add(_ name: String, _ data: Data, modified: Date = Date()) throws {
            let nameBytes = Data(name.utf8)
            let crc = crc32(data)
            let (time, date) = dosTime(modified)
            let bigSize = data.count >= limit32, bigOffset = offset >= limit32
            let size: UInt32 = bigSize ? 0xFFFF_FFFF : UInt32(data.count)

            var sizes = Data()  // ZIP64: the real sizes, where the 32-bit fields can't hold them
            if bigSize { sizes.le64(UInt64(data.count)); sizes.le64(UInt64(data.count)) }
            var localExtra = Data()
            if bigSize { localExtra.le16(1); localExtra.le16(UInt16(sizes.count)); localExtra.append(sizes) }
            var centralExtra = Data()
            if bigSize || bigOffset {
                var body = sizes
                if bigOffset { body.le64(UInt64(offset)) }
                centralExtra.le16(1); centralExtra.le16(UInt16(body.count)); centralExtra.append(body)
            }

            var header = Data()
            // Local file header. Flag bit 11: the name is UTF-8.
            header.le32(0x0403_4b50); header.le16(bigSize ? 45 : 20); header.le16(0x0800); header.le16(0)
            header.le16(time); header.le16(date); header.le32(crc); header.le32(size); header.le32(size)
            header.le16(UInt16(nameBytes.count)); header.le16(UInt16(localExtra.count))
            header.append(nameBytes); header.append(localExtra)
            // Its central directory record, written at the end.
            let version: UInt16 = bigSize || bigOffset ? 45 : 20
            central.le32(0x0201_4b50); central.le16(version); central.le16(version); central.le16(0x0800); central.le16(0)
            central.le16(time); central.le16(date); central.le32(crc); central.le32(size); central.le32(size)
            central.le16(UInt16(nameBytes.count)); central.le16(UInt16(centralExtra.count))
            central.le16(0); central.le16(0); central.le16(0)
            central.le32(0); central.le32(bigOffset ? 0xFFFF_FFFF : UInt32(offset))
            central.append(nameBytes); central.append(centralExtra)
            try sink(header)
            try sink(data)
            offset += header.count + data.count
            count += 1
        }

        public mutating func finish() throws {
            var end = Data()
            let bigCount = count >= limit16, bigCentral = central.count >= limit32, bigOffset = offset >= limit32
            if bigCount || bigCentral || bigOffset {
                // The ZIP64 end record, and the locator that points to it.
                end.le32(0x0606_4b50); end.le64(44); end.le16(45); end.le16(45); end.le32(0); end.le32(0)
                end.le64(UInt64(count)); end.le64(UInt64(count)); end.le64(UInt64(central.count)); end.le64(UInt64(offset))
                end.le32(0x0706_4b50); end.le32(0); end.le64(UInt64(offset + central.count)); end.le32(1)
            }
            let n: UInt16 = bigCount ? 0xFFFF : UInt16(count)
            end.le32(0x0605_4b50); end.le16(0); end.le16(0); end.le16(n); end.le16(n)
            end.le32(bigCentral ? 0xFFFF_FFFF : UInt32(central.count)); end.le32(bigOffset ? 0xFFFF_FFFF : UInt32(offset)); end.le16(0)
            try sink(central)
            try sink(end)
        }
    }

    /// The entries of a ZIP this writer made (stored only), for tests and for reading one back.
    public static func entries(_ zip: Data) -> [(name: String, data: Data)] {
        let b = [UInt8](zip)
        var i = 0
        var found: [(String, Data)] = []
        func u16(_ at: Int) -> Int { Int(b[at]) | Int(b[at + 1]) << 8 }
        func u32(_ at: Int) -> Int { u16(at) | u16(at + 2) << 16 }
        while i + 30 <= b.count, u32(i) == 0x0403_4b50 {
            let size = u32(i + 18), nameLength = u16(i + 26), extra = u16(i + 28)
            let nameStart = i + 30, dataStart = nameStart + nameLength + extra
            guard dataStart + size <= b.count else { break }
            found.append((String(decoding: b[nameStart..<nameStart + nameLength], as: UTF8.self), Data(b[dataStart..<dataStart + size])))
            i = dataStart + size
        }
        return found
    }

    static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for byte in data { c = table[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }

    static func dosTime(_ date: Date) -> (UInt16, UInt16) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year: Int = min(max((c.year ?? 1980) - 1980, 0), 127)
        let hour: Int = c.hour ?? 0, minute: Int = c.minute ?? 0, second: Int = c.second ?? 0
        let month: Int = c.month ?? 1, day: Int = c.day ?? 1
        let time: Int = (hour << 11) | (minute << 5) | (second / 2)
        let date: Int = (year << 9) | (month << 5) | day
        return (UInt16(time), UInt16(date))
    }
}

extension Data {
    // Little-endian writers for the ZIP records.
    fileprivate mutating func le16(_ v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    fileprivate mutating func le64(_ v: UInt64) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    fileprivate mutating func le32(_ v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}

extension FileNames {
    /// A name kept unique among those already used, as the web app's uniqueEntryName: "a.jpg", "a (2).jpg"….
    public static func unique(_ name: String, among used: inout Set<String>) -> String {
        let name = name.isEmpty ? "file" : name
        if used.insert(name).inserted { return name }
        let ext = (name as NSString).pathExtension
        let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        var n = 2
        while true {
            let candidate = ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)"
            if used.insert(candidate).inserted { return candidate }
            n += 1
        }
    }

    /// An asset's name made safe for a file name, as the web app's sanitizeAssetName.
    public static func safeAssetName(_ name: String) -> String {
        let cleaned = String(name.map { "/\\:*?\"<>|".contains($0) ? "_" : $0 }).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "asset" : cleaned
    }
}

extension Archive {
    /// What an asset's zip holds, as the web app's asset export: its photos and videos under `media/`, its files under
    /// `files/`, each name kept unique. The bytes come from the device, by id.
    public func exportPlan(for assetID: ID) -> (fileName: String, entries: [(id: ID, name: String, modified: Date)]) {
        let name = asset(assetID)?.name ?? ""
        var entries: [(ID, String, Date)] = []
        var usedMedia = Set<String>(), usedFiles = Set<String>()
        for m in media(on: assetID).sorted(by: { $0.date < $1.date }) {
            entries.append((m.id, "media/" + FileNames.unique(m.fileName, among: &usedMedia), m.date))
        }
        for f in files(on: assetID).sorted(by: { $0.importedAt < $1.importedAt }) {
            entries.append((f.id, "files/" + FileNames.unique(f.fileName, among: &usedFiles), f.modifiedAt))
        }
        return (FileNames.safeAssetName(name) + ".zip", entries)
    }

    /// What the whole archive's zip holds: the CSV registers at the top, then every live photo and video under
    /// `media/<asset>/`, every file under `files/<asset>/` ("Unfiled" when on none), names kept unique per folder.
    public func exportPlanAll() -> (csv: [(name: String, text: String)], entries: [(id: ID, name: String, modified: Date)]) {
        var used: [String: Set<String>] = [:]
        func place(_ top: String, _ assetID: ID?, _ fileName: String) -> String {
            let folder = top + "/" + (asset(assetID).map { FileNames.safeAssetName($0.name) } ?? "Unfiled")
            var names = used[folder] ?? []
            let name = FileNames.unique(fileName, among: &names)
            used[folder] = names
            return folder + "/" + name
        }
        var entries: [(ID, String, Date)] = []
        for m in liveMedia.sorted(by: { $0.date < $1.date }) { entries.append((m.id, place("media", m.assetID, m.fileName), m.date)) }
        for f in liveFiles.sorted(by: { $0.importedAt < $1.importedAt }) {
            entries.append((f.id, place("files", f.assetID, f.fileName), f.modifiedAt))
        }
        let csv = [("Assets.csv", CSV.assets(self)), ("Photos.csv", CSV.media(self)), ("Drawings.csv", CSV.drawings(self)),
                   ("Files.csv", CSV.files(self)), ("Inspections.csv", CSV.inspections(self))]
        return (csv, entries)
    }
}
