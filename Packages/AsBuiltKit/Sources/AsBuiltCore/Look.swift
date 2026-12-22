import Foundation

// Small facts the screens show, kept here so they're tested.

/// How much is filed directly on an asset, as in the web app's assets table.
public struct AssetCounts: Equatable, Sendable {
    public var photos = 0
    public var files = 0
    public init(photos: Int = 0, files: Int = 0) { self.photos = photos; self.files = files }

    /// "12 photos · 3 files", leaving out what there's none of; nil when there's nothing.
    public var summary: String? {
        let parts = [photos > 0 ? "\(photos) photo\(photos == 1 ? "" : "s")" : nil,
                     files > 0 ? "\(files) file\(files == 1 ? "" : "s")" : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

extension Archive {
    /// Every asset's counts in one pass, so a long list doesn't go through the archive once a row.
    public func assetCounts() -> [ID: AssetCounts] {
        var counts: [ID: AssetCounts] = [:]
        for m in media.values where m.deletedAt == nil { if let a = m.assetID { counts[a, default: AssetCounts()].photos += 1 } }
        for f in files.values where f.deletedAt == nil { if let a = f.assetID { counts[a, default: AssetCounts()].files += 1 } }
        return counts
    }
}

public enum Contrast {
    /// Whether white text on this colour (0 to 1 each) would be hard to read: true for yellows and other light colours.
    public static func needsDarkText(r: Double, g: Double, b: Double) -> Bool {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b) > 0.4
    }
}
