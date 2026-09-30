import Foundation
import Observation

/// Wires settings to the reminder service and the screen blanker, and runs the
/// two user actions with a short guard against accidental double presses.
@MainActor
@Observable
final class AppModel {
    let service: ReminderService
    let settings: AppSettings
    let blanker: IdleBlanker

    /// Shown under the buttons when completing fails. Cleared by the next action.
    private(set) var errorMessage: String?

    @ObservationIgnored private var lastAction = Date.distantPast
    @ObservationIgnored private let minimumActionInterval: TimeInterval = 0.35

    init() {
        let settings = AppSettings()
        self.settings = settings
        service = ReminderService(config: settings.queueConfig)
        blanker = IdleBlanker(timeout: TimeInterval(settings.blankTimeout))

        settings.onQueueConfigChange = { [weak self] in
            guard let self else { return }
            service.config = self.settings.queueConfig
        }
        settings.onBlankTimeoutChange = { [weak self] in
            guard let self else { return }
            blanker.timeout = TimeInterval(self.settings.blankTimeout)
        }
    }

    func completeCurrent() {
        guard let item = service.current, acceptAction() else { return }
        do {
            try service.complete(item.id)
            errorMessage = nil
        } catch {
            errorMessage = "Kunne ikke fullføre: \(error.localizedDescription)"
        }
    }

    func skipCurrent() {
        guard let item = service.current, acceptAction() else { return }
        service.skip(item.id)
        errorMessage = nil
    }

    private func acceptAction() -> Bool {
        let now = Date()
        guard now.timeIntervalSince(lastAction) >= minimumActionInterval else { return false }
        lastAction = now
        return true
    }
}
