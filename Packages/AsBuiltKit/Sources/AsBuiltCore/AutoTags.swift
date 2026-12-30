import Foundation

/// Tags for what's in a photo or video (Pit, Pipe, Reservoir, Valve…), from a fixed list, so a search for "valve" finds
/// them all and near-duplicates don't pile up. The words come from Vision on the device, a caption, or the assistant.
/// The Engineering Archive's server has the same list and rules (autoTags.ts): change both together.
public enum AutoTags {
    /// Each tag with the words that mean it.
    public static let list: [(tag: String, words: [String])] = [
        ("Pump station", ["pump station", "pumping station", "lift station", "pump house", "pumphouse"]),
        ("Pipe", ["pipe", "pipeline", "pipework", "piping", "water main", "rising main"]),
        ("Pit", ["pit"]),
        ("Chamber", ["chamber", "vault"]),
        ("Manhole", ["manhole", "maintenance hole", "access cover", "access hatch"]),
        ("Valve", ["valve"]),
        ("Pump", ["pump"]),
        ("Hydrant", ["hydrant"]),
        ("Meter", ["water meter", "flow meter", "flowmeter", "electricity meter", "meter box", "meter"]),
        ("Gauge", ["gauge"]),
        ("Reservoir", ["reservoir"]),
        ("Tank", ["tank", "water tower"]),
        ("Dam", ["dam"]),
        ("Spillway", ["spillway"]),
        ("Weir", ["weir"]),
        ("Channel", ["channel", "canal", "aqueduct"]),
        ("Culvert", ["culvert"]),
        ("Bore", ["bore", "borehole", "wellhead"]),
        ("Clarifier", ["clarifier", "settling tank", "sedimentation tank"]),
        ("Motor", ["motor"]),
        ("Generator", ["generator"]),
        ("Electrical", ["control panel", "electrical panel", "electrical cabinet", "control cabinet", "switchboard", "switchgear", "transformer"]),
        ("Solar", ["solar panel", "solar array"]),
        ("Bridge", ["bridge", "footbridge"]),
        ("Road", ["road", "roadway"]),
        ("Building", ["building", "shed"]),
        ("Roof", ["roof"]),
        ("Ladder", ["ladder"]),
        ("Walkway", ["walkway", "catwalk", "gantry", "handrail", "guardrail"]),
        ("Fence", ["fence", "fencing"]),
        ("Excavation", ["excavation", "trench"]),
        ("Excavator", ["excavator", "backhoe", "digger"]),
        ("Crane", ["crane"]),
        ("Sign", ["sign", "signage", "nameplate"]),
        ("Corrosion", ["corrosion", "corroded", "rust", "rusted", "rusty", "rusting"]),
        ("Crack", ["crack", "cracked", "cracking"]),
        ("Leak", ["leak", "leaking", "leakage", "seepage"]),
        ("Damage", ["damage", "damaged", "broken"]),
        ("Erosion", ["erosion", "eroded"]),
        ("Vegetation", ["vegetation", "overgrown", "weeds"]),
    ]

    public static let maximum = 8
    /// More words than this in a picture and it's a page or a drawing, not a plate or a sign: naming a valve doesn't show one.
    public static let mostWordsOnASign = 12

    private static let negations: Set<String> = ["no", "not", "without", "never"]
    /// Where a "no" stops: "no corrosion on the tank" still has a tank.
    private static let places: Set<String> = ["on", "in", "at", "near", "beside", "inside", "under", "above", "around", "along", "next", "behind"]
    private static let counts: Set<String> = ["a", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                                              "several", "few", "many", "cubic", "square", "per"]
    private static let breaks: Set<String> = ["but", "with", "and"]
    /// Longest first, so "pump station" is one thing and not also a pump.
    private static let phrases: [(tag: String, words: [String])] = list.flatMap { t in t.words.map { (t.tag, $0.split(separator: " ").map(String.init)) } }
        .enumerated().sorted { ($1.element.1.count, $0.offset) < ($0.element.1.count, $1.offset) }.map(\.element)

    /// The tags a sentence names, in the order they appear. "No visible corrosion" and "two meters deep" name none.
    public static func tags(in text: String?) -> [String] {
        var found: [(at: Int, tag: String)] = []
        var offset = 0
        for words in clauses(text ?? "") {
            var used: Set<Int> = []
            for p in phrases where p.words.count <= words.count {
                for i in 0...(words.count - p.words.count) {
                    let last = p.words.count - 1
                    guard p.words.indices.allSatisfy({ k in
                        !used.contains(i + k) && (k == last ? same(words[i + k], p.words[k]) : words[i + k] == p.words[k])
                    }), !denied(words, i) else { continue }
                    if last == 0, p.tag == "Meter", i > 0, counts.contains(words[i - 1]) || words[i - 1].first!.isNumber { continue }
                    used.formUnion(i...(i + last))
                    found.append((offset + i, p.tag))
                }
            }
            offset += words.count
        }
        var seen: Set<String> = []
        return Array(found.sorted { $0.at < $1.at }.map(\.tag).filter { seen.insert($0).inserted }.prefix(maximum))
    }

    /// From what the device saw: Vision's own labels ("fire_hydrant"), and the words on a sign or nameplate.
    public static func tags(labels: [String], signs: String?) -> [String] {
        let named = labels.flatMap { tags(in: $0.replacingOccurrences(of: "_", with: " ")) }
        let words = (signs ?? "").split(whereSeparator: \.isWhitespace)
        let read = words.count <= mostWordsOnASign ? tags(in: words.joined(separator: " ")) : []
        var seen: Set<String> = []
        return Array((named + read).filter { seen.insert($0).inserted }.prefix(maximum))
    }

    /// The list's own spelling of a tag, if it's on it.
    public static func known(_ tag: String) -> String? { list.first { $0.tag.lowercased() == tag.lowercased() }?.tag }

    /// A "no" only reaches to the end of its own clause.
    private static func clauses(_ text: String) -> [[String]] {
        var out: [[String]] = [[]]
        for part in text.lowercased().split(whereSeparator: { ".,;:!?".contains($0) || $0.isNewline }) {
            for w in part.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map(String.init) {
                if breaks.contains(w) { out.append([]) } else { out[out.count - 1].append(w) }
            }
            out.append([])
        }
        return out.filter { !$0.isEmpty }
    }

    private static func same(_ word: String, _ wanted: String) -> Bool { word == wanted || word == wanted + "s" || word == wanted + "es" }

    private static func denied(_ words: [String], _ i: Int) -> Bool {
        for w in words[..<i].reversed() {
            if negations.contains(w) { return true }
            if places.contains(w) { return false }
        }
        return false
    }
}

extension Archive {
    /// Adds tags to a photo, keeping its own. A tag already in the archive keeps its spelling ("valve" isn't joined by
    /// "Valve"). Marks it as done, so a tag someone takes off isn't put back.
    public mutating func addAutoTags(_ names: [String], to id: ID, at now: Date = Date()) {
        guard var m = media[id] else { return }
        let spelled = names.isEmpty ? [:] : Dictionary(tags.map { ($0.name.lowercased(), $0.name) }, uniquingKeysWith: { a, _ in a })
        for name in names where !m.tags.contains(where: { $0.lowercased() == name.lowercased() }) {
            m.tags.append(spelled[name.lowercased()] ?? name)
        }
        m.autoTaggedAt = now
        media[id] = m
    }

    /// Photos and videos not looked at for tags yet, newest first.
    public var untagged: [ID] { liveMedia.filter { $0.autoTaggedAt == nil }.map(\.id) }

    // MARK: Filing and reviewing

    /// Files photos and videos on an asset, or on none. Filing isn't reviewing: what's waiting in Review stays there, to
    /// be named and tagged, until it's marked reviewed.
    public mutating func file(media ids: some Sequence<ID>, on assetID: ID?) {
        for id in ids { media[id]?.assetID = assetID }
    }

    public mutating func review(media ids: some Sequence<ID>, done: Bool) {
        for id in ids { media[id]?.needsReview = !done }
    }

    // MARK: Naming many at once

    /// The names these would get, extensions kept and no two photos on one asset the same: the second is "…-2".
    public func newNames(_ bases: [(id: ID, base: String)]) -> [ID: String] {
        let renaming = Set(bases.map(\.id))
        var taken: [ID?: Set<String>] = [:]
        for m in liveMedia where !renaming.contains(m.id) { taken[m.assetID, default: []].insert(m.fileName.lowercased()) }
        var out: [ID: String] = [:]
        for (id, base) in bases {
            guard let m = media[id], var name = FileNames.rename(m.fileName, to: base) else { continue }
            var n = 2
            while taken[m.assetID, default: []].contains(name.lowercased()), let next = FileNames.rename(m.fileName, to: "\(base)-\(n)") {
                name = next
                n += 1
            }
            taken[m.assetID, default: []].insert(name.lowercased())
            out[id] = name
        }
        return out
    }

    public mutating func rename(media names: [ID: String]) {
        for (id, name) in names { media[id]?.fileName = name }
    }
}

extension FileNames {
    /// Whether a name is one a camera, phone or this app gave it, rather than one somebody chose: "IMG_0042.HEIC",
    /// "DSC01234.JPG", "PXL_20261002_031500.jpg", "Reservoir 2 2026-10-02 0930.jpg", a UUID.
    public static func isAutomatic(_ fileName: String) -> Bool {
        let base = (fileName as NSString).deletingPathExtension
        let patterns = [
            "^(img|dsc|dscn|dscf|pxl|mvimg|vid|mov|dji|gopr|gh|gx)[ _-]?[0-9e][0-9_-]*(wa[0-9]+|mp|~[0-9]+)?$",
            "^(screenshot|image|photo|video)[ _-]?[0-9][0-9 _.:-]*( at [0-9 _.:apm-]+)?$",
            "^[0-9 _.()-]+$",
            "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
            " [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{4,6}$",  // this app's own, for a photo taken on an asset
        ]
        return patterns.contains { base.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }
}
