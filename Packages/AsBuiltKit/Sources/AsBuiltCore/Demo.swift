import Foundation

/// A sample archive, for trying the app (Settings → Load demo archive), App Review and screenshots: a small regional
/// water utility, with sites, plant inside them, three months of photos, reports, and drawings with revisions and a
/// drawing set. Every id starts with "demo-", so it can be taken out again without touching the person's own records.
/// The app draws the demo pictures and PDFs itself (DemoArt); there are no files to ship.
public enum Demo {
    public static let prefix = "demo-"
    public static func isDemo(_ id: ID) -> Bool { id.hasPrefix(prefix) }

    /// What a demo file's bytes should look like, for the app to draw them.
    public enum FileArt: Hashable, Sendable {
        /// One drawing sheet: the drawing record it shows.
        case sheet(ID)
        /// A multi-sheet set PDF: its sheets, in order.
        case set([ID])
        /// A report or document: its pages of text (the file's `text`, split on form feeds).
        case document
    }

    public static func art(for file: FileDocument, in a: Archive) -> FileArt {
        if let set = a.drawingSets.values.first(where: { $0.fileID == file.id }) {
            return .set(a.sheets(of: set.id).map(\.id))
        }
        if let d = a.drawings.values.first(where: { $0.fileID == file.id }) { return .sheet(d.id) }
        return .document
    }

    public static func archive(now: Date = Date()) -> Archive {
        var a = Archive()
        let day = 86_400.0
        func ago(_ days: Double, hour: Double = 10) -> Date {
            // Never later than now: "today" items early in the morning are from just before.
            min(Calendar.current.startOfDay(for: now).addingTimeInterval(-days * day + hour * 3600), now.addingTimeInterval(-900))
        }
        func t(_ id: String, _ label: String, _ color: String) -> AssetType {
            AssetType(id: prefix + id, label: label, color: color, createdAt: ago(420))
        }
        [t("type-reservoir", "Reservoir", "#1d4ed8"),
         t("type-pump", "Pump station", "#0891b2"),
         t("type-pipeline", "Pipeline", "#16a34a"),
         t("type-treatment", "Treatment plant", "#9333ea"),
         t("type-valve", "Valve", "#d97706"),
         t("type-electrical", "Electrical", "#dc2626"),
        ].forEach { a.assetTypes[$0.id] = $0 }

        func asset(_ id: String, _ name: String, _ type: String, _ lat: Double, _ lon: Double, parent: String? = nil,
                   every: Int? = nil, last: Double? = nil, address: String? = nil, notes: String? = nil, created: Double = 400) {
            var x = Asset(id: prefix + id, name: name, typeID: prefix + type, parentID: parent.map { prefix + $0 }, notes: notes,
                          address: address, latitude: lat, longitude: lon, inspectionIntervalDays: every,
                          lastInspectedAt: last.map { ago($0, hour: 11) }, createdAt: ago(created))
            x.updatedAt = x.createdAt
            a.assets[x.id] = x
        }
        asset("res2", "Reservoir 2", "type-reservoir", -36.3785, 145.4120, every: 180, last: 200, address: "Hill Rd, Shepparton",
              notes: "4 ML circular concrete tank on the ridge, built 1978. Roof replaced 2019; hatch seals and ladder cage due.")
        asset("res2-inlet", "Reservoir 2 inlet valve chamber", "type-valve", -36.3787, 145.4124, parent: "res2", every: 90, last: 30)
        asset("res2-outlet", "Reservoir 2 outlet valve chamber", "type-valve", -36.3782, 145.4116, parent: "res2", every: 90, last: 95)
        asset("res1", "Reservoir 1", "type-reservoir", -36.4140, 145.3530, every: 180, last: 60, address: "Echuca Rd, Mooroopna",
              notes: "2 ML steel tank. Internal coating inspected by diver 2025.")
        asset("ps4", "Pump Station 4", "type-pump", -36.3601, 145.3988, every: 30, last: 12, address: "Riverside Dr, Shepparton",
              notes: "Two duty/standby pumps, 15 kW each, lifting to Reservoir 2.")
        asset("ps4-p1", "PS4 Pump 1 (duty)", "type-pump", -36.3601, 145.3989, parent: "ps4", notes: "Grundfos NK 80-200, 15 kW.")
        asset("ps4-p2", "PS4 Pump 2 (standby)", "type-pump", -36.3602, 145.3989, parent: "ps4", notes: "Grundfos NK 80-200, 15 kW.")
        asset("ps4-msb", "PS4 switchboard", "type-electrical", -36.3600, 145.3987, parent: "ps4", every: 365, last: 380,
              notes: "Form 2 MSB, VSDs on both pumps. Thermographic survey yearly.")
        asset("sps7", "Sewer Pump Station 7", "type-pump", -36.3450, 145.4210, every: 14, last: 20, address: "Wanganui Rd",
              notes: "Wet well, two submersible pumps, telemetry by radio.")
        asset("main-north", "North rising main", "type-pipeline", -36.3700, 145.4050, notes: "DN300 DICL, 2.4 km, PS4 to Reservoir 2.")
        asset("main-south", "Southern trunk main", "type-pipeline", -36.4010, 145.3900, notes: "DN450 MSCL, 5.1 km, 1985.")
        asset("sv12", "Scour valve SV-12", "type-valve", -36.3690, 145.4040, parent: "main-north", every: 365, last: 200)
        asset("av3", "Air valve AV-3", "type-valve", -36.3720, 145.4070, parent: "main-north", every: 365, last: 400)
        asset("wtp", "Water treatment plant", "type-treatment", -36.3920, 145.4301, every: 365, last: 340, address: "Old Dookie Rd",
              notes: "12 ML/d conventional plant: coagulation, clarification, filtration, chlorination.")
        asset("wtp-filters", "WTP filter gallery", "type-treatment", -36.3921, 145.4303, parent: "wtp", every: 90, last: 40)
        asset("wtp-cwt", "WTP clear water tank", "type-reservoir", -36.3918, 145.4298, parent: "wtp", every: 180, last: 150)
        asset("wtp-cl", "WTP chlorine dosing", "type-treatment", -36.3923, 145.4299, parent: "wtp", every: 30, last: 33,
              notes: "Gas chlorinators, duty/standby, with leak detection.")

        // Photos: (id, name, asset, days ago, tags, caption, reviewed)
        let photos: [(String, String, String?, Double, [String], String?, Bool)] = [
            ("roof", "Reservoir roof hatch", "res2", 3, ["roof", "access"], "Hatch seal worn on the north side.", true),
            ("roof2", "Reservoir roof sheeting", "res2", 3, ["roof"], "Sheeting fair, a few screws lifting.", true),
            ("ladder", "Reservoir ladder cage", "res2", 3, ["access", "safety"], "Cage bolts corroded at the top landing.", true),
            ("res2-wide", "Reservoir 2 from the gate", "res2", 3, ["site"], nil, true),
            ("inlet", "Inlet valve", "res2-inlet", 30, ["valve"], nil, true),
            ("inlet2", "Inlet chamber ladder", "res2-inlet", 30, ["valve", "access"], nil, true),
            ("outlet", "Outlet valve chamber", "res2-outlet", 95, ["valve"], "Water in the chamber, sump pump not running.", true),
            ("res1", "Reservoir 1 tank", "res1", 60, ["site"], nil, true),
            ("res1-coat", "Reservoir 1 external coating", "res1", 60, ["corrosion"], "Coating breakdown on the west shell.", true),
            ("pumps", "Duty pump", "ps4-p1", 12, ["pump", "electrical"], "Bearing noise on pump 1.", true),
            ("pump2", "Standby pump", "ps4-p2", 12, ["pump"], nil, true),
            ("switchboard", "Switchboard", "ps4-msb", 12, ["electrical"], nil, true),
            ("vsd", "Pump 1 VSD", "ps4-msb", 12, ["electrical"], "VSD fault log: 3 overcurrent trips in October.", true),
            ("ps4-out", "PS4 building", "ps4", 12, ["site"], nil, true),
            ("ps4-gauge", "Delivery pressure gauge", "ps4", 5, ["pump", "valve"], "Reading 520 kPa at duty.", true),
            ("ps4-leak", "Delivery pipe weep", "ps4", 5, ["leak"], "Small weep at the delivery flange.", true),
            ("sps7", "SPS7 wet well", "sps7", 20, ["pump", "sewer"], nil, true),
            ("sps7-lid", "SPS7 access lid", "sps7", 20, ["access", "safety"], "Lid hinge broken.", true),
            ("sps7-rag", "SPS7 pump ragging", "sps7", 2, ["pump", "sewer"], "Pump 2 pulled and de-ragged.", true),
            ("scour", "Scour valve", "sv12", 45, ["valve"], nil, true),
            ("air", "Air valve AV-3", "av3", 400, ["valve"], nil, true),
            ("main-n", "North main easement", "main-north", 25, ["pipeline", "vegetation"], "Trees growing over the main.", true),
            ("main-s", "Trunk main crossing", "main-south", 70, ["pipeline"], nil, true),
            ("main-s2", "Trunk main marker post", "main-south", 70, ["pipeline"], "Marker post missing at CH 2400.", true),
            ("filters", "Filter gallery", "wtp-filters", 40, ["filters"], nil, true),
            ("filters2", "Filter 3 backwash", "wtp-filters", 8, ["filters"], "Backwash uneven on filter 3.", true),
            ("cwt", "Clear water tank roof", "wtp-cwt", 150, ["roof"], nil, true),
            ("cl", "Chlorinator room", "wtp-cl", 33, ["chemical", "safety"], nil, true),
            ("cl2", "Chlorine leak detector", "wtp-cl", 33, ["chemical", "electrical"], "Detector calibrated, due again in 6 months.", true),
            ("wtp-wide", "WTP from the drive", "wtp", 1, ["site"], nil, true),
            ("wtp-clar", "Clarifier", "wtp", 1, ["treatment"], nil, true),
            ("wtp-crack", "Clarifier wall crack", "wtp", 1, ["cracking"], "Hairline crack, 1.2 m, east wall.", false),
            ("res2-hatch2", "Hatch close-up", "res2", 0, ["roof"], nil, false),
            ("ps4-new", "Pump base", "ps4-p1", 0, [], nil, false),
            ("new1", "Site photo", nil, 0, [], nil, false),
            ("new2", "Site photo", nil, 0, [], nil, false),
            ("new3", "Site photo", nil, 1, [], nil, false),
            ("new4", "Valve pit", nil, 6, [], nil, false),
            ("old1", "Reservoir 2 roof before replacement", "res2", 85, ["roof"], "2019 roof, before replacement.", true),
            ("old2", "PS4 commissioning", "ps4", 88, ["pump"], nil, true),
            ("wk1", "Pipe repair", "main-north", 16, ["pipeline", "leak"], "Clamp fitted at CH 1350.", true),
            ("wk2", "Repair backfill", "main-north", 16, ["pipeline"], nil, true),
            ("wk3", "Scour discharge", "sv12", 16, ["valve"], nil, true),
            ("wk4", "Filter media sample", "wtp-filters", 22, ["filters"], nil, true),
            ("wk5", "Air valve chamber", "av3", 18, ["valve"], "Chamber full of silt.", true),
        ]
        for (i, p) in photos.enumerated() {
            let taken = ago(p.3, hour: 8 + Double(i % 7))
            var m = MediaItem(id: prefix + "photo-" + p.0, fileName: "IMG_\(4100 + i) \(p.1).jpg", kind: .photo,
                              fileSize: 2_100_000 + (i * 977_123) % 2_600_000, checksum: "demo\(i)",
                              capturedAt: taken, importedAt: min(taken.addingTimeInterval(3 * 3600), now.addingTimeInterval(-60)))
            if let at = p.2.flatMap({ a.assets[prefix + $0] }) {
                m.latitude = (at.latitude ?? 0) + Double(i % 5) * 0.00005; m.longitude = (at.longitude ?? 0) - Double(i % 3) * 0.00005
                m.assetID = at.id
            } else {
                m.latitude = -36.3650 + Double(i % 4) * 0.001; m.longitude = 145.4000
            }
            m.needsReview = !p.6
            m.width = 4032; m.height = 3024; m.cameraMake = "Apple"; m.cameraModel = i % 3 == 0 ? "iPhone 16 Pro" : "iPhone 15"
            m.lensModel = "iPhone back camera 6.86mm f/1.78"
            m.altitude = 112 + Double(i % 9)
            m.tags = p.4; m.caption = p.5; m.autoTaggedAt = m.importedAt
            m.placeName = p.2.map { $0.hasPrefix("res1") ? "Mooroopna VIC" : "Shepparton VIC" } ?? "Shepparton VIC"
            m.sourceFolder = p.2 == nil ? "Camera Roll" : "Site visits/\(a.assets[prefix + p.2!]!.name)"
            a.media[m.id] = m
        }

        // Files: (id, name, asset, days ago, category, revision, text)
        func file(_ id: String, _ name: String, _ assetID: String?, _ daysAgo: Double, _ category: String, rev: String? = nil,
                  revisionOf: String? = nil, review: Bool = false, size: Int, text: String) {
            var f = FileDocument(id: prefix + "file-" + id, fileName: name, fileSize: size, checksum: "demo-f-\(id)",
                                 importedAt: ago(daysAgo, hour: 14))
            f.assetID = assetID.map { prefix + $0 }; f.needsReview = review; f.category = category
            f.revisionLabel = rev; f.revisionOfID = revisionOf.map { prefix + "file-" + $0 }; f.text = text
            a.files[f.id] = f
        }
        file("report", "Reservoir 2 condition assessment.pdf", "res2", 20, "Report", size: 1_850_000, text: """
            Reservoir 2 condition assessment
            Prepared for the asset owner. Inspection on site, roof and external shell.
            Summary: the reservoir is in fair condition. Roof sheeting fair, with some fasteners lifting. The roof hatch seal \
            is worn on the north side and should be replaced within 6 months. The ladder cage bolts are corroded at the top \
            landing and should be replaced before the next roof access.
            \u{0C}Findings
            1. Roof hatch: seal worn, water ingress likely in heavy rain. Priority: medium.
            2. Ladder cage: bolts corroded at the top landing. Priority: high (safety).
            3. Roof sheeting: 14 fasteners lifting along the east gutter. Priority: low.
            4. External shell: minor efflorescence, no structural cracking found.
            Recommendations: replace hatch seal, replace cage bolts, re-fix sheeting, re-inspect in 6 months.
            """)
        file("om-a", "PS4 operation and maintenance manual.pdf", "ps4", 300, "Manual", rev: "A", size: 6_400_000, text: """
            Pump Station 4 operation and maintenance manual, revision A
            Two duty/standby pumps, 15 kW, variable speed. Lifts to Reservoir 2 by the North rising main.
            \u{0C}Maintenance schedule
            Monthly: check pump vibration and bearing noise, check VSD fault log.
            Yearly: thermographic survey of the switchboard; test the standby pump under load.
            """)
        file("om-b", "PS4 operation and maintenance manual rev B.pdf", "ps4", 40, "Manual", rev: "B", revisionOf: "om-a", size: 6_900_000, text: """
            Pump Station 4 operation and maintenance manual, revision B
            Updated after the VSD replacement. Two duty/standby pumps, 15 kW, variable speed.
            \u{0C}Maintenance schedule
            Monthly: check pump vibration and bearing noise, check VSD fault log, record delivery pressure (about 520 kPa).
            Yearly: thermographic survey of the switchboard; test the standby pump under load; calibrate the pressure transmitter.
            """)
        file("wtp-annual", "WTP annual performance report 2026.pdf", "wtp", 10, "Report", size: 3_200_000, text: """
            Water treatment plant annual performance report 2026
            The plant produced 3,410 ML this year, peak day 11.6 ML. All drinking water quality targets were met.
            \u{0C}Operations
            Filter 3 shows uneven backwash; media sampling is planned. The clarifier east wall has a hairline crack to monitor.
            Chlorine dosing: leak detectors calibrated in November.
            """)
        file("cl-sop", "Chlorine cylinder change SOP.pdf", "wtp-cl", 33, "Procedure", size: 420_000, text: """
            Safe operating procedure: changing a chlorine cylinder
            Two people. Breathing apparatus on standby. Check the leak detector is working before starting.
            \u{0C}Steps
            1. Close the cylinder valve. 2. Purge the line. 3. Change over to the standby cylinder. 4. Test for leaks with ammonia.
            """)
        file("pump-data", "Grundfos NK 80-200 datasheet.pdf", "ps4-p1", 88, "Datasheet", size: 980_000, text: """
            Grundfos NK 80-200 end-suction pump datasheet
            Rated flow 90 L/s at 52 m head, 15 kW motor, 1450 rpm.
            """)
        file("sps7-insp", "SPS7 inspection checklist.pdf", "sps7", 2, "Inspection", review: true, size: 260_000, text: """
            Sewer Pump Station 7 inspection checklist
            Wet well level OK. Pump 2 ragged, pulled and cleaned. Access lid hinge broken: raise a work order. Telemetry OK.
            """)
        file("thermo", "PS4 switchboard thermography.pdf", "ps4-msb", 380, "Report", size: 2_100_000, text: """
            Thermographic survey, PS4 main switchboard
            No hot spots above 10 degrees over ambient. Pump 1 VSD terminals 6 degrees warmer than pump 2: monitor.
            """)
        file("scan", "Scanned invoice.pdf", nil, 1, "Other", review: true, size: 310_000, text: """
            Tax invoice
            Supply and fit roof hatch seal kit, Reservoir 2.
            """)

        // Drawings, each with its own sheet PDF.
        func drawing(_ id: String, _ number: String, _ title: String, _ rev: String, _ discipline: String, _ status: String,
                     daysAgo: Double, dated: Double, assets: [String] = [], types: [String] = [], set: String? = nil, sheet: Int? = nil,
                     withFile: Bool = true) {
            var d = Drawing(id: prefix + "dwg-" + id, number: number, title: title, revision: rev, createdAt: ago(daysAgo, hour: 15))
            d.discipline = discipline; d.status = status; d.drawingDate = ago(dated)
            d.assetIDs = assets.map { prefix + $0 }; d.assetTypeIDs = types.map { prefix + $0 }
            d.setID = set.map { prefix + $0 }; d.sheetNumber = sheet
            if withFile {
                let fileID = prefix + "file-dwg-" + id
                var f = FileDocument(id: fileID, fileName: "\(number) Rev \(rev) \(title).pdf", fileSize: 420_000 + number.count * 31_000,
                                     checksum: "demo-d-\(id)", importedAt: d.createdAt)
                f.needsReview = false; f.category = "Drawing"; f.revisionLabel = rev
                f.assetID = assets.first.map { prefix + $0 }
                f.text = "DRAWING NO \(number) REV \(rev) TITLE \(title) DISCIPLINE \(discipline.uppercased()) STATUS \(status.uppercased())"
                a.files[f.id] = f
                d.fileID = fileID
            }
            a.drawings[d.id] = d
        }
        drawing("ws001a", "WS-001", "Reservoir 2 site plan", "A", "Civil", "Superseded", daysAgo: 500, dated: 2600, assets: ["res2"], withFile: false)
        drawing("ws001b", "WS-001", "Reservoir 2 site plan", "B", "Civil", "As built", daysAgo: 50, dated: 300, assets: ["res2"])
        drawing("ws002", "WS-002", "Reservoir 2 sections", "B", "Structural", "As built", daysAgo: 50, dated: 300, assets: ["res2"])
        drawing("ps-m01-1", "PS4-M-01", "Pump Station 4 mechanical layout", "1", "Mechanical", "Superseded", daysAgo: 400, dated: 1200,
                assets: ["ps4"], types: ["type-pump"], withFile: false)
        drawing("ps-m01", "PS4-M-01", "Pump Station 4 mechanical layout", "2", "Mechanical", "As built", daysAgo: 90, dated: 120,
                assets: ["ps4"], types: ["type-pump"])
        drawing("ps-e01", "PS4-E-01", "Pump Station 4 single line diagram", "3", "Electrical", "As built", daysAgo: 45, dated: 60,
                assets: ["ps4", "ps4-msb"])
        drawing("nrm-c01", "NRM-C-01", "North rising main longitudinal section", "C", "Civil", "As built", daysAgo: 25, dated: 900,
                assets: ["main-north"], types: ["type-pipeline"])
        drawing("wtp-p01", "WTP-P-01", "Treatment process flow diagram", "D", "Process", "As built", daysAgo: 15, dated: 200, assets: ["wtp"])
        drawing("wtp-p02", "WTP-P-02", "Chlorine dosing P&ID", "A", "Process", "For review", daysAgo: 6, dated: 8, assets: ["wtp-cl"])
        drawing("sps7-m01", "SPS7-M-01", "Sewer Pump Station 7 general arrangement", "B", "Mechanical", "As built", daysAgo: 70, dated: 700,
                assets: ["sps7"])
        drawing("std-v01", "STD-V-01", "Standard valve chamber details", "E", "Civil", "Current", daysAgo: 120, dated: 1500, types: ["type-valve"])

        // A drawing set: the Reservoir 2 roof works, issued for construction, split into sheets.
        var set = DrawingSet(id: prefix + "set-r2roof", name: "Reservoir 2 roof works — issued for construction", createdAt: ago(9, hour: 16))
        set.notes = "Four sheets read from the title blocks."
        let setFile = prefix + "file-set-r2roof"
        var sf = FileDocument(id: setFile, fileName: "R2 roof works IFC set.pdf", fileSize: 2_600_000, checksum: "demo-set-r2", importedAt: set.createdAt)
        sf.needsReview = false; sf.category = "Drawing"; sf.assetID = prefix + "res2"; sf.text = "Reservoir 2 roof works issued for construction"
        a.files[sf.id] = sf
        set.fileID = setFile
        a.drawingSets[set.id] = set
        for (i, s) in [("101", "Roof plan"), ("102", "Hatch and ladder cage details"), ("103", "Roof sheeting fixing details"),
                       ("104", "General notes")].enumerated() {
            drawing("r2-" + s.0, "R2-C-\(s.0)", s.1, "0", "Structural", "Issued for construction", daysAgo: 9, dated: 12,
                    assets: ["res2"], set: "set-r2roof", sheet: i + 1)
            a.drawings[prefix + "dwg-r2-" + s.0]?.createdAt = set.createdAt
        }

        for (id, url, label, asset, drawing) in [
            ("note-ps4", "https://example.com/ps4-maintenance", "Pump Station 4 maintenance log", "ps4", nil as String?),
            ("note-res2", "obsidian://open?vault=Works&file=Reservoir%202", "Reservoir 2 notes (Obsidian)", "res2", nil),
            ("note-wtp", "https://example.com/wtp-scada", "WTP SCADA screens", "wtp", nil),
            ("note-nrm", "https://example.com/nrm-surge", "Surge analysis notes", nil, "nrm-c01"),
        ] {
            let n = NoteLink(id: prefix + id, url: url, label: label, assetID: asset.map { prefix + $0 }, drawingID: drawing.map { prefix + "dwg-" + $0 })
            a.notes[n.id] = n
        }

        let saved = SavedSearch(id: prefix + "search-defects", name: "Defects this quarter",
                                filter: MediaFilter(query: "", tag: "corrosion", from: ago(90)), createdAt: ago(30))
        a.savedSearches[saved.id] = saved

        // A checklist for pump stations, carried out at the last inspection of PS4, with one thing found.
        var list = Checklist(id: prefix + "checklist-pump", name: "Pump station", typeID: prefix + "type-pump", items: Checklist.starters[0].items)
        list.items = list.items.enumerated().map { .init(id: prefix + "check-\($0.offset)", text: $0.element.text) }
        list.createdAt = ago(60)
        a.checklists[list.id] = list
        var visit = Inspection()
        visit.id = prefix + "inspection-ps4"
        visit.assetID = prefix + "ps4"
        visit.checklistID = list.id
        visit.name = list.name
        visit.startedAt = ago(12, hour: 10)
        visit.finishedAt = ago(12, hour: 11)
        visit.items = list.items.map { .init(id: $0.id, text: $0.text, result: .pass) }
        visit.items[4].result = .fail
        visit.items[4].note = "Small weep at the delivery flange. Tighten and check again next visit."
        visit.items[7].result = .notApplicable
        a.inspections[visit.id] = visit
        // The visits before, so PS4 has a history.
        for (n, (days, condition, notes)) in [(103.0, 2, "Running well. Wet well cleaned."), (194, 3, "Pump 2 louder than last time. Bearings to be checked.")].enumerated() {
            var i = Inspection()
            i.id = prefix + "inspection-ps4-\(n)"
            i.assetID = prefix + "ps4"; i.name = "Inspection"
            i.startedAt = ago(days, hour: 11); i.finishedAt = i.startedAt
            i.condition = condition; i.notes = notes
            a.inspections[i.id] = i
        }
        // A site visit to PS4 with its report still to save, and a photo with measurements on it (0.17).
        var called = Visit()
        called.id = prefix + "visit-ps4"; called.assetID = prefix + "ps4"; called.visitor = "Sam"
        called.startedAt = ago(12, hour: 9.5)
        a.visits[called.id] = called
        a.addNote("Gate lock is stiff. Bring graphite next time.", to: called.id, now: ago(12, hour: 9.6))
        a.addNote("Pump 1 quiet, no vibration.", to: called.id, now: ago(12, hour: 9.9))
        for id in ["ps4-out", "ps4-pump"].map({ prefix + "photo-" + $0 }) where a.media[id]?.capturedAt.map({ $0 >= called.startedAt && $0 <= ago(12, hour: 11.2) }) == true { a.capture(id, on: called.id) }
        a.finishVisit(called.id, now: ago(12, hour: 11.2))
        let measured = prefix + "photo-main-n"
        a.media[measured]?.measurements = [
            SiteMeasurement(id: prefix + "measure-1", kind: .distance, points: [.init(0, 0.045, 0), .init(3.6, 0, 0)], label: "Pipe to fence"),
            SiteMeasurement(id: prefix + "measure-2", kind: .height, points: [.init(0, 0, 0), .init(0.2, 1.35, 0)], label: "Marker post"),
        ]
        return a
    }

    /// Takes the demo records out, leaving everything else.
    public static func remove(from a: inout Archive) {
        a.assetTypes = a.assetTypes.filter { !isDemo($0.key) }
        a.assets = a.assets.filter { !isDemo($0.key) }
        a.media = a.media.filter { !isDemo($0.key) }
        a.files = a.files.filter { !isDemo($0.key) }
        a.drawings = a.drawings.filter { !isDemo($0.key) }
        a.drawingSets = a.drawingSets.filter { !isDemo($0.key) }
        a.notes = a.notes.filter { !isDemo($0.key) }
        a.savedSearches = a.savedSearches.filter { !isDemo($0.key) }
        a.checklists = a.checklists.filter { !isDemo($0.key) }
        a.inspections = a.inspections.filter { !isDemo($0.key) && !isDemo($0.value.assetID) }
        a.pins = a.pins.filter { !isDemo($0.key) && !isDemo($0.value.drawingID) }
        for v in a.visits.values where isDemo(v.assetID) { a.deleteVisit(v.id) }
        for (id, c) in a.checklists where c.typeID.map(isDemo) ?? false { a.checklists[id]?.typeID = nil }
        // A record of the person's own that pointed at a demo asset or type points nowhere now.
        for (id, m) in a.media where m.assetID.map(isDemo) ?? false { a.media[id]?.assetID = nil }
        for (id, f) in a.files where f.assetID.map(isDemo) ?? false { a.files[id]?.assetID = nil }
        for (id, x) in a.assets {
            if x.typeID.map(isDemo) ?? false { a.assets[id]?.typeID = nil }
            if x.parentID.map(isDemo) ?? false { a.assets[id]?.parentID = nil }
        }
    }

    public static func merge(into a: inout Archive, now: Date = Date()) {
        let d = archive(now: now)
        a.assetTypes.merge(d.assetTypes) { $1 }
        a.assets.merge(d.assets) { $1 }
        a.media.merge(d.media) { $1 }
        a.files.merge(d.files) { $1 }
        a.drawings.merge(d.drawings) { $1 }
        a.drawingSets.merge(d.drawingSets) { $1 }
        a.notes.merge(d.notes) { $1 }
        a.savedSearches.merge(d.savedSearches) { $1 }
        a.checklists.merge(d.checklists) { $1 }
        a.inspections.merge(d.inspections) { $1 }
        a.pins.merge(d.pins) { $1 }
    }
}
