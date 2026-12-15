import Foundation

/// Reads a drawing's title block from the text on its sheet (a PDF's text layer, or OCR of a scan), to suggest its
/// number, revision and title when a drawing set is split into sheets. Suggestions only: the person checks them.
/// (The Engineering Archive asks an AI model for this; on the device, rules do it, free and offline.)
public struct TitleBlock: Hashable, Sendable {
    public var number: String?
    public var revision: String?
    public var title: String?
    public var sheet: String?

    public init(number: String? = nil, revision: String? = nil, title: String? = nil, sheet: String? = nil) {
        self.number = number; self.revision = revision; self.title = title; self.sheet = sheet
    }

    public static func read(_ text: String) -> TitleBlock {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var tb = TitleBlock()
        tb.number = labelled(lines, labels: ["DRAWING NO", "DRAWING NUMBER", "DWG NO", "DWG NUMBER", "DRG NO", "DRAWING"], value: numberPattern)
            ?? firstMatch(lines.reversed(), numberPattern)
        tb.revision = labelled(lines, labels: ["REVISION", "REV"], value: #"^[A-Z]{1,2}\d{0,2}$|^\d{1,2}$|^P\d{1,2}$"#)
        tb.title = labelledText(lines, labels: ["DRAWING TITLE", "TITLE"])
        tb.sheet = labelled(lines, labels: ["SHEET"], value: #"^\d{1,3}( ?(OF|/) ?\d{1,3})?$"#)
        return tb
    }

    /// Engineering drawing numbers: letters and digits in groups joined by dashes, with at least two digits, e.g.
    /// "WS-001", "GVW-C-1234-02", "10234-DWG-0101".
    static let numberPattern = #"^(?=.*\d.*\d)[A-Z0-9]{1,8}(-[A-Z0-9]{1,8}){1,5}$"#

    static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func firstMatch<S: Sequence>(_ lines: S, _ pattern: String) -> String? where S.Element == String {
        for line in lines {
            for token in line.split(separator: " ").map(String.init) where matches(token, pattern) { return token.uppercased() }
        }
        return nil
    }

    /// The value after a label on the same line ("REV: B", "DRAWING NO. WS-001") or on the next line.
    static func labelled(_ lines: [String], labels: [String], value pattern: String) -> String? {
        for (i, line) in lines.enumerated() {
            let upper = line.uppercased()
            for label in labels {
                guard let r = upper.range(of: label), r.lowerBound == upper.startIndex || !upper[upper.index(before: r.lowerBound)].isLetter else { continue }
                let after = upper[r.upperBound...]
                if let next = after.first, next.isLetter { continue }  // "REVIEW", "DRAWINGS"
                let rest = after.trimmingCharacters(in: CharacterSet(charactersIn: " .:#-\t"))
                if matches(rest, pattern) { return rest }
                if let token = rest.split(separator: " ").first.map(String.init), matches(token, pattern) { return token }
                if rest.isEmpty, i + 1 < lines.count {
                    let nextToken = lines[i + 1].uppercased().split(separator: " ").first.map(String.init) ?? ""
                    if matches(nextToken, pattern) { return nextToken }
                }
            }
        }
        return nil
    }

    static func labelledText(_ lines: [String], labels: [String]) -> String? {
        for (i, line) in lines.enumerated() {
            let upper = line.uppercased()
            for label in labels where upper.hasPrefix(label) {
                let rest = String(line.dropFirst(label.count)).trimmingCharacters(in: CharacterSet(charactersIn: " .:-\t"))
                let value = rest.isEmpty && i + 1 < lines.count ? lines[i + 1] : rest
                let clean = value.trimmingCharacters(in: .whitespaces)
                if clean.count >= 3 { return String(clean.prefix(120)) }
            }
        }
        return nil
    }
}
