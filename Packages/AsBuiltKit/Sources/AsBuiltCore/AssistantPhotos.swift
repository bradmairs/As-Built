import Foundation

/// The web app's photo analysis (aiAnalysis.ts), for the Pro assistant: what a photo shows, in one sentence, and from
/// that a tidy file name and the asset it may be of. As-Built also asks for tags. The app sends a small JPEG with no
/// metadata, only for photos the person picks and once they've allowed pictures. It's all advice: nothing is saved
/// until they say so.
public enum AssistantPhotos {
    /// The longest side of the copy that's sent.
    public static let maxPixels = 1024
    public static let maxTags = 8
    /// How many of the archive's tags go along as examples, the most used first.
    public static let tagHints = 60

    public struct Suggestion: Equatable, Sendable {
        public var caption: String
        /// Tags the photo doesn't have yet, spelled as the archive spells them.
        public var tags: [String]
        /// A name without its extension.
        public var name: String
        /// A guess at the asset, only for a photo that isn't filed.
        public var assetID: ID?
    }

    public static func request(archive: Archive) -> (system: String, user: String) {
        let tags = archive.tags.sorted { $0.count > $1.count }.prefix(tagHints).map(\.name)
        let own = Set(tags.map { $0.lowercased() })
        let usual = AutoTags.list.map(\.tag).filter { !own.contains($0.lowercased()) }
        let hint = " Prefer these tags where they fit: \((tags + usual).joined(separator: ", "))."
        return ("You label photos and video stills for an engineering archive (water, wastewater, roads, structures and plant). Reply with exactly what is asked and nothing else.",
                "Reply with ONLY a JSON object {\"description\": string, \"tags\": [string]}.\n\"description\": one short factual sentence (10-15 words) on the equipment, structure or scene visible, for example \"Underground valve chamber with blue gate valve\" or \"Concrete dam spillway with water flowing over it\". If it isn't infrastructure (a map, a document, a selfie), describe what it actually is. Describe only the generic equipment or scene: never a town, site or asset name, even if a sign or label shows one, and never who a person is.\n\"tags\": up to \(maxTags) short tags for the equipment and any visible defect (such as corrosion, cracking, leak, vegetation, damage). Only what is clearly visible: an empty list is fine.\(hint)")
    }

    /// The reply made into a suggestion for one photo. nil when there's no description in it.
    public static func suggestion(_ reply: String, for item: MediaItem, archive: Archive, calendar: Calendar = .current) -> Suggestion? {
        let object = AssistantDocuments.jsonObject(reply)
        // Small local models often answer with the sentence alone, as the web app expects.
        let raw = object == nil && !reply.contains("{") ? reply : object?["description"] as? String
        guard let caption = clean(raw) else { return nil }
        let known = Dictionary(archive.tags.map { ($0.name.lowercased(), $0.name) }, uniquingKeysWith: { first, _ in first })
        var seen = Set(item.tags.map { $0.lowercased() })
        var tags: [String] = []
        for value in object?["tags"] as? [Any] ?? [] {
            guard tags.count < maxTags, let t = AssistantDocuments.short(value, 40)?.lowercased(), seen.insert(t).inserted else { continue }
            tags.append(known[t] ?? AutoTags.known(t) ?? t)
        }
        // And what its own sentence names, which a small model often leaves out of the tags.
        for t in AutoTags.tags(in: caption) where tags.count < maxTags && seen.insert(t.lowercased()).inserted {
            tags.append(known[t.lowercased()] ?? t)
        }
        return Suggestion(caption: caption, tags: tags, name: name(caption, date: item.date, calendar: calendar),
                          assetID: item.assetID == nil ? matchAsset(caption, in: archive.liveAssets) : nil)
    }

    static func clean(_ raw: String?) -> String? {
        guard let line = raw?.split(whereSeparator: \.isNewline).map(String.init)
            .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }
        let s = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"'`* \t"))
        return AssistantDocuments.short(s, 300)
    }

    /// The web app's slugify: the first six words, lowercase, joined with hyphens.
    static func slug(_ text: String, maxWords: Int = 6, maxLength: Int = 50) -> String {
        let plain = text.lowercased().replacingOccurrences(of: "[^a-z0-9\\s-]", with: "", options: .regularExpression)
        let words = plain.split(whereSeparator: \.isWhitespace).prefix(maxWords)
        return String(words.joined(separator: "-").prefix(maxLength))
            .replacingOccurrences(of: "-+$", with: "", options: .regularExpression)
    }

    /// "2024-03-05_143000_underground-valve-chamber-with-blue-gate": when, then what. No asset or place, as the web
    /// app: those are guesses, and wrong in a name more often than helpful.
    static func name(_ caption: String, date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let time = String(format: "%02d%02d%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        let what = slug(caption)
        return [day, time, what.isEmpty ? "photo" : what].joined(separator: "_")
    }

    /// The web app's matchAsset: the asset with the most name words (three letters or more) in the description.
    static func matchAsset(_ description: String, in assets: [Asset]) -> ID? {
        let text = description.lowercased()
        var best: (id: ID, score: Int)?
        for asset in assets {
            let words = asset.name.lowercased().split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.filter { $0.count >= 3 }
            let score = words.filter { text.contains($0) }.count
            if score > 0 && score > (best?.score ?? 0) { best = (asset.id, score) }
        }
        return best?.id
    }
}

extension Archive {
    /// Keeps a suggestion's caption and tags: the caption only where there's none, and never a tag twice. The name and
    /// asset are for the person to choose one at a time.
    public mutating func keep(_ s: AssistantPhotos.Suggestion, for id: ID) {
        guard var m = media[id] else { return }
        if (m.caption ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { m.caption = s.caption }
        for tag in s.tags where !m.tags.contains(where: { $0.lowercased() == tag.lowercased() }) { m.tags.append(tag) }
        media[id] = m
    }
}
