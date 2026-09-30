import Foundation
import Observation

/// User preferences, persisted in UserDefaults.
/// Launch at login is not stored here: SMAppService owns that state (see LoginItem).
@MainActor
@Observable
final class AppSettings {
    private enum Key {
        static let listIDs = "selectedListIDs"
        static let includeUndated = "includeUndated"
        static let blankTimeout = "blankTimeoutSeconds"
    }

    /// Calendar identifiers of the included lists. nil means every list, including new ones.
    var selectedListIDs: Set<String>? {
        didSet {
            if let selectedListIDs {
                defaults.set(selectedListIDs.sorted(), forKey: Key.listIDs)
            } else {
                defaults.removeObject(forKey: Key.listIDs)
            }
            onQueueConfigChange?()
        }
    }

    var includeUndated: Bool {
        didSet {
            defaults.set(includeUndated, forKey: Key.includeUndated)
            onQueueConfigChange?()
        }
    }

    /// Seconds without input before the screen goes black. 0 turns blanking off.
    var blankTimeout: Int {
        didSet {
            let clamped = min(max(blankTimeout, 0), 3600)
            if clamped != blankTimeout {
                blankTimeout = clamped
            }
            defaults.set(blankTimeout, forKey: Key.blankTimeout)
            onBlankTimeoutChange?()
        }
    }

    @ObservationIgnored var onQueueConfigChange: (() -> Void)?
    @ObservationIgnored var onBlankTimeoutChange: (() -> Void)?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedListIDs = (defaults.array(forKey: Key.listIDs) as? [String]).map(Set.init)
        includeUndated = defaults.bool(forKey: Key.includeUndated)
        blankTimeout = defaults.object(forKey: Key.blankTimeout) as? Int ?? 30
    }

    var queueConfig: ReminderService.Config {
        ReminderService.Config(listIDs: selectedListIDs, includeUndated: includeUndated)
    }

    func isSelected(_ listID: String) -> Bool {
        selectedListIDs?.contains(listID) ?? true
    }

    func setSelected(_ listID: String, _ selected: Bool, allListIDs: [String]) {
        var ids = selectedListIDs ?? Set(allListIDs)
        if selected {
            ids.insert(listID)
        } else {
            ids.remove(listID)
        }
        selectedListIDs = ids
    }
}
