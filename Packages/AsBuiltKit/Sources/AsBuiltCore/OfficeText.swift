import Foundation

/// The text inside Word, Excel and PowerPoint files (0.12), which are zips of XML: a document's words, a workbook's sheet
/// names and cells, a presentation's slides in order. Old .doc and .xls files aren't, and give nothing.
public enum OfficeText {
    public static let extensions: Set<String> = ["docx", "docm", "xlsx", "xlsm", "pptx"]

    /// `inflate` undoes the zip's compression (raw deflate), given the size it should come to.
    public static func read(_ data: Data, extension ext: String, limit: Int, inflate: (Data, Int) -> Data?) -> String? {
        let zip = ZipReader(data)
        func xml(_ name: String) -> Data? { zip.data(name, inflate: inflate) }
        var out = ""
        switch ext.lowercased() {
        case "docx", "docm":
            out = xml("word/document.xml").map { text(in: $0, tag: "w:t", breaks: ["w:p"], limit: limit) } ?? ""
        case "xlsx", "xlsm":
            if let book = xml("xl/workbook.xml") { out = sheetNames(in: book).joined(separator: ", ") + "\n" }
            if let cells = xml("xl/sharedStrings.xml") { out += text(in: cells, tag: "t", breaks: ["si"], limit: limit) }
        case "pptx":
            func number(_ s: String) -> Int { Int(s.filter(\.isNumber)) ?? 0 }
            for name in zip.names.filter({ $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }).sorted(by: { number($0) < number($1) }) {
                guard out.count < limit else { break }
                if let slide = xml(name) { out += text(in: slide, tag: "a:t", breaks: ["a:p"], limit: limit) + "\n" }
            }
        default: return nil
        }
        let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// What's inside every `tag`, with a new line at the end of each of `breaks`. A word split between two runs stays one word.
    static func text(in xml: Data, tag: String, breaks: Set<String>, limit: Int) -> String {
        var out: [UInt8] = [], inside = false
        let bytes = [UInt8](xml), lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">"), slash = UInt8(ascii: "/")
        let open = Array(tag.utf8), ends = breaks.map { Array($0.utf8) }, prefix = tag.contains(":") ? String(tag.split(separator: ":")[0]) + ":" : ""
        let spaces = ["tab", "br", "cr"].map { Array((prefix + $0).utf8) }
        var i = 0
        while i < bytes.count, out.count < limit * 4 {
            guard bytes[i] == lt else {
                if inside { out.append(bytes[i]) }
                i += 1
                continue
            }
            guard let close = bytes[i...].firstIndex(of: gt) else { break }
            let ending = i + 1 < close && bytes[i + 1] == slash
            let from = i + (ending ? 2 : 1)
            let to = bytes[from..<max(from, close)].firstIndex { $0 == slash || $0 <= 32 } ?? max(from, close)
            let name = Array(bytes[from..<to])
            if name == open { inside = !ending && bytes[close - 1] != slash }
            else if ending, ends.contains(name) { out.append(10) }
            else if !ending, spaces.contains(name) { out.append(32) }
            i = close + 1
        }
        return unescape(String(decoding: out, as: UTF8.self))
    }

    static func sheetNames(in xml: Data) -> [String] {
        String(decoding: xml, as: UTF8.self).components(separatedBy: "<sheet ").dropFirst().compactMap { part in
            guard let a = part.range(of: "name=\""), let b = part[a.upperBound...].firstIndex(of: "\"") else { return nil }
            return unescape(String(part[a.upperBound..<b]))
        }
    }

    static func unescape(_ s: String) -> String {
        guard s.contains("&") else { return s }
        return s.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'").replacingOccurrences(of: "&amp;", with: "&")
    }
}

/// Reads files out of a zip by name. Anything damaged, encrypted or bigger than `largest` reads as nothing.
struct ZipReader {
    static let largest = 50 * 1024 * 1024
    private struct Entry { let method: Int, packed: Int, size: Int, header: Int }
    private let bytes: Data
    private var entries: [String: Entry] = [:]
    var names: [String] { Array(entries.keys) }

    private func number(_ at: Int, _ count: Int) -> Int? {
        guard at >= 0, at + count <= bytes.count else { return nil }
        return (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
    }

    init(_ data: Data) {
        bytes = data.startIndex == 0 ? data : Data(data)
        // The directory is at the end, found from a record that may have a comment after it.
        var end = bytes.count - 22
        let stop = max(0, end - 65_535)
        while end >= stop, number(end, 4) != 0x0605_4b50 { end -= 1 }
        guard end >= stop, let count = number(end + 10, 2), var at = number(end + 16, 4) else { return }
        for _ in 0..<count {
            guard number(at, 4) == 0x0201_4b50, let flags = number(at + 8, 2), let method = number(at + 10, 2), let packed = number(at + 20, 4),
                  let size = number(at + 24, 4), let n = number(at + 28, 2), let extra = number(at + 30, 2), let comment = number(at + 32, 2),
                  let header = number(at + 42, 4), at + 46 + n <= bytes.count else { return }
            if flags & 1 == 0 { entries[String(decoding: bytes[(at + 46)..<(at + 46 + n)], as: UTF8.self)] = Entry(method: method, packed: packed, size: size, header: header) }
            at += 46 + n + extra + comment
        }
    }

    func data(_ name: String, inflate: (Data, Int) -> Data?) -> Data? {
        guard let e = entries[name], e.size <= Self.largest, number(e.header, 4) == 0x0403_4b50,
              let n = number(e.header + 26, 2), let extra = number(e.header + 28, 2) else { return nil }
        let from = e.header + 30 + n + extra
        guard from + e.packed <= bytes.count else { return nil }
        let packed = bytes.subdata(in: from..<(from + e.packed))
        switch e.method {
        case 0: return packed
        case 8: return inflate(packed, e.size)
        default: return nil
        }
    }
}
