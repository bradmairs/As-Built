import Foundation

public enum FileCategory {
    public static let all = ["Drawing", "Report", "Spreadsheet", "Document", "Photo", "Model", "Archive", "Other"]

    /// A first guess at a file's category from its name, which the person can change.
    public static func guess(_ fileName: String) -> String {
        let name = fileName.lowercased()
        let ext = (name as NSString).pathExtension
        switch ext {
        case "dwg", "dxf", "dgn", "dwf": return "Drawing"
        case "xls", "xlsx", "xlsm", "csv", "numbers": return "Spreadsheet"
        case "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp", "gif", "bmp": return "Photo"
        case "ifc", "rvt", "skp", "3dm", "obj", "stl", "usdz": return "Model"
        case "zip", "7z", "rar", "tar", "gz": return "Archive"
        case "pdf":
            if name.range(of: #"(^|[^a-z])(dwg|drg|drawing|sheet|plan|section|elevation|detail)([^a-z]|$)"#, options: .regularExpression) != nil
                || name.range(of: #"[a-z]{1,5}[-_ ]?\d{2,5}[-_ ]?(rev|r)?[-_ ]?[a-z0-9]?\.pdf$"#, options: .regularExpression) != nil
                && name.range(of: "report", options: .caseInsensitive) == nil {
                return "Drawing"
            }
            if name.contains("report") || name.contains("assessment") || name.contains("inspection") { return "Report" }
            return "Document"
        case "doc", "docx", "pages", "txt", "md", "rtf", "odt": return "Document"
        default: return "Other"
        }
    }

    public static func isPicture(_ fileName: String) -> Bool { guess(fileName) == "Photo" }
}

public enum FileNames {
    public static let photoExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "bmp", "webp", "gif", "dng"]
    public static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "avi", "mkv", "3gp"]

    public static func mediaKind(_ fileName: String) -> MediaKind? {
        let ext = (fileName as NSString).pathExtension.lowercased()
        if photoExtensions.contains(ext) { return .photo }
        if videoExtensions.contains(ext) { return .video }
        return nil
    }

    /// A name safe on any disk or share: no path or reserved characters, no trailing dots or spaces
    /// (the Engineering Archive's sanitizeBaseName). nil when nothing is left.
    public static func sanitize(_ raw: String) -> String? {
        var s = raw.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        s = String(s.unicodeScalars.map { c -> Character in
            ("<>:\"|?*".unicodeScalars.contains(c) || c.value < 0x20) ? "_" : Character(c)
        })
        s = s.trimmingCharacters(in: .whitespaces)
        while let last = s.last, last == "." || last == " " { s.removeLast() }
        s = String(s.prefix(150)).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? nil : s
    }

    /// Renames keeping the extension: rename("IMG_0042.HEIC", to: "Valve chamber") is "Valve chamber.HEIC".
    public static func rename(_ fileName: String, to base: String) -> String? {
        guard let clean = sanitize(base) else { return nil }
        let ext = (fileName as NSString).pathExtension
        return ext.isEmpty ? clean : "\(clean).\(ext)"
    }

    /// A name for a photo taken in the app: "Pump Station 4 2026-12-15 0930".
    public static func capture(asset: String?, date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(format: "%04d-%02d-%02d %02d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        return [asset.flatMap(sanitize), stamp].compactMap { $0 }.joined(separator: " ")
    }
}
