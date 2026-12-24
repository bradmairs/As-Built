import Foundation

/// What the assistant is told: the archive's records that match a question, in plain lines, each with a reference the
/// app turns into a link (`[asset:ID]`, `[drawing:ID]`, `[file:ID]`, `[media:ID]`). Only what AssistantConsent lists
/// goes in: never the pictures or files themselves, never coordinates.
public enum AssistantContext {
    public static let fileTextLimit = 1500
    static let perKind = 12

    /// Words too common to say what a question is about.
    static let stopWords: Set<String> = [
        "a", "an", "and", "any", "are", "at", "be", "by", "can", "did", "do", "does", "for", "from", "has", "have", "how",
        "i", "in", "is", "it", "its", "last", "me", "my", "of", "on", "or", "show", "that", "the", "there", "this", "to",
        "was", "we", "were", "what", "when", "where", "which", "who", "why", "with", "you", "all", "about", "find", "list",
        "our", "photos", "photo", "pictures", "drawing", "drawings", "file", "files", "asset", "assets", "tell", "give",
    ]

    /// The words of a question worth searching for.
    public static func keywords(_ question: String) -> [String] {
        // Without the punctuation around them: "penstock?" is a question about the penstock.
        Search.words(question).map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { $0.count > 1 && !stopWords.contains($0) }
    }

    /// How well a record's fields match: the number of keywords found in them (prefixes count, so "inspect" finds
    /// "inspection").
    static func score(_ words: [String], _ fields: [String?]) -> Int {
        let hay = Search.fold(fields.compactMap { $0 }.joined(separator: " "))
        return words.reduce(0) { $0 + (hay.contains($1) ? 1 : 0) }
    }

    static func top<T>(_ items: [T], _ words: [String], _ fields: (T) -> [String?]) -> [T] {
        guard !words.isEmpty else { return [] }
        return items.map { ($0, score(words, fields($0))) }.filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }.prefix(perKind).map(\.0)
    }

    /// A day as "yyyy-MM-dd" in UTC, to check one read back.
    static func dayUTC(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func day(_ d: Date?) -> String {
        guard let d else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func line(_ archive: Archive, asset a: Asset, now: Date) -> String {
        var parts = ["[asset:\(a.id)] \(archive.path(of: a.id))"]
        if let t = archive.type(of: a) { parts.append("type \(t.label)") }
        if let addr = a.address { parts.append("at \(addr)") }
        if let i = a.inspectionIntervalDays {
            parts.append("inspected every \(i) days, last \(day(a.lastInspectedAt))")
            if let due = archive.inspectionDue(for: a, now: now) {
                parts.append(due.overdue ? "OVERDUE since \(day(due.dueAt))" : "next due \(day(due.dueAt))")
            }
        }
        parts.append("\(archive.media(on: a.id).count) photos/videos, \(archive.files(on: a.id).count) files, \(archive.drawings(for: a.id).count) drawings")
        if let n = a.notes, !n.isEmpty { parts.append("notes: \(n)") }
        return parts.joined(separator: "; ")
    }

    static func line(_ archive: Archive, media m: MediaItem) -> String {
        var parts = ["[media:\(m.id)] \(m.kind.rawValue) \(m.fileName), taken \(day(m.capturedAt))"]
        if let a = archive.asset(m.assetID) { parts.append("on \(a.name)") }
        if let p = m.placeName { parts.append("near \(p)") }
        if let c = m.caption { parts.append("caption: \(c)") }
        if !m.tags.isEmpty { parts.append("tags: \(m.tags.joined(separator: ", "))") }
        return parts.joined(separator: "; ")
    }

    static func line(_ archive: Archive, drawing d: Drawing) -> String {
        var parts = ["[drawing:\(d.id)] \(d.displayName)"]
        if let s = d.discipline { parts.append("discipline \(s)") }
        if let s = d.status { parts.append("status \(s)") }
        if let dt = d.drawingDate { parts.append("dated \(day(dt))") }
        let on = d.assetIDs.compactMap { archive.asset($0)?.name } + d.assetTypeIDs.compactMap { archive.assetTypes[$0].map { "every \($0.label)" } }
        if !on.isEmpty { parts.append("applies to \(on.joined(separator: ", "))") }
        if let t = d.fileID.flatMap({ archive.files[$0]?.text }) { parts.append("text on the sheet: \(String(t.prefix(fileTextLimit)))") }
        return parts.joined(separator: "; ")
    }

    static func line(_ archive: Archive, file f: FileDocument) -> String {
        var parts = ["[file:\(f.id)] \(f.fileName)"]
        if let c = f.category { parts.append(c) }
        if let r = f.revisionLabel { parts.append("rev \(r)") }
        parts.append("added \(day(f.importedAt))")
        if let a = archive.asset(f.assetID) { parts.append("on \(a.name)") }
        if let n = f.notes { parts.append("notes: \(n)") }
        if let t = f.text { parts.append("text: \(String(t.prefix(fileTextLimit)))") }
        return parts.joined(separator: "; ")
    }

    /// The archive at a glance, and the records that match the question.
    public static func archiveFacts(_ archive: Archive, question: String, now: Date = Date()) -> String {
        let words = keywords(question)
        let s = archive.dashboard(now: now)
        var out = ["Today is \(day(now)).",
                   "The archive has \(s.assets) assets, \(s.totalMedia) photos and videos, \(s.drawings) drawings and \(s.files) files; \(s.overdueInspections) inspections are overdue."]
        let due = archive.inspectionsDue(now: now).filter(\.overdue).prefix(10)
        if !due.isEmpty { out.append("Overdue inspections: " + due.map { "[asset:\($0.id)] \($0.name) (due \(day($0.dueAt)))" }.joined(separator: "; ")) }
        let types = archive.sortedTypes.map(\.label)
        if !types.isEmpty { out.append("Asset types: \(types.joined(separator: ", ")).") }

        let assets = top(archive.liveAssets, words) { a in [a.name, a.notes, a.address, archive.type(of: a)?.label, a.parentID.flatMap { archive.assets[$0]?.name }] }
        let drawings = top(archive.liveDrawings, words) { d in
            [d.number, d.title, d.revision, d.discipline, d.status, d.notes, d.fileID.flatMap { archive.files[$0]?.text }]
                + d.assetIDs.map { archive.asset($0)?.name } + d.assetTypeIDs.map { archive.assetTypes[$0]?.label }
        }
        let files = top(archive.liveFiles.filter { f in !archive.drawings.values.contains { $0.fileID == f.id } }, words) { f in
            [f.fileName, f.category, f.notes, f.revisionLabel, f.text, archive.asset(f.assetID)?.name]
        }
        let media = top(archive.liveMedia, words) { m in
            [m.fileName, m.caption, m.placeName, m.sourceFolder, archive.asset(m.assetID)?.name] + m.tags
        }
        if !assets.isEmpty { out.append("\nMatching assets:\n" + assets.map { line(archive, asset: $0, now: now) }.joined(separator: "\n")) }
        if !drawings.isEmpty { out.append("\nMatching drawings:\n" + drawings.map { line(archive, drawing: $0) }.joined(separator: "\n")) }
        if !files.isEmpty { out.append("\nMatching files:\n" + files.map { line(archive, file: $0) }.joined(separator: "\n")) }
        if !media.isEmpty { out.append("\nMatching photos and videos:\n" + media.map { line(archive, media: $0) }.joined(separator: "\n")) }
        if assets.isEmpty && drawings.isEmpty && files.isEmpty && media.isEmpty {
            out.append("\nNothing in the archive matches the question's words.")
        }
        return out.joined(separator: "\n")
    }

    public static let askSystem = """
    You are the assistant in As-Built, an engineering archive app for site photos, drawings, files and the assets \
    (sites, structures and equipment) they belong to. Answer the person's question from the archive facts given with \
    it, briefly and plainly. When you mention an asset, drawing, file or photo, include its reference exactly as given, \
    like [asset:ID], so the app can link it; never make one up. If the facts don't answer the question, say what's \
    missing rather than guessing. You give guidance, not engineering sign-off.
    """

    /// The request's system prompt and user message for a question.
    public static func ask(_ question: String, archive: Archive, now: Date = Date()) -> (system: String, user: String) {
        (askSystem, "Archive facts:\n\(archiveFacts(archive, question: question, now: now))\n\nQuestion: \(question)")
    }

    /// How many of a set's sheets are listed, so a very big set still fits in a request.
    static let setSheetLimit = 200

    /// A question about one drawing set: every sheet's number and title, and the text of the sheets that match it.
    public static func askSet(_ question: String, setID: ID, archive: Archive) -> (system: String, user: String)? {
        guard let set = archive.drawingSets[setID], set.deletedAt == nil else { return nil }
        let sheets = archive.sheets(of: setID)
        guard !sheets.isEmpty else { return nil }
        let matching = top(sheets, keywords(question)) { d in
            [d.number, d.title, d.discipline, d.notes, d.fileID.flatMap { archive.files[$0]?.text }]
        }
        var out = ["Drawing set: \(set.name)"]
        if let n = set.notes, !n.isEmpty { out.append("About it: \(n)") }
        out.append("Its \(sheets.count) sheets:\n" + sheets.prefix(setSheetLimit).map { d in
            "[drawing:\(d.id)] sheet \(d.sheetNumber.map(String.init) ?? "?"): \(d.displayName)"
        }.joined(separator: "\n"))
        if sheets.count > setSheetLimit { out.append("(Only the first \(setSheetLimit) are listed.)") }
        out.append(matching.isEmpty ? "No sheet's text matches the question's words."
                                    : "The sheets that match the question:\n" + matching.map { line(archive, drawing: $0) }.joined(separator: "\n"))
        return (askSystem, "Facts about one drawing set:\n" + out.joined(separator: "\n\n") + "\n\nQuestion: \(question)")
    }

    public static let reportSystem = """
    You draft site visit reports for engineers in As-Built. From the facts given, write a concise report in Markdown \
    with these headings: Summary, Observations, Follow-up actions, Records. Base every observation on the photos' \
    captions, tags and dates and the notes given; don't invent findings. Where the facts are thin, say what should be \
    checked on site. Refer to photos and files with their references exactly as given, like [media:ID]. It is a draft \
    for the engineer to check and edit, not a sign-off.
    """

    /// The facts for a site visit report on an asset (and its parts), from what was captured between two days.
    public static func report(assetID: ID, archive: Archive, from start: Date, to end: Date, visit: Visit? = nil, now: Date = Date()) -> (system: String, user: String)? {
        guard let a = archive.asset(assetID) else { return nil }
        let media = visit.map { archive.media(of: $0.id) } ?? archive.media(on: assetID, includingChildren: true).filter { $0.date >= start && $0.date <= end }
            .sorted { $0.date < $1.date }
        let files = visit.map { archive.files(of: $0.id) } ?? archive.files(on: assetID).filter { $0.importedAt >= start && $0.importedAt <= end }
        var out = ["Asset: " + line(archive, asset: a, now: now)]
        let parts = archive.children(of: assetID)
        if !parts.isEmpty { out.append("Parts: " + parts.map { "[asset:\($0.id)] \($0.name)" }.joined(separator: ", ")) }
        out.append("Visit period: \(day(start)) to \(day(end)).")
        out.append(media.isEmpty ? "No photos or videos from this period." : "Photos and videos from this period:\n" + media.prefix(80).map { line(archive, media: $0) }.joined(separator: "\n"))
        if !files.isEmpty { out.append("Files added in this period:\n" + files.map { line(archive, file: $0) }.joined(separator: "\n")) }
        // 0.15: what was written down and checked on the visit, as the draft made on the device has it.
        if let visit { out.append("Recorded on the visit:\n" + archive.visitDraft(visit)) }
        let notes = archive.notes(assetID: assetID)
        if !notes.isEmpty { out.append("Linked notes: " + notes.map { $0.label.isEmpty ? $0.url : $0.label }.joined(separator: ", ")) }
        return (reportSystem, out.joined(separator: "\n\n") + "\n\nDraft the site visit report.")
    }
}

/// A reply split into text and links, for showing it with the references tappable.
public enum AssistantLinks {
    public enum Kind: String, Sendable { case asset, drawing, file, media }

    public enum Piece: Equatable, Sendable {
        case text(String)
        case link(Kind, ID)
    }

    public static func pieces(_ text: String) -> [Piece] {
        let pattern = try! NSRegularExpression(pattern: #"\[(asset|drawing|file|media):([A-Za-z0-9\-]+)\]"#)
        var out: [Piece] = []
        var cursor = text.startIndex
        for m in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(m.range, in: text), let k = Range(m.range(at: 1), in: text),
                  let id = Range(m.range(at: 2), in: text), let kind = Kind(rawValue: String(text[k])) else { continue }
            if cursor < whole.lowerBound { out.append(.text(String(text[cursor..<whole.lowerBound]))) }
            out.append(.link(kind, String(text[id])))
            cursor = whole.upperBound
        }
        if cursor < text.endIndex { out.append(.text(String(text[cursor...]))) }
        return out
    }
}
