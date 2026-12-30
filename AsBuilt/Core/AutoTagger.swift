import AsBuiltCore
import CoreGraphics
import Foundation
import ImageIO
import Observation
import Vision

/// Tags photos and videos for what's in them (0.16), by itself: Vision looks on the device, free and private, and what it
/// names is kept to `AutoTags`' list. With As-Built Assistant set to it (Pro), new photos on this device are described and
/// tagged by the assistant as well, which knows a valve from a pump far better than Vision does.
@MainActor @Observable
final class AutoTagger {
    static let shared = AutoTagger()

    /// On unless it's turned off in Settings. Kept on this device.
    var enabled: Bool = UserDefaults.standard.object(forKey: "autotag.on") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "autotag.on") }
    }
    /// How many are left to look at, while it's working through them.
    private(set) var left = 0
    /// Why the assistant stopped tagging new photos, until it works again.
    private(set) var problem: String?

    /// Added on this device and waiting for the assistant. Never another device's, or each would send the same picture.
    private var waiting: [ID] = UserDefaults.standard.stringArray(forKey: "autotag.waiting") ?? [] {
        didSet { UserDefaults.standard.set(waiting, forKey: "autotag.waiting") }
    }
    private var running = false
    /// Not on this device yet, so not tried again until the app is next opened.
    private var missing: Set<ID> = []

    /// A photo or video was just added here.
    func added(_ id: ID) { waiting.append(id) }

    /// Works through what hasn't been looked at, a few at a time, so the archive is saved now and then and not for each one.
    func run(store: Store, assistant: AssistantModel, pro: ProStore) async {
        guard !running else { return }
        running = true
        defer { running = false; left = 0 }
        await askAssistant(store: store, assistant: assistant, pro: pro)
        guard enabled else { return }
        while !Task.isCancelled, enabled {
            let todo = store.archive.untagged.filter { !missing.contains($0) }
            left = todo.count
            guard !todo.isEmpty else { break }
            var found: [ID: [String]] = [:]
            for id in todo.prefix(20) {
                guard !Task.isCancelled else { break }
                guard let m = store.archive.media[id] else { continue }
                // A video by its still. A photo at full size when it's here, so a nameplate can be read.
                guard let data = (m.kind == .photo ? store.data(for: id) : nil) ?? store.thumbnail(for: id) else { missing.insert(id); continue }
                let caption = m.caption
                found[id] = await Task.detached(priority: .utility) { Self.look(data) + AutoTags.tags(in: caption) }.value
            }
            let done = found
            if !done.isEmpty { store.change { a in for (id, tags) in done { a.addAutoTags(tags, to: id) } } }
        }
        // Any added while this was going.
        await askAssistant(store: store, assistant: assistant, pro: pro)
    }

    /// New photos, described and tagged by the assistant, only while that's turned on, allowed and paid for.
    private func askAssistant(store: Store, assistant: AssistantModel, pro: ProStore) async {
        guard assistant.settings.tagsNewPhotos else { waiting = []; problem = nil; return }
        guard pro.isPro, assistant.picturesReady else { return }
        for id in waiting {
            guard !Task.isCancelled, assistant.settings.tagsNewPhotos else { return }
            if let m = store.archive.media[id], m.deletedAt == nil {
                do {
                    let s = try await assistant.describe(m, store: store)
                    store.change { $0.keep(s, for: id) }
                    problem = nil
                } catch let e as AssistantError where [.refused, .unreadable, .empty, .cutOff].contains(e) {
                    // This picture only.
                } catch is AssistantModel.PictureError {
                } catch {
                    if !Task.isCancelled { problem = error.localizedDescription }  // the key, the network, the limit: keep them for next time
                    return
                }
            }
            waiting.removeAll { $0 == id }
        }
    }

    /// What Vision sees in a picture, as tags. Only labels it's sure of.
    nonisolated static func look(_ data: Data) -> [String] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600,
              ] as CFDictionary) else { return [] }
        let labels = VNClassifyImageRequest(), words = VNRecognizeTextRequest()
        words.recognitionLevel = .accurate
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([labels, words])
        let sure = (labels.results ?? []).filter { $0.hasMinimumPrecision(0.9, forRecall: 0.01) }.map(\.identifier)
        let signs = (words.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence >= 0.5 }.map(\.string)
        return AutoTags.tags(labels: sure, signs: signs.joined(separator: " "))
    }
}
