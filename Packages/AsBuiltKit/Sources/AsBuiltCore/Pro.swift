import Foundation

/// As-Built Pro: the products, and what Pro adds, as plain rules. The purchase itself is StoreKit 2 in the app, checked
/// on the device: no server, no third-party SDK. Prices come from App Store Connect, in the buyer's currency
/// (ROADMAP.md: A$4.99 a month or A$49.99 lifetime, launched at A$2.99 / A$29.99).
///
/// The whole archive is free and stays free. Pro adds field and power features on top; never someone's own data.
public enum Pro {
    /// An auto-renewable subscription, the only plan in the "As-Built Pro" subscription group.
    public static let monthly = "com.bradmairs.asbuilt.pro.monthly"
    /// A non-consumable: Pro for good.
    public static let lifetime = "com.bradmairs.asbuilt.pro.lifetime"
    public static let products = [monthly, lifetime]

    /// What Pro adds, in the order the paywall shows them.
    public enum Feature: String, CaseIterable, Sendable {
        case ask, photos, visits, measure, checklists, report, dossier, markup, compare, labels, folderWatch

        public var title: String {
            switch self {
            case .ask: return "Ask your archive"
            case .photos: return "Photos named and described for you"
            case .visits: return "Site visits"
            case .measure: return "Measure and scan with LiDAR"
            case .checklists: return "Inspection checklists"
            case .report: return "Site visit reports, drafted"
            case .dossier: return "Asset dossiers"
            case .markup: return "Mark up photos and drawings"
            case .compare: return "Compare drawing revisions"
            case .labels: return "QR labels for your assets"
            case .folderWatch: return "Watch a folder on your Mac"
            }
        }

        public var detail: String {
            switch self {
            case .ask: return "Connect Claude, ChatGPT or your own Ollama and ask in plain words: when an asset was last inspected, which drawing shows a valve, what was found on the last visit. Answers link straight to the assets, drawings and photos."
            case .photos: return "Pick a photo, a selection or everything on an asset, and As-Built Assistant suggests captions, tags, names and the asset each may be of. You choose what to keep, and no picture is sent until you allow it."
            case .visits: return "Start a visit at an asset, and every photo and file you add goes onto it, or onto the part you're at. Jot notes as you walk around. Finish, and there's a draft report ready to edit and save as a PDF. Visits you've made stay yours, Pro or not."
            case .measure: return "Point an iPhone Pro or iPad Pro at a pipe, a pit or a wall and measure it: distances with their fall and grade, heights, runs and areas, saved on a photo. Or walk around something and keep it as a 3D model on the asset. What you've saved opens on every device, Pro or not."
            case .checklists: return "Write a checklist for each type of asset, then carry it out on site: pass, fail or not applicable, with notes and photos for each check, and a PDF report kept with the asset. Finished inspections and their reports stay yours, Pro or not."
            case .report: return "A first draft of a site visit report from an asset's photos, captions, tags, inspections and notes, for you to edit and keep with the asset."
            case .dossier: return "Hand over an asset as one PDF: its details and inspections, its parts, a register of drawings and files, its photos with captions, and the current drawings themselves. Every file stays free to open, download and export one by one."
            case .markup: return "Draw on a photo or a drawing with a finger, Apple Pencil or the mouse: arrows, circles, notes and highlights, saved as a copy beside the original, which never changes."
            case .compare: return "Lay two revisions of a drawing over each other: what was added is blue, what was taken away is red, and every changed area is counted. Worked out on your device."
            case .labels: return "Print a sheet of labels, one for each asset. Scan one on site with the camera to open that asset. Scanning is free, so labels you've printed always work."
            case .folderWatch: return "Point As-Built at a folder (a NAS share, Dropbox or a camera's import folder) and new photos and files are added as they land, filed on their assets."
            }
        }

        public var symbol: String {
            switch self {
            case .ask: return TypeSymbol.assistant
            case .photos: return "photo.badge.checkmark"
            case .visits: return "figure.walk"
            case .measure: return "ruler"
            case .checklists: return "checklist"
            case .report: return "doc.text.magnifyingglass"
            case .dossier: return "books.vertical"
            case .markup: return "pencil.and.outline"
            case .compare: return "square.on.square.intersection.dashed"
            case .labels: return "qrcode"
            case .folderWatch: return "folder.badge.gearshape"
            }
        }
    }
}
