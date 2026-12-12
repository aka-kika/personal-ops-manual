import Foundation
import Observation

/// Pin to Top: a pinned page comes first in its category's list.
///
/// Two ways in, one answer. The operator pins pages in bulk with `pinned: true` in a page's
/// frontmatter (all index and overview pages at once, say). Kika pins or unpins one page with
/// right-click; that choice is kept in the app's own settings, never written into the page, so
/// it works on a locked folder. Her choice wins over the page's key; setting it back to what
/// the page says forgets it.
@MainActor
@Observable
final class PinStore {
    /// Page id to pinned or not, only where it differs from the page's own key.
    private(set) var overrides: [String: Bool]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        overrides = ShotMode.isActive ? [:] : defaults.dictionary(forKey: AppSettings.pinOverridesKey) as? [String: Bool] ?? [:]
    }

    func isPinned(_ doc: OpsDocument) -> Bool { overrides[doc.id] ?? doc.isPinnedInPage }

    func toggle(_ doc: OpsDocument) {
        let pinned = !isPinned(doc)
        overrides[doc.id] = pinned == doc.isPinnedInPage ? nil : pinned
        if !ShotMode.isActive { defaults.set(overrides, forKey: AppSettings.pinOverridesKey) }
    }

    /// Pinned pages first; each group keeps the order it came in.
    func pinnedFirst(_ docs: [OpsDocument]) -> [OpsDocument] {
        docs.filter { isPinned($0) } + docs.filter { !isPinned($0) }
    }
}
