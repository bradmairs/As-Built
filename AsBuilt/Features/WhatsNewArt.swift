import AsBuiltCore
import SwiftUI

/// The picture under an item in What's New, named in its release note (`<!-- art: pins -->`). A screenshot in the asset
/// catalog called "whatsnew-<name>" is shown if there is one (sample data only); otherwise it's drawn here from the app's
/// own parts and the demo's pictures. scripts/build-whats-new.py checks every name has one or the other.
struct WhatsNewArt: View {
    let name: String

    var body: some View {
        Group {
            if Self.hasScreenshot(name) {
                Image(decorative: "whatsnew-\(name)").resizable().scaledToFit()
            } else {
                drawn
                    .frame(maxWidth: .infinity).frame(height: 190)
                    .background(LinearGradient(colors: [Color.brand.opacity(0.28), Color.brand.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .dynamicTypeSize(.large) // a picture: the words beside it grow
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func hasScreenshot(_ name: String) -> Bool { PlatformImage(named: "whatsnew-\(name)") != nil }

    @ViewBuilder private var drawn: some View {
        switch name {
        case "history": HistoryArt()
        case "before-after": BeforeAfterArt()
        case "pins": PinsArt()
        case "auto-tags": AutoTagsArt()
        case "name-photos": NamePhotosArt()
        case "assistant": AssistantMark()
        case "liquid-glass": LiquidGlassArt()
        case "visit": VisitArt()
        case "visits-page": VisitsPageArt()
        case "arrive": ArriveArt()
        case "measure": MeasureArt()
        case "scan": ScanArt()
        case "visit-report": VisitReportArt()
        case "markup": MarkupArt()
        case "signature": SignatureArt()
        case "compare": CompareArt()
        case "restore": RestoreArt()
        case "labels": LabelsArt()
        case "reminders": RemindersArt()
        case "search-inside": SearchInsideArt()
        case "add-photos": AddPhotosArt()
        case "logo": LogoMark(size: 104).shadow(color: .black.opacity(0.2), radius: 10, y: 5)
        case "type-icons": TypeIconsArt()
        case "photo-cards": PhotoCardsArt()
        case "checklist": ChecklistArt()
        default: EmptyView()
        }
    }
}

/// The demo's own photo and drawing, drawn once when first needed.
private enum SamplePictures {
    struct Made: Sendable { var photo: Data?; var other: Data?; var sheet: Data? }

    static let made = Task.detached(priority: .userInitiated) { () -> Made in
        let demo = Demo.archive()
        let photos = demo.media.values.filter { $0.assetID == "demo-ps4" && $0.kind == .photo }.sorted { $0.id < $1.id }
        let sheet = demo.drawings.values.filter { $0.discipline == "Mechanical" }.sorted { $0.id < $1.id }
            .lazy.compactMap { $0.fileID.flatMap { demo.files[$0] } }.first
        return Made(photo: photos.first.flatMap { DemoArt.photo(for: $0, width: 960, height: 720) },
                    other: photos.last.flatMap { DemoArt.photo(for: $0, width: 960, height: 720) },
                    sheet: sheet.flatMap { DemoArt.file($0, in: demo)?.thumbnail })
    }
}

private struct SamplePicture: View {
    let which: KeyPath<SamplePictures.Made, Data?>
    @State private var data: Data?

    var body: some View {
        Color.secondary.opacity(0.15)
            .overlay { if let image = Image(data: data) { image.resizable().scaledToFill() } }
            .clipped()
            .task { data = await SamplePictures.made.value[keyPath: which] }
    }
}

private struct ArtCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

/// As-Built Assistant's mark, on the logo's own dark.
private struct AssistantMark: View {
    var body: some View {
        Image(glyph: TypeSymbol.assistant)
            .font(.system(size: 52)).foregroundStyle(Color(red: 0.37, green: 0.83, blue: 1))
            .frame(width: 104, height: 104)
            .background(Color(red: 0.03, green: 0.05, blue: 0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
    }
}

private struct LiquidGlassArt: View {
    var body: some View {
        SamplePicture(which: \.photo)
            .overlay(alignment: .bottom) {
                HStack(spacing: 8) {
                    FilterPillLabel(text: "All", on: true)
                    FilterPillLabel(text: "Photos", symbol: "photo", on: false)
                    FilterPillLabel(text: "Videos", symbol: "video", on: false)
                }
                .glassGroup(spacing: 4)
                .padding(.bottom, 14)
            }
    }
}

private struct AutoTagsArt: View {
    var body: some View {
        ArtCard {
            HStack(spacing: 12) {
                SamplePicture(which: \.photo).frame(width: 118, height: 96).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(["Pump", "Pipe", "Valve"], id: \.self) { tag in
                        Label(tag, systemImage: "tag.fill").font(.caption.weight(.semibold)).foregroundStyle(Color.brand)
                            .padding(.horizontal, 9).padding(.vertical, 5).background(Color.brand.opacity(0.13), in: Capsule())
                    }
                }
            }
        }
    }
}

private struct NamePhotosArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 10) {
                row(\.photo, "IMG_4102", "2026-10-02_093000_pump-and-pipework")
                Divider()
                row(\.other, "IMG_4103", "2026-10-02_093400_open-valve-pit")
            }
        }
        .frame(maxWidth: 340).padding(.horizontal, 20)
    }

    private func row(_ picture: KeyPath<SamplePictures.Made, Data?>, _ old: String, _ new: String) -> some View {
        HStack(spacing: 10) {
            SamplePicture(which: picture).frame(width: 52, height: 40).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(old).font(.caption2).strikethrough().foregroundStyle(.secondary)
                Text(new).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct VisitArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 11) {
                    IconTile(symbol: Pro.Feature.visits.symbol, color: .green, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Pump Station 4").font(.subheadline.weight(.semibold))
                        Text("On site for 25 min").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "camera.fill").foregroundStyle(Color.brand)
                }
                HStack(spacing: 8) {
                    ForEach([\SamplePictures.Made.photo, \.other], id: \.self) { p in
                        SamplePicture(which: p).frame(height: 74).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: 330).padding(.horizontal, 20)
    }
}

private struct VisitReportArt: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("SITE VISIT REPORT").font(.system(size: 8, weight: .bold)).foregroundStyle(Color(red: 0.039, green: 0.518, blue: 0.776))
            Text("Pump Station 4").font(.headline)
            Text("Observations").font(.caption.bold()).padding(.top, 4)
            Text("• 09:05 Gate stiff to open\n• 09:12 Weep at the flange (photo 2)").font(.caption)
            Text("Follow-up actions").font(.caption.bold()).padding(.top, 4)
            Text("• Repack the gland on pump 2").font(.caption)
        }
        .foregroundStyle(.black)
        .frame(width: 230, alignment: .leading)
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 7, y: 3)
    }
}

private struct MarkupArt: View {
    private static let marks = Markup(shapes: [
        .init(tool: .ellipse, points: [.init(0.52, 0.30), .init(0.80, 0.72)], width: 0.008),
        .init(tool: .arrow, points: [.init(0.24, 0.74), .init(0.50, 0.55)], width: 0.008),
        .init(tool: .text, points: [.init(0.07, 0.76)], width: 0.009, text: "Leak here"),
    ])
    var body: some View {
        SamplePicture(which: \.photo)
            .overlay { Canvas { c, size in c.withCGContext { MarkupDrawing.draw(Self.marks, in: $0, size: size) } } }
    }
}

private struct SignatureArt: View {
    /// A made-up squiggle, nobody's signature.
    private static let squiggle = Markup(shapes: [.init(tool: .pen, points: (0...60).map { i in
        let t = Double(i) / 60
        return .init(0.08 + t * 0.8, 0.5 + 0.3 * sin(t * 26) * (1 - t * 0.7))
    }, color: "#111827", width: 0.009)])
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { c, size in c.withCGContext { MarkupDrawing.draw(Self.squiggle, in: $0, size: size) } }.frame(width: 240, height: 80)
            Rectangle().fill(.gray.opacity(0.5)).frame(width: 240, height: 1)
            Text("Signed on site").font(.caption).foregroundStyle(.gray)
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

private struct CompareArt: View {
    private let red = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255), blue = Color(red: 29 / 255, green: 100 / 255, blue: 235 / 255)
    var body: some View {
        ZStack {
            Color.white
            // A valve chamber: the wall both have, the old pipe, and where it's moved to.
            Rectangle().stroke(.gray, lineWidth: 3).frame(width: 150, height: 96)
            Rectangle().fill(red).frame(width: 260, height: 4).offset(y: -18)
            Rectangle().fill(blue).frame(width: 260, height: 4).offset(y: 20)
            Circle().stroke(blue, lineWidth: 3).background(Circle().fill(.white)).frame(width: 26, height: 26).offset(y: 20)
        }
        .frame(maxWidth: 300, maxHeight: 140)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            Text("2 changed areas").font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule()).padding(8)
        }
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        .padding(.horizontal, 20)
    }
}

private struct RestoreArt: View {
    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "doc.zipper").font(.system(size: 52)).foregroundStyle(Color.brand)
            Image(systemName: "arrow.right").font(.title2.bold()).foregroundStyle(.secondary)
            LogoMark(size: 76)
        }
        .padding(22)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

private struct LabelsArt: View {
    @State private var code: CGImage?
    var body: some View {
        HStack(spacing: 14) {
            label("Pump Station 4", "Pump station").rotationEffect(.degrees(-3))
            label("Reservoir 2", "Reservoir").rotationEffect(.degrees(2))
        }
        .padding(.horizontal, 16)
        .task { code = LabelsPDF.code("asbuilt://asset/demo-ps4") }
    }

    private func label(_ name: String, _ type: String) -> some View {
        HStack(spacing: 8) {
            Group { if let code { Image(decorative: code, scale: 1).interpolation(.none).resizable() } else { Color.white } }
                .frame(width: 62, height: 62)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.caption.bold())
                Text(type).font(.caption2)
            }
            .foregroundStyle(.black)
        }
        .padding(9)
        .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }
}

private struct RemindersArt: View {
    var body: some View {
        ArtCard {
            HStack(spacing: 11) {
                LogoMark(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text("Pump Station 4").font(.subheadline.weight(.semibold)); Spacer(); Text("9:00 am").font(.caption2).foregroundStyle(.secondary) }
                    Text("Its inspection is due today.").font(.caption)
                }
            }
        }
        .frame(maxWidth: 330).padding(.horizontal, 20)
    }
}

private struct SearchInsideArt: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(.secondary); Text("gland packing"); Spacer() }
                .font(.subheadline).padding(.horizontal, 13).padding(.vertical, 8).background(.background, in: Capsule())
            ArtCard {
                VStack(alignment: .leading, spacing: 5) {
                    Label("PS4 operation manual.pdf", systemImage: "doc.richtext").font(.caption.weight(.semibold))
                    (Text("…check the ") + Text("gland packing").bold().foregroundStyle(Color.brand) + Text(" every month and tighten it evenly…"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: 330).padding(.horizontal, 20)
    }
}

private struct AddPhotosArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Take a photo", systemImage: "camera")
                    Spacer()
                    Label("Add photos", systemImage: "photo.badge.plus")
                }
                .font(.caption.weight(.semibold)).foregroundStyle(Color.brand)
                HStack(spacing: 8) {
                    ForEach([\SamplePictures.Made.photo, \.other], id: \.self) { p in
                        SamplePicture(which: p).frame(height: 74).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
        .frame(maxWidth: 330).padding(.horizontal, 20)
    }
}

private struct HistoryArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 9) {
                row("12 Mar 2026", 4, "Bearing noise on pump 2", .orange)
                Divider()
                row("9 Dec 2025", 3, "Small weep at the flange", .green)
                Divider()
                row("8 Sep 2025", 2, "Running well", .green)
            }
        }
        .frame(maxWidth: 320).padding(.horizontal, 20)
    }

    private func row(_ day: String, _ condition: Int, _ note: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: color == .orange ? "exclamationmark.circle.fill" : "checkmark.circle.fill").foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(day) · \(Inspection.conditions[condition - 1])").font(.caption.weight(.semibold))
                Text(note).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct BeforeAfterArt: View {
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                SamplePicture(which: \.photo)
                SamplePicture(which: \.photo).saturation(0.15).brightness(-0.12)
                    .mask(alignment: .leading) { Rectangle().frame(width: g.size.width / 2) }
                Rectangle().fill(.white).frame(width: 3).offset(x: g.size.width / 2 - 1.5)
                Image(systemName: "arrow.left.and.right").font(.footnote.bold()).foregroundStyle(.black)
                    .frame(width: 34, height: 34).background(.white, in: Circle()).offset(x: g.size.width / 2 - 17)
            }
            .overlay(alignment: .bottom) {
                HStack { tag("Before"); Spacer(); tag("After") }.padding(10)
            }
        }
    }

    private func tag(_ s: LocalizedStringKey) -> some View {
        Text(s).font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 4).background(.regularMaterial, in: Capsule())
    }
}

private struct PinsArt: View {
    var body: some View {
        SamplePicture(which: \.sheet)
            .overlay {
                GeometryReader { g in
                    PinMark(number: 1, resolved: true).position(x: g.size.width * 0.24, y: g.size.height * 0.62)
                    PinMark(number: 2, resolved: false).position(x: g.size.width * 0.52, y: g.size.height * 0.36)
                    Text("Flange corroded").font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .position(x: g.size.width * 0.52, y: g.size.height * 0.6)
                }
            }
    }
}

private struct TypeIconsArt: View {
    private let icons = ["asset.dam", "asset.reservoir", "asset.watertower", "asset.pump", "asset.treatment",
                         "asset.bore", "asset.valve", "asset.hydrant", "asset.pipeline", "asset.bridge"]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(48), spacing: 12), count: 5), spacing: 14) {
            ForEach(icons, id: \.self) { icon in
                Image(glyph: icon).font(.title2).foregroundStyle(Color.brand)
                    .frame(width: 48, height: 48)
                    .background(.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }
}

private struct PhotoCardsArt: View {
    var body: some View {
        HStack(spacing: 14) { card(\.photo, "Pump 1"); card(\.other, "Pump station 4") }
    }

    private func card(_ which: KeyPath<SamplePictures.Made, Data?>, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SamplePicture(which: which).frame(width: 130, height: 104)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.medium))
                Text("12 Mar 2026").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(8)
        }
        .frame(width: 130, alignment: .leading)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

private struct ChecklistArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 11) {
                row("Pumps run smoothly", "Pass", .green)
                row("No leaks at the flanges", "Fail", .orange)
                row("Alarms tested", "Pass", .green)
                row("Standby generator", "Not applicable", .secondary)
            }
        }
        .frame(maxWidth: 320).padding(.horizontal, 20)
    }

    private func row(_ check: LocalizedStringKey, _ result: LocalizedStringKey, _ color: Color) -> some View {
        HStack { Text(check).font(.caption); Spacer(); Text(result).font(.caption.weight(.semibold)).foregroundStyle(color) }
    }
}

private struct VisitsPageArt: View {
    var body: some View {
        ArtCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconTile(symbol: Pro.Feature.visits.symbol, color: .green, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Pump station 4").font(.caption.weight(.semibold))
                        Text("Arrived 9:05").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(verbatim: "24:10").font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.green)
                }
                HStack(spacing: 8) {
                    tile("camera.fill", .brand); tile("square.and.pencil", .amber); tile("checklist", .violet); tile("ruler", .teal)
                }
                line("camera.fill", .brand, "9:21", "Delivery flange")
                line("text.alignleft", .amber, "9:14", "Gate lock is stiff")
            }
        }
        .frame(maxWidth: 320).padding(.horizontal, 20)
    }

    private func tile(_ symbol: String, _ color: Color) -> some View {
        IconTile(symbol: symbol, color: color, size: 28).frame(maxWidth: .infinity).padding(.vertical, 7)
            .background(Color.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    private func line(_ symbol: String, _ color: Color, _ at: String, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white).frame(width: 20, height: 20).background(color, in: Circle())
            Text(text).font(.caption)
            Spacer()
            Text(verbatim: at).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

private struct ArriveArt: View {
    var body: some View {
        HStack(spacing: 12) {
            LogoMark(size: 38)
            VStack(alignment: .leading, spacing: 1) {
                Text("You're at Pump station 4").font(.caption.weight(.semibold))
                Text("Tap to open it and start a site visit.").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 5)
        .frame(maxWidth: 320).padding(.horizontal, 20)
    }
}

private struct MeasureArt: View {
    var body: some View {
        SamplePicture(which: \.photo)
            .overlay {
                GeometryReader { g in
                    let a = CGPoint(x: g.size.width * 0.2, y: g.size.height * 0.68), b = CGPoint(x: g.size.width * 0.8, y: g.size.height * 0.5)
                    Path { $0.move(to: a); $0.addLine(to: b) }.stroke(Color(red: 0.373, green: 0.827, blue: 1), lineWidth: 3)
                    Circle().fill(.white).frame(width: 11, height: 11).position(a)
                    Circle().fill(.white).frame(width: 11, height: 11).position(b)
                    VStack(spacing: 0) {
                        Text(verbatim: "1.24 m").font(.subheadline.weight(.bold)).monospacedDigit()
                        Text("Falls 15 mm, 1 in 83").font(.caption2)
                    }
                    .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color(red: 0.03, green: 0.07, blue: 0.11).opacity(0.88), in: Capsule())
                    .position(x: g.size.width * 0.5, y: g.size.height * 0.34)
                }
            }
    }
}

/// A valve pit as the sensor sees it: a mesh of triangles.
private struct ScanArt: View {
    var body: some View {
        Canvas { c, size in
            let n = 9, w = size.width / 11, h = size.height / 13
            func p(_ x: Int, _ y: Int) -> CGPoint {
                let u = Double(x) / Double(n) * 2 - 1, v = Double(y) / Double(n) * 2 - 1
                let up = 3.4 * exp(-(u * u + v * v) * 3.2) + 0.25 * sin(Double(x * 5 + y * 3))
                return CGPoint(x: size.width / 2 + (u - v) * 2.6 * w, y: size.height * 0.62 + ((u + v) * 2.1 - up) * h)
            }
            for x in 0..<n {
                for y in 0..<n {
                    var t = Path()
                    t.move(to: p(x, y)); t.addLine(to: p(x + 1, y)); t.addLine(to: p(x + 1, y + 1)); t.closeSubpath()
                    t.move(to: p(x, y)); t.addLine(to: p(x + 1, y + 1)); t.addLine(to: p(x, y + 1)); t.closeSubpath()
                    c.fill(t, with: .color(Color.teal.opacity(0.08 + 0.02 * Double((x + y) % 4))))
                    c.stroke(t, with: .color(Color(red: 0.373, green: 0.827, blue: 1).opacity(0.8)), lineWidth: 0.8)
                }
            }
        }
        .frame(width: 300, height: 180)
        .accessibilityHidden(true)
    }
}
