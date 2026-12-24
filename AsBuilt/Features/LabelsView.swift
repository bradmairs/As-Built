import AsBuiltCore
import PDFKit
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import AVFoundation
import UIKit
import VisionKit
#endif

/// QR labels (Pro): choose the assets and the paper, then print, share or save the sheet.
struct LabelsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("labels.sheet") private var sheetID = LabelSheet.all[0].id
    @State private var chosen: Set<ID>
    @State private var used = 0
    @State private var query = ""
    @State private var pdf: Data?
    @State private var exporting = false

    init(assets: Set<ID> = []) { _chosen = State(initialValue: assets) }

    private var sheet: LabelSheet { LabelSheet.all.first { $0.id == sheetID } ?? LabelSheet.all[0] }

    var body: some View {
        NavigationStack {
            Group {
                if let pdf { PDFViewer(data: pdf) } else { choices }
            }
            .navigationTitle("QR labels")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if pdf == nil { Button("Close") { dismiss() } } else { Button("Back") { pdf = nil } }
                }
                if let pdf {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button { exporting = true } label: { Label("Download", systemImage: "arrow.down.circle") }
                        Button { Printer.print(pdf, name: "Asset labels") } label: { Label("Print", systemImage: "printer") }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Make", action: make).disabled(chosen.isEmpty) }
                }
            }
            .fileExporter(isPresented: $exporting, document: pdf.map { BytesDocument(data: $0, name: "Asset labels.pdf", type: .pdf) },
                          contentType: .pdf, defaultFilename: "Asset labels.pdf") { _ in }
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 680)
        #endif
    }

    private var choices: some View {
        let words = Search.words(query)
        let assets = store.archive.liveAssets.filter { words.isEmpty || Search.matches(words, in: [$0.name, $0.address, store.archive.type(of: $0)?.label]) }
        return GlassList {
            Section {
                Picker("Paper", selection: $sheetID) { ForEach(LabelSheet.all) { Text($0.name).tag($0.id) } }
                    .onChange(of: sheetID) { _, _ in used = 0 }
                Stepper(used == 0 ? "A new sheet" : "\(used) already used", value: $used, in: 0...(sheet.perPage - 1))
            } footer: {
                Text("Print at actual size (100%), not \"fit to page\", so the labels line up. Scan one with the camera to open its asset, on a device with this archive in As-Built.")
            }
            Section {
                ForEach(assets) { a in
                    let on = chosen.contains(a.id)
                    Button { if on { chosen.remove(a.id) } else { chosen.insert(a.id) } } label: {
                        HStack {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Color.accentColor : .secondary)
                            VStack(alignment: .leading) {
                                Text(a.name)
                                if let p = store.archive.asset(a.parentID) { Text(p.name).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            } header: {
                HStack {
                    Text(chosen.isEmpty ? "Assets" : "Assets (\(chosen.count) chosen)")
                    Spacer()
                    let all = Set(assets.map(\.id))
                    Button(all.isSubset(of: chosen) ? "Clear" : "Choose all") {
                        if all.isSubset(of: chosen) { chosen.subtract(all) } else { chosen.formUnion(all) }
                    }
                    .font(.caption).disabled(assets.isEmpty)
                }
            }
        }
        .searchable(text: $query)
    }

    private func make() {
        let labels = store.archive.liveAssets.filter { chosen.contains($0.id) }.map { a in
            LabelsPDF.Label(name: a.name, place: store.archive.asset(a.parentID)?.name ?? a.address ?? "",
                            type: store.archive.type(of: a)?.label ?? "", link: RecordLink(.asset, a.id).url)
        }
        pdf = LabelsPDF.render(labels, on: sheet, used: used)
    }
}

/// The system's print panel for a PDF, at its own size.
@MainActor
enum Printer {
    static func print(_ pdf: Data, name: String) {
        #if os(iOS)
        let c = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = name
        info.outputType = .general
        c.printInfo = info
        c.printingItem = pdf
        c.present(animated: true)
        #else
        guard let doc = PDFDocument(data: pdf), let window = NSApp.keyWindow else { return }
        let info = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        if let box = doc.page(at: 0)?.bounds(for: .mediaBox) { info.paperSize = box.size }
        guard let job = doc.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false) else { return }
        job.jobTitle = name
        job.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        #endif
    }
}

/// Asks for the labels, or shows what they are to someone without Pro.
struct LabelsButton: View {
    @Environment(ProStore.self) private var pro
    var assets: Set<ID> = []
    let title: LocalizedStringKey
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: { Label(title, systemImage: Pro.Feature.labels.symbol) }
            .sheet(isPresented: $showing) {
                if pro.isPro { LabelsView(assets: assets) } else { PaywallView(reason: .labels) }
            }
    }
}

#if os(iOS)
/// Scans a label and opens what it's for. Free: a printed label always works.
struct ScanLabelButton: View {
    @State private var showing = false
    var body: some View {
        if DataScannerViewController.isSupported {
            Button { showing = true } label: { Label("Scan a label", systemImage: "qrcode.viewfinder") }
                .sheet(isPresented: $showing) { ScanLabelView() }
        }
    }
}

private struct ScanLabelView: View {
    @Environment(Store.self) private var store
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var allowed: Bool?
    @State private var unknown = false

    var body: some View {
        NavigationStack {
            Group {
                switch allowed {
                case true?: LabelScanner(found: found).ignoresSafeArea(edges: .bottom)
                case false?:
                    EmptyState(title: "The camera is off", symbol: "camera", message: "Allow As-Built to use the camera in the Settings app to scan labels.")
                case nil: ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                Text(unknown ? "That code isn't for anything in this archive." : "Point the camera at an asset's label.")
                    .font(.callout.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.thinMaterial, in: Capsule()).padding(.bottom, 24)
            }
            .navigationTitle("Scan a label")
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task { allowed = await AVCaptureDevice.requestAccess(for: .video) }
    }

    private func found(_ text: String) {
        guard let link = store.archive.scanned(text) else { unknown = true; return }
        dismiss()
        nav.open(link)
    }
}

private struct LabelScanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let c = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                                          recognizesMultipleItems: false, isHighlightingEnabled: true)
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: DataScannerViewController, context: Context) { if !c.isScanning { try? c.startScanning() } }
    static func dismantleUIViewController(_ c: DataScannerViewController, coordinator: Coordinator) { c.stopScanning() }
    func makeCoordinator() -> Coordinator { Coordinator(found) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        init(_ found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in addedItems { if let text = code.payloadStringValue { found(text); return } }
        }
    }
}
#endif
