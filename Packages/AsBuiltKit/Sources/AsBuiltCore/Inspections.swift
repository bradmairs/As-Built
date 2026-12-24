import Foundation

// 0.8 (Pro): inspection checklists. A checklist is a list of things to check, for one type of asset or any. Carrying
// one out on an asset makes an inspection, which keeps its own copy of the checks: editing the checklist later never
// changes what was inspected.

public struct Checklist: Record, Hashable, Identifiable {
    public struct Item: Codable, Hashable, Identifiable, Sendable {
        public var id: ID
        public var text: String
        public init(id: ID = newID(), text: String) { self.id = id; self.text = text }
    }

    public init() {}
    public var id: ID = newID()
    public var name: String = ""
    /// The type of asset it's for; nil for any.
    public var typeID: ID?
    public var items: [Item] = []
    public var createdAt: Date = Date()

    public init(id: ID = newID(), name: String, typeID: ID? = nil, items: [String]) {
        self.id = id; self.name = name; self.typeID = typeID; self.items = items.map { Item(text: $0) }
    }

    /// The checks as text, one to a line, which is how they're written and edited.
    public var text: String {
        get { items.map(\.text).joined(separator: "\n") }
        set {
            var old = items
            items = newValue.split(whereSeparator: \.isNewline).compactMap { line in
                let t = Self.clean(String(line))
                guard !t.isEmpty else { return nil }
                // The same check keeps its id wherever it moves to.
                if let i = old.firstIndex(where: { $0.text == t }) { return old.remove(at: i) }
                return Item(text: t)
            }
        }
    }

    /// A line pasted from elsewhere without its bullet or tick box ("- ", "• ", "[ ] ").
    static func clean(_ line: String) -> String {
        line.replacingOccurrences(of: #"^\s*([-*•]\s+)?(\[[ xX]?\]\s*)?"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Checklists to start from. General ones, for the person to make their own.
    public static let starters: [(name: String, items: [String])] = [
        ("Pump station", ["Site access, fencing and signs", "Wet well: debris, fat and level", "Pumps: noise, vibration and leaks",
                          "Valves operate freely", "Pipework and supports: corrosion and leaks", "Switchboard: condition and alarms",
                          "Odour and ventilation", "Lifting gear and covers in date and secure"]),
        ("Tank or reservoir", ["Site access, fencing and signs", "Roof, hatches and vents sealed", "Walls: cracks, spalling and leaks",
                               "Ladders, platforms and handrails", "Inlet, outlet and overflow", "Level gauge and telemetry",
                               "Vegetation and drainage around the base"]),
        ("Structure", ["Access and safety", "Concrete: cracks, spalling and exposed steel", "Steel: corrosion and coatings",
                       "Joints, bearings and fixings", "Settlement or movement", "Drainage and scour", "Vegetation"]),
    ]
}

public enum CheckResult: String, Codable, CaseIterable, Sendable {
    case pass, fail, notApplicable

    public var label: String {
        switch self {
        case .pass: return "Pass"
        case .fail: return "Fail"
        case .notApplicable: return "N/A"
        }
    }
}

public struct Inspection: Record, Hashable, Identifiable {
    public struct Item: Codable, Hashable, Identifiable, Sendable {
        public var id: ID
        public var text: String
        /// nil until it's checked.
        public var result: CheckResult?
        public var note: String?
        public var photoIDs: [ID] = []

        public init(id: ID, text: String, result: CheckResult? = nil, note: String? = nil, photoIDs: [ID] = []) {
            self.id = id; self.text = text; self.result = result; self.note = note; self.photoIDs = photoIDs
        }

        /// "Not checked" when there's no result.
        public var resultLabel: String { result?.label ?? "Not checked" }
    }

    public init() {}
    public var id: ID = newID()
    public var assetID: ID = ""
    public var checklistID: ID?
    /// The checklist's name when it was started.
    public var name: String = ""
    public var inspector: String?
    public var items: [Item] = []
    /// Anything else to say about the visit.
    public var notes: String?
    public var startedAt: Date = Date()
    /// nil while it's being carried out. Once finished it doesn't change.
    public var finishedAt: Date?
    /// The PDF report made from it, a file on the asset.
    public var reportFileID: ID?
    /// 0.11: how the asset was found, 1 (very good) to 5 (very poor).
    public var condition: Int?
    /// 0.11: photos of the asset that go with the whole inspection (a check has its own).
    public var photoIDs: [ID] = []
    /// 0.14: signed by whoever did it, on screen. It goes on the report.
    public var signature: Markup?

    public var isFinished: Bool { finishedAt != nil }
    public var date: Date { finishedAt ?? startedAt }
    /// Written down after the fact, with no checklist: it can still be corrected.
    public var isRecord: Bool { items.isEmpty && isFinished }
    public static let conditions = ["Very good", "Good", "Fair", "Poor", "Very poor"]
    public var conditionLabel: String? { condition.flatMap { (1...5).contains($0) ? Self.conditions[$0 - 1] : nil } }
    public func count(_ result: CheckResult) -> Int { items.filter { $0.result == result }.count }
    public var unchecked: Int { items.filter { $0.result == nil }.count }

    /// "2 failed, 5 passed, 1 not checked"
    public var summary: String {
        [(count(.fail), "failed"), (count(.pass), "passed"), (count(.notApplicable), "not applicable"), (unchecked, "not checked")]
            .filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
    }
}

extension Archive {
    /// The checklists for an asset: its type's own first, then those for any asset.
    public func checklists(for assetID: ID) -> [Checklist] {
        guard let a = asset(assetID) else { return [] }
        return checklists.values.filter { !$0.items.isEmpty && ($0.typeID == nil || $0.typeID == a.typeID) }
            .sorted { x, y in
                if (x.typeID == nil) != (y.typeID == nil) { return x.typeID != nil }
                return x.name.localizedStandardCompare(y.name) == .orderedAscending
            }
    }

    public var sortedChecklists: [Checklist] {
        checklists.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// An asset's inspections, newest first, unfinished ones before the rest.
    public func inspections(on assetID: ID) -> [Inspection] {
        inspections.values.filter { $0.assetID == assetID }.sorted {
            $0.isFinished == $1.isFinished ? ($0.date, $0.id) > ($1.date, $1.id) : !$0.isFinished
        }
    }

    /// Starts a checklist on an asset, and returns the inspection to fill in.
    public mutating func startInspection(_ checklistID: ID, on assetID: ID, by inspector: String? = nil, now: Date = Date()) -> ID? {
        guard asset(assetID) != nil, let c = checklists[checklistID], !c.items.isEmpty else { return nil }
        var i = Inspection()
        i.assetID = assetID
        i.checklistID = c.id
        i.name = c.name
        i.inspector = inspector?.trimmingCharacters(in: .whitespaces).isEmpty == false ? inspector : nil
        i.items = c.items.map { .init(id: $0.id, text: $0.text) }
        i.startedAt = now
        inspections[i.id] = i
        return i.id
    }

    /// Finishes an inspection: it's locked, and the asset counts as inspected then (unless it has been since).
    @discardableResult
    public mutating func finishInspection(_ id: ID, now: Date = Date()) -> Bool {
        guard let i = inspections[id], !i.isFinished, i.unchecked < i.items.count else { return false }
        adoptLastInspection(of: i.assetID)
        inspections[id]?.finishedAt = now
        syncLastInspected(i.assetID)
        return true
    }

    /// Saves changes to an inspection still under way. One that's finished or deleted meanwhile is left alone.
    public mutating func update(_ inspection: Inspection) {
        guard let current = inspections[inspection.id], !current.isFinished, !inspection.isFinished else { return }
        inspections[inspection.id] = inspection
    }

    /// What failed last time: the failed checks of the newest finished inspection for each checklist.
    public func openFindings(on assetID: ID) -> [(inspection: ID, item: Inspection.Item)] {
        var seen: Set<String> = []
        return inspections(on: assetID).filter(\.isFinished)
            .filter { seen.insert($0.checklistID ?? $0.name).inserted }
            .flatMap { i in i.items.filter { $0.result == .fail }.map { (i.id, $0) } }
    }

    // MARK: History (0.11, the Engineering Archive's 2.7)

    /// What can't be recorded, and why.
    public enum InspectionProblem: Error, Equatable { case noAsset, condition, future, photo, locked }

    /// Records an inspection that's been done: when, the condition found, notes and photos of that asset. With `id`,
    /// corrects one recorded before. The asset's last inspection is always its newest one.
    @discardableResult
    public mutating func recordInspection(_ id: ID? = nil, on assetID: ID, at date: Date, condition: Int? = nil, notes: String? = nil,
                                          photoIDs: [ID] = [], by inspector: String? = nil, now: Date = Date()) throws -> ID {
        guard asset(assetID) != nil else { throw InspectionProblem.noAsset }
        if let condition, !(1...5).contains(condition) { throw InspectionProblem.condition }
        guard date <= now.addingTimeInterval(60) else { throw InspectionProblem.future }
        guard photoIDs.allSatisfy({ media[$0]?.assetID == assetID && media[$0]?.deletedAt == nil }) else { throw InspectionProblem.photo }
        var i = Inspection()
        if let id, let old = inspections[id] {
            guard old.isRecord, old.assetID == assetID else { throw InspectionProblem.locked }
            i = old
        } else {
            i.name = "Inspection"
            i.assetID = assetID
        }
        func clean(_ s: String?) -> String? { s.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } }
        adoptLastInspection(of: assetID)
        i.startedAt = date; i.finishedAt = date
        i.condition = condition; i.notes = clean(notes); i.photoIDs = photoIDs; i.inspector = clean(inspector)
        inspections[i.id] = i
        syncLastInspected(assetID)
        return i.id
    }

    public mutating func deleteInspection(_ id: ID) {
        guard let i = inspections[id] else { return }
        if i.isFinished { adoptLastInspection(of: i.assetID) }
        inspections[id] = nil
        if i.isFinished { syncLastInspected(i.assetID) }
    }

    private func newestInspection(of assetID: ID) -> Date? {
        inspections.values.lazy.filter { $0.assetID == assetID }.compactMap(\.finishedAt).max()
    }

    /// Adding a missed one, or deleting a mistake, moves the due date too.
    public mutating func syncLastInspected(_ assetID: ID) {
        let newest = newestInspection(of: assetID)
        if assets[assetID] != nil, assets[assetID]?.lastInspectedAt != newest {
            assets[assetID]?.lastInspectedAt = newest
            assets[assetID]?.updatedAt = Date()
        }
    }

    private static let adopted = "last-"

    /// Before 0.11 "Inspected today" and a CSV only set a date. It becomes the first entry in the history, so nothing is
    /// lost when the date starts following the history.
    mutating func adoptLastInspection(of assetID: ID) {
        guard let last = assets[assetID]?.lastInspectedAt, last.timeIntervalSince(newestInspection(of: assetID) ?? .distantPast) > 1 else { return }
        var i = Inspection()
        // The same id on every device, so two of them don't each add one.
        i.id = "\(Self.adopted)\(Int(last.timeIntervalSince1970 / 86_400))-\(assetID)"
        i.assetID = assetID; i.name = "Inspection"; i.startedAt = last; i.finishedAt = last
        inspections[i.id] = i
    }

    /// Every asset at once, when the app opens. If the inspection a date came from arrives later (iCloud was still
    /// bringing it in), the entry made for the date goes again.
    public mutating func adoptLastInspections() {
        for a in assets.values where a.lastInspectedAt != nil && a.deletedAt == nil { adoptLastInspection(of: a.id) }
        let byAsset = Dictionary(grouping: inspections.values.filter(\.isFinished), by: \.assetID)
        for i in inspections.values where i.id.hasPrefix(Self.adopted) && i.condition == nil && i.notes == nil && i.photoIDs.isEmpty {
            if byAsset[i.assetID]?.contains(where: { $0.id != i.id && abs($0.date.timeIntervalSince(i.date)) <= 1 }) == true { inspections[i.id] = nil }
        }
    }

    /// The photos of a check that are still in the archive.
    public func photos(of item: Inspection.Item) -> [MediaItem] { livePhotos(item.photoIDs) }
    public func photos(of i: Inspection) -> [MediaItem] { livePhotos(i.photoIDs) }
    private func livePhotos(_ ids: [ID]) -> [MediaItem] { ids.compactMap { media[$0] }.filter { $0.deletedAt == nil } }

    /// Photos to compare before and after: an asset's dated photos, oldest first.
    public func datedPhotos(on assetID: ID) -> [MediaItem] {
        media.values.filter { $0.assetID == assetID && $0.deletedAt == nil && $0.kind == .photo && $0.capturedAt != nil }
            .sorted { ($0.capturedAt!, $0.id) < ($1.capturedAt!, $1.id) }
    }

    /// The report's file name and its text, which makes it searchable like any other file.
    public func inspectionReport(_ i: Inspection, calendar: Calendar = .current) -> (fileName: String, text: String) {
        let name = asset(i.assetID)?.name ?? "Asset"
        let c = calendar.dateComponents([.year, .month, .day], from: i.date)
        let day = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        var lines = ["\(i.name) inspection of \(name), \(day)", i.summary]
        if let who = i.inspector { lines.append("Inspected by \(who)") }
        if i.signature?.isEmpty == false { lines.append("Signed") }
        lines += i.items.map { item in
            "\(item.resultLabel): \(item.text)" + (item.note.map { ". \($0)" } ?? "")
        }
        if let n = i.notes { lines.append(n) }
        return ((FileNames.sanitize("\(name) \(i.name) inspection \(day)") ?? "Inspection \(day)") + ".pdf", lines.joined(separator: "\n"))
    }

    /// Removes a type. What had it has none; a checklist for it is for any asset, rather than lost.
    public mutating func removeType(_ id: ID) {
        assetTypes[id] = nil
        for a in assets.values where a.typeID == id { assets[a.id]?.typeID = nil }
        for d in drawings.values where d.assetTypeIDs.contains(id) { drawings[d.id]?.assetTypeIDs.removeAll { $0 == id } }
        for c in checklists.values where c.typeID == id { checklists[c.id]?.typeID = nil }
    }
}

extension CSV {
    /// Every check of every inspection, one to a row.
    public static func inspections(_ archive: Archive) -> String {
        let all = archive.inspections.values.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
        return table(["asset", "checklist", "started", "finished", "inspector", "check", "result", "note", "photos", "inspection_notes", "condition"],
                     all.flatMap { i -> [[String?]] in
                         // One with no checklist is a row of its own.
                         if i.items.isEmpty {
                             return [[archive.assets[i.assetID]?.name, i.name, day(i.startedAt), day(i.finishedAt), i.inspector, nil, nil, nil,
                                      archive.photos(of: i).map(\.fileName).joined(separator: "; "), i.notes, i.condition.map(String.init)]]
                         }
                         return i.items.map { item -> [String?] in
                             [archive.assets[i.assetID]?.name, i.name, day(i.startedAt), day(i.finishedAt), i.inspector, item.text,
                              item.resultLabel, item.note, archive.photos(of: item).map(\.fileName).joined(separator: "; "), i.notes, i.condition.map(String.init)]
                         }
                     })
    }
}
