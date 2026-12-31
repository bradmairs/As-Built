import Foundation

/// Which picture an asset type gets. A type that hasn't been given one gets it from its name, so "Pump Station (Sewer)"
/// looks like a sewage pump station however it arrived: typed in, imported or synced.
///
/// Names starting "asset." are As-Built's own symbols (Resources/TypeSymbols.xcassets, drawn by
/// docs/brand/render_type_symbols.py); the rest are SF Symbols.
public enum TypeSymbol {
    public static let ownPrefix = "asset."
    /// What anything unrecognised gets, and an asset with no type.
    public static let fallback = "building.2"

    /// As-Built's own marks, which aren't asset types.
    public static let brandPrefix = "asbuilt."
    /// The As-Built Assistant's.
    public static let assistant = "asbuilt.assistant"

    public static func isOwn(_ symbol: String) -> Bool { symbol.hasPrefix(ownPrefix) || symbol.hasPrefix(brandPrefix) }

    public struct Choice: Hashable, Identifiable, Sendable {
        public let symbol: String
        public let label: String
        public var id: String { symbol }
    }

    /// What can be picked by hand, in Edit types.
    public static let choices: [Choice] = [
        ("asset.reservoir", "Reservoir"), ("asset.watertower", "Water tower"), ("asset.dam", "Dam"), ("asset.weir", "Weir"),
        ("asset.bore", "Bore"), ("asset.intake", "Intake"), ("asset.treatment", "Water treatment"),
        ("asset.clarifier", "Wastewater treatment"), ("asset.dosing", "Dosing"), ("asset.pump", "Pump"),
        ("asset.booster", "Booster pump"), ("asset.sewerpump", "Sewer pump"), ("asset.pipeline", "Pipeline"),
        ("asset.valve", "Valve"), ("asset.valvechamber", "Valve chamber"), ("asset.airvalve", "Air valve"),
        ("asset.scour", "Scour valve"), ("asset.backflow", "Backflow device"), ("asset.hydrant", "Hydrant"),
        ("asset.meter", "Meter"), ("asset.manhole", "Manhole"), ("asset.screen", "Screen"), ("asset.sludge", "Sludge"),
        ("asset.basin", "Basin"), ("asset.outlet", "Outlet"), ("asset.bridge", "Bridge"), ("trash", "Pollutant trap"),
        ("wind", "Air and odour"), ("bolt", "Electrical"), ("antenna.radiowaves.left.and.right", "Telemetry"),
        ("road.lanes", "Road"), ("leaf", "Landscape"), ("wrench.and.screwdriver", "Equipment"), ("building.2.fill", "Building"),
    ].map { Choice(symbol: $0.0, label: $0.1) }

    /// The first rule that fits wins, so the particular ones come before the general. Each group needs one of its
    /// words; a word matches from its start ("pump" fits "pumps", "bore" doesn't fit "harbored").
    private static let rules: [([[String]], String)] = [
        ([["scada", "telemetry", "antenna", "radio", "communication"]], "antenna.radiowaves.left.and.right"),
        ([["generator", "electric", "power", "switchboard", "transformer", "substation", "solar", "battery"]], "bolt"),
        ([["odor", "odour", "ventilation", "vent"]], "wind"),
        ([["gross pollutant", "pollutant trap", "gpt", "litter trap"]], "trash"),
        ([["backflow", "check valve", "non return", "reflux"]], "asset.backflow"),
        ([["air valve", "air release"]], "asset.airvalve"),
        ([["scour", "washout"]], "asset.scour"),
        ([["valve"], ["chamber", "pit", "vault"]], "asset.valvechamber"),
        ([["hydrant", "fire plug"]], "asset.hydrant"),
        ([["booster"]], "asset.booster"),
        ([["pump"], ["sewer", "sewage", "wastewater", "waste water", "effluent"]], "asset.sewerpump"),
        ([["lift station", "wet well", "sps"]], "asset.sewerpump"),
        ([["pump"]], "asset.pump"),
        ([["dosing", "chlorin", "fluorid", "chemical"]], "asset.dosing"),
        ([["sludge", "biosolid", "digester"]], "asset.sludge"),
        ([["screen", "grit"]], "asset.screen"),
        ([["treatment", "plant"], ["sewer", "sewage", "wastewater", "waste water", "effluent"]], "asset.clarifier"),
        ([["wwtp", "stp", "wrp", "clarifier", "reclamation"]], "asset.clarifier"),
        ([["treatment", "wtp", "filtration", "desalination"]], "asset.treatment"),
        ([["tower", "elevated", "standpipe"], ["water", "tank", "reservoir", "standpipe"]], "asset.watertower"),
        ([["detention", "retention", "basin", "pond", "lagoon", "wetland"]], "asset.basin"),
        ([["weir", "spillway", "flume"]], "asset.weir"),
        ([["dam", "dams"]], "asset.dam"),
        ([["intake", "offtake", "inlet structure"]], "asset.intake"),
        ([["outlet", "outfall", "headwall"]], "asset.outlet"),
        ([["reservoir", "tank", "storage", "cistern"]], "asset.reservoir"),
        ([["bore", "bores", "borehole", "well", "wells", "spring"]], "asset.bore"),
        ([["meter", "gauge", "metering"]], "asset.meter"),
        ([["valve", "penstock"]], "asset.valve"),
        ([["manhole", "maintenance hole", "access chamber", "pit", "pits", "chamber"]], "asset.manhole"),
        ([["bridge", "culvert", "viaduct"]], "asset.bridge"),
        ([["pipe", "main", "mains", "sewer", "conduit", "tunnel"]], "asset.pipeline"),
        ([["road", "street", "pavement", "carpark", "car park"]], "road.lanes"),
        ([["tree", "park", "garden", "landscape", "reserve"]], "leaf"),
        ([["equipment", "machine", "plant", "workshop"]], "wrench.and.screwdriver"),
    ]

    /// Short words that mean something else when they only start one ("damage", "wellness", "remains").
    private static let whole: Set<String> = [
        "dam", "dams", "bore", "bores", "well", "wells", "pit", "pits", "main", "mains", "vent", "gpt", "sps", "stp", "wrp",
        "wtp", "park", "plant", "tower", "reserve", "power", "spring", "radio", "trap",
    ]

    /// The symbol that suits a type with this name.
    public static func suggested(for label: String) -> String {
        let words = label.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
        let text = " \(words) "
        func has(_ term: String) -> Bool { text.contains(whole.contains(term) ? " \(term) " : " \(term)") }
        return rules.first { $0.0.allSatisfy { $0.contains(where: has) } }?.1 ?? fallback
    }
}

public extension AssetType {
    /// The symbol to show: the one picked, or the one its name suggests. New types used to be given `fallback`
    /// without anyone picking it, so that counts as not picked.
    var glyph: String {
        guard let symbol, !symbol.isEmpty, symbol != TypeSymbol.fallback else { return TypeSymbol.suggested(for: label) }
        return symbol
    }
}
