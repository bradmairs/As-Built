import Foundation

/// The web app's AI document tools (aiDocuments.ts, fileNameSuggest.ts), for the Pro assistant: suggest a file's name,
/// summarise it, read a drawing's register details, name a drawing set. Only a file's text is sent (never the file or
/// its pictures), up to `textLimit` characters, and nothing is saved until the person says so.
public enum AssistantDocuments {
    public static let textLimit = 6000

    static let system = "You help keep an engineering archive (as-built drawings, reports, manuals and photos of assets such as pump stations, pipes and plant). Reply with exactly what is asked and nothing else."

    static func clip(_ text: String?) -> String {
        guard let t = text?.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces), !t.isEmpty else { return "" }
        return String(t.prefix(textLimit))
    }

    // MARK: Suggest a name

    public static func nameRequest(fileName: String, text: String?) -> (system: String, user: String) {
        let t = clip(text)
        return (system, "Based on the content, reply with ONLY a concise descriptive title of at most 8 words, in Title Case, no file extension, no quotes, no punctuation other than hyphens. Include the document type and any project, asset, or reference number that is clearly stated (for example \"Culvert 12 Hydraulic Design Report\" or \"Stormwater Drainage Plan Sheet 3\").\nFile name: \(fileName)" + (t.isEmpty ? "" : "\n\nDocument text:\n\(t)"))
    }

    /// The reply made a safe base name, as the web app's cleanSuggestedTitle: its first line, no quotes or markdown,
    /// no extension, no path characters, at most 100 characters. nil when nothing is left.
    public static func cleanTitle(_ raw: String) -> String? {
        let line = raw.split(separator: "\n").map(String.init).first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        var s = line.replacingOccurrences(of: "^[\"'`*#\\s-]+|[\"'`*\\s.]+$", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\.(pdf|docx?|xlsx?|png|jpe?g|tiff?|dwg)$", with: "", options: [.regularExpression, .caseInsensitive])
        s = String(s.unicodeScalars.map { "<>:\"|?*\\/".unicodeScalars.contains($0) || $0.value < 0x20 ? "-" : Character($0) })
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        s = String(s.prefix(100))
        return s.isEmpty ? nil : s
    }

    // MARK: Summarise

    public static func summaryRequest(fileName: String, text: String?) -> (system: String, user: String)? {
        let t = clip(text)
        guard !t.isEmpty else { return nil }
        return (system, "Summarise this document in 2-4 plain sentences for an engineer deciding whether to open it: what it is, which site/asset/project it concerns, and its key facts or findings. Reply with only the summary.\nFile name: \(fileName)\n\nDocument text:\n\(t)")
    }

    public static func cleanSummary(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"' \n\t"))
        return s.isEmpty ? nil : String(s.prefix(1500))
    }

    // MARK: Drawing details

    public struct DrawingDetails: Equatable, Sendable {
        public var number, title, revision, discipline, status, description: String?
        public var date: Date?
        public init(number: String? = nil, title: String? = nil, revision: String? = nil, discipline: String? = nil,
                    status: String? = nil, description: String? = nil, date: Date? = nil) {
            self.number = number; self.title = title; self.revision = revision; self.discipline = discipline
            self.status = status; self.description = description; self.date = date
        }
        public var isEmpty: Bool { self == DrawingDetails() }
    }

    public static func drawingRequest(fileName: String, text: String?) -> (system: String, user: String) {
        let t = clip(text)
        return (system, "You are reading an engineering drawing for a drawing register. From its title block and content, reply with ONLY a JSON object with these keys (use null when not clearly stated, never guess):\n{\"drawingNumber\": string, \"title\": string, \"revision\": string (just the letter/number, e.g. \"B\"), \"discipline\": one of civil|mechanical|electrical|structural|process|instrumentation|architectural, \"status\": e.g. \"draft\", \"for approval\", \"issued for construction\", \"as built\", \"drawingDate\": \"YYYY-MM-DD\", \"description\": one sentence on what the drawing shows}\nFile name: \(fileName)" + (t.isEmpty ? "" : "\n\nDrawing text:\n\(t)"))
    }

    /// The first JSON object in a reply, as the web app's extractJsonObject.
    public static func jsonObject(_ reply: String) -> [String: Any]? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end,
              let obj = try? JSONSerialization.jsonObject(with: Data(reply[start...end].utf8)) as? [String: Any] else { return nil }
        return obj
    }

    static func short(_ v: Any?, _ max: Int) -> String? {
        guard let s = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty,
              s.range(of: "^(null|none|n/a|unknown|-)$", options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        return String(s.prefix(max))
    }

    /// Only the well-formed fields of the model's JSON, as the web app's cleanDrawingDetails. nil when the reply has no
    /// JSON object.
    public static func cleanDrawing(_ reply: String) -> DrawingDetails? {
        guard let o = jsonObject(reply) else { return nil }
        var d = DrawingDetails()
        d.title = short(o["title"], 200)
        d.number = short(o["drawingNumber"], 60)
        d.revision = short(o["revision"], 20)?.replacingOccurrences(of: "^rev(ision)?\\.?\\s*", with: "", options: [.regularExpression, .caseInsensitive])
        if d.revision?.isEmpty == true { d.revision = nil }
        d.discipline = short(o["discipline"], 40)?.lowercased()
        d.status = short(o["status"], 40)?.lowercased()
        d.description = short(o["description"], 600)
        if let s = short(o["drawingDate"], 10), s.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil,
           let date = CSV.dayOnly(s), AssistantContext.dayUTC(date) == s {
            d.date = date
        }
        return d
    }

    // MARK: Name a drawing set

    public static func setRequest(sheets: [(number: String?, title: String)], coverText: String?, fileName: String) -> (system: String, user: String) {
        let list = sheets.prefix(80).enumerated().map { i, s in
            "\(i + 1). " + (s.number.map { "\($0) — " } ?? "") + s.title
        }.joined(separator: "\n")
        let cover = String(clip(coverText).prefix(3000))
        return (system, "These are the sheets of one engineering drawing set. Reply with ONLY a JSON object {\"name\": the set's name as an engineer would file it — project or site, scope, and set type, at most 10 words, e.g. \"Hillcrest Pump Station Upgrade — Mechanical Drawings\"; \"description\": one sentence on what the set covers}.\nUploaded file name: \(fileName)\nSheets:\n\(list)" + (cover.isEmpty ? "" : "\n\nCover sheet text:\n\(cover)"))
    }

    public static func cleanSetName(_ reply: String) -> (name: String, description: String?)? {
        guard let o = jsonObject(reply), let name = short(o["name"], 150) else { return nil }
        return (name, short(o["description"], 600))
    }
}

extension Drawing {
    /// Puts the assistant's reading into a drawing's empty fields only (as `fillEmpty(from:)` with a title block), and
    /// says which it filled.
    public mutating func fillEmpty(from d: AssistantDocuments.DrawingDetails) -> [String] {
        var filled: [String] = []
        if (number ?? "").isEmpty, let v = d.number { number = v; filled.append("number") }
        if title.trimmingCharacters(in: .whitespaces).isEmpty, let v = d.title { title = v; filled.append("title") }
        if (revision ?? "").isEmpty, let v = d.revision { revision = v; filled.append("revision") }
        if (discipline ?? "").isEmpty, let v = d.discipline { discipline = v; filled.append("discipline") }
        if (status ?? "").isEmpty, let v = d.status { status = v; filled.append("status") }
        if drawingDate == nil, let v = d.date { drawingDate = v; filled.append("date") }
        if (notes ?? "").isEmpty, let v = d.description { notes = v; filled.append("description") }
        return filled
    }
}
