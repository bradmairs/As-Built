import AsBuiltCore
import Compression
import AVFoundation
import CoreGraphics
import CoreLocation
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

// What the Engineering Archive's server did on each scan, done on the device instead: read a photo's or video's
// metadata (EXIF date, camera, GPS), make its thumbnail and checksum, file it on an asset (AsBuiltCore's matching),
// read the text inside files (a PDF's text layer, or Vision's OCR of a scan or picture), and split a drawing set
// into sheets with their title blocks read. Nothing leaves the device except through the person's own iCloud.

enum Thumbnails {
    /// A JPEG at most `maxPixels` on its long side, the right way up.
    static func jpeg(fromImageData data: Data, maxPixels: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels,
              ] as CFDictionary)
        else { return nil }
        return jpeg(image)
    }

    static func jpeg(_ image: CGImage, quality: Double = 0.8) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    static func video(at url: URL, maxPixels: Int = 480) async -> Data? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixels, height: maxPixels)
        guard let frame = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)) else { return nil }
        return jpeg(frame.image)
    }

    /// A page of a PDF drawn as a picture (for a thumbnail, or for OCR when the page has no text), as it's seen: turned the way it says (many CAD sheets are stored on their side), and cropped.
    static func render(_ page: PDFPage, maxPixels: CGFloat) -> CGImage? {
        guard let size = pageSize(page) else { return nil }
        let scale = maxPixels / max(size.width, size.height)
        return render(page, width: max(1, Int(size.width * scale)), height: max(1, Int(size.height * scale)))
    }

    /// A page's size as it's seen.
    static func pageSize(_ page: PDFPage) -> CGSize? {
        guard let ref = page.pageRef else { return nil }
        let box = ref.getBoxRect(.cropBox)
        guard box.width > 0, box.height > 0 else { return nil }
        return ref.rotationAngle % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
    }

    /// The page filling a picture of this size.
    static func render(_ page: PDFPage, width w: Int, height h: Int) -> CGImage? {
        guard let size = pageSize(page), let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: CGFloat(w) / size.width, y: CGFloat(h) / size.height)
        draw(page, in: ctx, size: size)
        return ctx.makeImage()
    }

    /// The page at its own size (`pageSize`), turned and cropped. This never makes a page bigger: scale the context for that.
    static func draw(_ page: PDFPage, in ctx: CGContext, size: CGSize) {
        guard let ref = page.pageRef else { return }
        ctx.concatenate(ref.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        ctx.clip(to: ref.getBoxRect(.cropBox))
        ctx.drawPDFPage(ref)
    }
}

enum Checksum {
    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}

enum TextReader {
    /// As much as the Engineering Archive keeps: a long manual, whole.
    static let limit = 200_000
    /// What it was before 0.12: a text this long exactly was cut short.
    static let oldLimit = 40_000

    /// Text inside a file: a PDF's text layer (OCR for pages without one), or OCR of a picture. Capped, for search. Its
    /// lines are kept: title blocks are read from them.
    static func text(of data: Data, fileName: String, limit: Int = TextReader.limit) async -> String? {
        let ext = (fileName as NSString).pathExtension.lowercased()
        var text = ""
        if ext == "pdf", let pdf = PDFDocument(data: data) {
            var scanned = 0 // recognising a page takes seconds, reading its text layer no time
            for i in 0..<pdf.pageCount {
                guard let page = pdf.page(at: i) else { continue }
                var pageText = page.string ?? ""
                if pageText.trimmingCharacters(in: .whitespacesAndNewlines).count < 20, scanned < 30, let image = Thumbnails.render(page, maxPixels: 2400) {
                    scanned += 1
                    pageText = await ocr(image)
                }
                text += pageText + "\n"
                if text.count > limit { break }
            }
        } else if OfficeText.extensions.contains(ext) {
            text = OfficeText.read(data, extension: ext, limit: limit, inflate: inflated) ?? ""
        } else if ["txt", "md", "csv"].contains(ext) {
            text = String(decoding: data.prefix(limit * 4), as: UTF8.self)
        } else if FileCategory.isPicture(fileName),
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            text = await ocr(image)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// Undoes a zip's compression, up to the size it says it is.
    static func inflated(_ packed: Data, size: Int) -> Data? {
        guard size > 0, !packed.isEmpty else { return Data() }
        var out = Data(count: size)
        let written = out.withUnsafeMutableBytes { to in
            packed.withUnsafeBytes { from in
                compression_decode_buffer(to.bindMemory(to: UInt8.self).baseAddress!, size,
                                          from.bindMemory(to: UInt8.self).baseAddress!, packed.count, nil, COMPRESSION_ZLIB)
            }
        }
        return written > 0 ? out.prefix(written) : nil
    }

    /// Vision's text recognition, on the device.
    static func ocr(_ image: CGImage) async -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

enum MediaMetadata {
    /// Fills in what a photo's EXIF, TIFF and GPS say about it.
    static func readPhoto(_ data: Data, into m: inout MediaItem) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return }
        m.width = props[kCGImagePropertyPixelWidth] as? Int
        m.height = props[kCGImagePropertyPixelHeight] as? Int
        if let o = props[kCGImagePropertyOrientation] as? Int, o >= 5, let w = m.width, let h = m.height { (m.width, m.height) = (h, w) }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        if let s = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            m.capturedAt = exifDate(s, offset: exif[kCGImagePropertyExifOffsetTimeOriginal] as? String)
        }
        m.cameraMake = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespaces)
        m.cameraModel = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespaces)
        m.lensModel = exif[kCGImagePropertyExifLensModel] as? String
        if let lat = gps[kCGImagePropertyGPSLatitude] as? Double, let lon = gps[kCGImagePropertyGPSLongitude] as? Double {
            let la = (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S" ? -lat : lat
            let lo = (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W" ? -lon : lon
            if Geo.isValid(latitude: la, longitude: lo) { m.latitude = la; m.longitude = lo }
        }
        m.altitude = gps[kCGImagePropertyGPSAltitude] as? Double
    }

    static func exifDate(_ s: String, offset: String?) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        if let offset, let tz = TimeZone(iso8601Offset: offset) { f.timeZone = tz }
        return f.date(from: s)
    }

    static func readVideo(at url: URL, into m: inout MediaItem) async {
        let asset = AVURLAsset(url: url)
        if let duration = try? await asset.load(.duration) { m.durationSeconds = duration.seconds.isFinite ? duration.seconds : nil }
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let size = try? await track.load(.naturalSize), let transform = try? await track.load(.preferredTransform) {
            let r = size.applying(transform)
            m.width = Int(abs(r.width)); m.height = Int(abs(r.height))
        }
        if let created = try? await asset.load(.creationDate), let date = try? await created.load(.dateValue) { m.capturedAt = date }
        let metadata = (try? await asset.load(.metadata)) ?? []
        for item in metadata where item.identifier == .quickTimeMetadataLocationISO6709 || item.commonKey == .commonKeyLocation {
            if let s = try? await item.load(.stringValue), let p = iso6709(s) { m.latitude = p.0; m.longitude = p.1; break }
        }
        for item in metadata where item.commonKey == .commonKeyMake { m.cameraMake = try? await item.load(.stringValue) }
        for item in metadata where item.commonKey == .commonKeyModel { m.cameraModel = try? await item.load(.stringValue) }
    }

    /// "+36.3785-145.4120+120.000/" → (36.3785, -145.4120)
    static func iso6709(_ s: String) -> (Double, Double)? {
        let scanner = Scanner(string: s)
        guard let la = scanner.scanDouble(), let lo = scanner.scanDouble(), Geo.isValid(latitude: la, longitude: lo) else { return nil }
        return (la, lo)
    }

    static func placeName(latitude: Double, longitude: Double) async -> String? {
        guard let p = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: latitude, longitude: longitude)).first else { return nil }
        return [p.locality ?? p.subLocality, p.administrativeArea].compactMap { $0 }.joined(separator: " ").nilIfEmpty
    }
}

extension TimeZone {
    /// "+10:00" → UTC+10
    init?(iso8601Offset s: String) {
        let sign: Int = s.hasPrefix("-") ? -1 : 1
        let parts = s.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        self.init(secondsFromGMT: sign * (parts[0] * 3600 + parts[1] * 60))
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Bringing things into the archive.
@MainActor
struct Importer {
    let store: Store

    enum Outcome { case added(ID), duplicate(existing: ID), unsupported }

    /// A photo or video: its metadata, thumbnail and checksum, then filed on the asset given, or matched to one.
    /// `location` (where the device is) and `fileDate` (the file's, or when it was taken) are used only when the photo has
    /// none of its own.
    @discardableResult
    func addMedia(_ data: Data, fileName: String, folder: String? = nil, assetID: ID? = nil,
                  location: CLLocationCoordinate2D? = nil, fileDate: Date? = nil, allowDuplicate: Bool = false) async -> Outcome {
        guard let kind = FileNames.mediaKind(fileName) else { return .unsupported }
        let checksum = Checksum.sha256(data)
        if !allowDuplicate, let existing = store.archive.existing(checksum: checksum) { return .duplicate(existing: existing.id) }
        var item = MediaItem(fileName: fileName, kind: kind, fileSize: data.count, checksum: checksum)
        item.sourceFolder = folder
        var thumbnail: Data?
        switch kind {
        case .photo:
            MediaMetadata.readPhoto(data, into: &item)
            thumbnail = Thumbnails.jpeg(fromImageData: data, maxPixels: 480)
        case .video:
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + fileName)
            try? data.write(to: tmp)
            await MediaMetadata.readVideo(at: tmp, into: &item)
            thumbnail = await Thumbnails.video(at: tmp)
            try? FileManager.default.removeItem(at: tmp)
        }
        if item.capturedAt == nil { item.capturedAt = fileDate }
        if item.latitude == nil, let location {
            item.latitude = location.latitude; item.longitude = location.longitude
        }
        if let la = item.latitude, let lo = item.longitude { item.placeName = await MediaMetadata.placeName(latitude: la, longitude: lo) }
        store.saveBlob(id: item.id, data: data, thumbnail: thumbnail)
        var added = item
        store.change { added = $0.add(item, onto: assetID) }
        AutoTagger.shared.added(added.id)
        return .added(added.id)
    }

    /// A document, drawing, spreadsheet or any other file: its thumbnail, checksum and the text inside it.
    @discardableResult
    func addFile(_ data: Data, fileName: String, assetID: ID? = nil, revisionOf: ID? = nil) async -> ID {
        var file = FileDocument(fileName: fileName, fileSize: data.count, checksum: Checksum.sha256(data))
        file.assetID = assetID
        file.needsReview = assetID == nil
        if let revisionOf, let root = store.archive.files[revisionOf] { file.revisionOfID = root.revisionOfID ?? root.id; file.assetID = file.assetID ?? root.assetID }
        file.text = await TextReader.text(of: data, fileName: fileName)
        store.saveBlob(id: file.id, data: data, thumbnail: thumbnail(of: data, fileName: fileName))
        store.change { $0.files[file.id] = file }
        return file.id
    }

    /// A file dropped or picked from Files or Finder: a photo or video goes through `addMedia`, anything else through
    /// `addFile`. Returns false when it couldn't be read.
    @discardableResult
    func importItem(at url: URL, assetID: ID? = nil) async -> Bool {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return false }
        if FileNames.mediaKind(url.lastPathComponent) != nil {
            await addMedia(data, fileName: url.lastPathComponent, assetID: assetID, fileDate: Self.fileDate(url))
        } else {
            await addFile(data, fileName: url.lastPathComponent, assetID: assetID)
        }
        return true
    }

    /// Puts back what an exported zip has and this archive hasn't, and says what it did.
    func restore(from url: URL, progress: (Double) -> Void) async -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        // Read as it's needed, not into memory: an archive can be many gigabytes.
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return String(localized: "That file couldn't be read.") }
        let looked = await Task.detached(priority: .userInitiated) { () -> (zip: ZipReader, folder: String, backup: Result<Backup, any Error>)? in
            let zip = ZipReader(data)
            // At the top, or in a folder if someone has unzipped it and zipped it again.
            guard let name = zip.names.filter({ $0 == Backup.fileName || $0.hasSuffix("/" + Backup.fileName) }).min(by: { $0.count < $1.count }),
                  let json = zip.data(name, inflate: { TextReader.inflated($0, size: $1) }) else { return nil }
            return (zip, String(name.dropLast(Backup.fileName.count)), Result { try Backup(json) })
        }.value
        guard let opened = looked else {
            return String(localized: "That isn't an As-Built export with a backup in it. Exports made before 0.13 don't have one, but their photos and files can be added from Add.")
        }
        let backup: Backup
        switch opened.backup {
        case .success(let b): backup = b
        case .failure(let error):
            return error as? Backup.Problem == .newerVersion
                ? String(localized: "That backup was made by a newer version. Update the app, then restore it.")
                : String(localized: "The backup in that zip is damaged, so nothing was changed.")
        }

        // The bytes first: if this is stopped halfway, doing it again carries on.
        let wanted = backup.archive.media.values.map { ($0.id, $0.fileName) } + backup.archive.files.values.map { ($0.id, $0.fileName) }
        var brought = 0, without = 0
        for (i, (id, fileName)) in wanted.enumerated() {
            progress(Double(i) / Double(max(1, wanted.count)))
            guard !store.hasData(for: id) else { continue }
            let zip = opened.zip, path = backup.names[id].map { opened.folder + $0 }
            let read = await Task.detached(priority: .userInitiated) { path.flatMap { zip.data($0, inflate: { TextReader.inflated($0, size: $1) }) } }.value
            guard let bytes = read else { without += 1; continue }
            store.saveBlob(id: id, data: bytes, thumbnail: await picture(of: bytes, fileName: fileName))
            brought += 1
        }
        var r = RestoreResult()
        store.change { r = $0.restore(from: backup) }
        if r.total == 0 && brought == 0 { return String(localized: "Everything in that backup is here already.") }
        var said = String(localized: "Put back \(r.assets) assets, \(r.photos) photos and videos, \(r.files) files and \(r.drawings) drawings.")
        if without > 0 { said += " " + String(localized: "\(without) photos or files weren't in the zip, so only their details are back.") }
        if backup.unreadable > 0 { said += " " + String(localized: "\(backup.unreadable) records couldn't be read.") }
        return said
    }

    private func picture(of data: Data, fileName: String) async -> Data? {
        guard FileNames.mediaKind(fileName) == .video else { return thumbnail(of: data, fileName: fileName) }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + (fileName as NSString).pathExtension)
        defer { try? FileManager.default.removeItem(at: tmp) }
        guard (try? data.write(to: tmp)) != nil else { return nil }
        return await Thumbnails.video(at: tmp)
    }

    /// When a file was last changed: for a photo with no date inside, about when it was taken.
    static func fileDate(_ url: URL) -> Date? { try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }

    /// Reads the documents 0.11 and before couldn't, or cut short, so search finds what's in them: Word, Excel and
    /// PowerPoint files, and long ones. Each is tried once; those whose file isn't on this device yet wait for another time.
    func readLongDocuments() async {
        let key = "documents.read.0.12"
        var tried = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let wanted = store.archive.liveFiles.filter { f in
            guard !tried.contains(f.id) else { return false }
            guard let text = f.text, !text.isEmpty else { return OfficeText.extensions.contains(f.fileExtension) }
            return text.utf8.count >= TextReader.oldLimit && text.utf8.count <= TextReader.oldLimit * 4 && text.count == TextReader.oldLimit
        }
        for f in wanted {
            guard !Task.isCancelled, let data = store.data(for: f.id) else { continue }
            let name = f.fileName
            let text = await Task.detached(priority: .utility) { await TextReader.text(of: data, fileName: name) }.value
            guard !Task.isCancelled else { return }
            if let text, text.count > (f.text?.count ?? 0) { store.change { $0.files[f.id]?.text = text } }
            tried.insert(f.id)
            UserDefaults.standard.set(Array(tried), forKey: key)
        }
    }

    /// Draws again, once, the thumbnails of sheets stored on their side, which were made sideways before 0.13.
    func turnSidewaysThumbnails() async {
        let key = "thumbnails.turned.0.13"
        var done = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        for f in store.archive.liveFiles where f.fileExtension == "pdf" && !done.contains(f.id) {
            guard !Task.isCancelled else { return }
            guard let data = store.data(for: f.id) else { continue }
            let made = await Task.detached(priority: .utility) { () -> Data? in
                guard let page = PDFDocument(data: data)?.page(at: 0), page.rotation % 360 != 0 else { return nil }
                return Thumbnails.render(page, maxPixels: 480).flatMap { Thumbnails.jpeg($0) }
            }.value
            if let made { store.saveBlob(id: f.id, data: nil, thumbnail: made) }
            done.insert(f.id)
            UserDefaults.standard.set(Array(done), forKey: key)
        }
    }

    func thumbnail(of data: Data, fileName: String) -> Data? {
        if FileCategory.isPicture(fileName) { return Thumbnails.jpeg(fromImageData: data, maxPixels: 480) }
        if (fileName as NSString).pathExtension.lowercased() == "pdf", let page = PDFDocument(data: data)?.page(at: 0),
           let image = Thumbnails.render(page, maxPixels: 480) {
            return Thumbnails.jpeg(image)
        }
        if ModelPicture.canShow(fileName) { return ModelPicture.thumbnail(of: data) }
        return nil
    }

    /// A multi-sheet PDF drawing set: kept whole, and each page saved as its own file and drawing, with the number,
    /// revision and title read from its title block (rules on the device, for the person to check).
    func addDrawingSet(_ data: Data, fileName: String, assetIDs: [ID], typeIDs: [ID], progress: (Double) -> Void) async -> ID? {
        guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else { return nil }
        let setFileID = await addFile(data, fileName: fileName, assetID: assetIDs.first)
        let set = DrawingSet(name: (fileName as NSString).deletingPathExtension, fileID: setFileID)
        store.change {
            $0.drawingSets[set.id] = set
            $0.files[setFileID]?.category = "Drawing"
            $0.files[setFileID]?.needsReview = false
        }
        for i in 0..<pdf.pageCount {
            guard let page = pdf.page(at: i) else { continue }
            let single = PDFDocument()
            guard let copy = page.copy() as? PDFPage else { continue }
            single.insert(copy, at: 0)
            guard let pageData = single.dataRepresentation() else { continue }
            var text = page.string ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 20, let image = Thumbnails.render(page, maxPixels: 2400) {
                text = await TextReader.ocr(image)
            }
            let tb = TitleBlock.read(text)
            let sheetName = [tb.number, tb.revision.map { "Rev \($0)" }].compactMap { $0 }.joined(separator: " ").nilIfEmpty
                ?? "\(set.name) sheet \(i + 1)"
            var sheetFile = FileDocument(fileName: (FileNames.sanitize(sheetName) ?? "Sheet \(i + 1)") + ".pdf",
                                         fileSize: pageData.count, checksum: Checksum.sha256(pageData))
            sheetFile.category = "Drawing"
            sheetFile.needsReview = false
            sheetFile.text = String(text.prefix(TextReader.limit)).nilIfEmpty
            sheetFile.assetID = assetIDs.first
            var drawing = Drawing(number: tb.number, title: tb.title ?? "Sheet \(i + 1)", revision: tb.revision)
            drawing.fileID = sheetFile.id
            drawing.setID = set.id
            drawing.sheetNumber = i + 1
            drawing.assetIDs = assetIDs
            drawing.assetTypeIDs = typeIDs
            store.saveBlob(id: sheetFile.id, data: pageData,
                           thumbnail: Thumbnails.render(page, maxPixels: 480).flatMap { Thumbnails.jpeg($0) })
            store.change {
                $0.files[sheetFile.id] = sheetFile
                $0.drawings[drawing.id] = drawing
            }
            progress(Double(i + 1) / Double(pdf.pageCount))
        }
        return set.id
    }
}
