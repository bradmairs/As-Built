import AsBuiltCore
import CoreSpotlight
import Foundation
import UniformTypeIdentifiers
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Keeps the system up to date with the archive (0.3): the widgets' glance (in the App Group, iPhone and iPad) and the
/// Spotlight index of assets and drawings. Run a moment after the archive changes, not on every keystroke.
@MainActor
final class SystemIntegration {
    static let shared = SystemIntegration()
    private var pending: Task<Void, Never>?
    private var lastGlance: Glance?
    private var lastEntries: [SpotlightEntry] = []

    func archiveChanged(_ archive: Archive) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            updateGlance(archive)
            updateSpotlight(archive)
            Reminders.shared.refresh(archive)
        }
    }

    private func updateGlance(_ archive: Archive) {
        #if os(iOS)
        var glance = Glance(archive)
        // The date it was worked out changes every time; only tell the widgets when what they show changed.
        glance.updated = lastGlance?.updated ?? glance.updated
        guard glance != lastGlance, let defaults = UserDefaults(suiteName: Glance.group) else { return }
        lastGlance = glance
        defaults.set(glance.data, forKey: Glance.key)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func updateSpotlight(_ archive: Archive) {
        let entries = SpotlightEntry.entries(archive)
        guard entries != lastEntries else { return }
        let gone = Set(lastEntries.map(\.link.identifier)).subtracting(entries.map(\.link.identifier))
        lastEntries = entries
        let index = CSSearchableIndex.default()
        if !gone.isEmpty { index.deleteSearchableItems(withIdentifiers: Array(gone)) { _ in } }
        let items = entries.map { e -> CSSearchableItem in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = e.title
            attributes.contentDescription = e.detail
            attributes.keywords = e.keywords
            return CSSearchableItem(uniqueIdentifier: e.link.identifier, domainIdentifier: "archive", attributeSet: attributes)
        }
        index.indexSearchableItems(items) { _ in }
    }
}
