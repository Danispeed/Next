import EventKit
import Foundation
import Observation
import os

/// All EventKit access lives here. The window and the future serial device talk
/// to Reminders only through this type: read `queue`, call `complete` or `skip`.
///
/// Skip state lives here too, so every client sees the same queue. A skipped
/// reminder stays at the back until it is completed or deleted.
@MainActor
@Observable
final class ReminderService {
    enum Access: Equatable {
        case unknown
        case granted
        case denied
    }

    struct Config: Equatable {
        /// Calendar identifiers of the lists to include. nil means every list.
        var listIDs: Set<String>?
        var includeUndated = false
    }

    struct ReminderList: Identifiable, Hashable {
        let id: String
        let title: String
        let account: String
    }

    enum ServiceError: LocalizedError {
        case notFound

        var errorDescription: String? {
            switch self {
            case .notFound: "Reminder not found. It may have been deleted."
            }
        }
    }

    private(set) var access: Access = .unknown
    /// Reminders due now, in order. The first element is the current task.
    private(set) var queue: [ReminderItem] = []
    /// Every reminder list, for the settings window.
    private(set) var lists: [ReminderList] = []

    var current: ReminderItem? { queue.first }

    var config = Config() {
        didSet {
            guard config != oldValue else { return }
            Task { await refresh() }
        }
    }

    private struct FetchedReminder: Sendable {
        let item: ReminderItem
        let listID: String
    }

    private static let skipsKey = "skippedReminderIDs"

    @ObservationIgnored private var store = EKEventStore()
    @ObservationIgnored private var fetched: [ReminderItem] = []
    @ObservationIgnored private var skips: SkipList {
        didSet {
            if skips != oldValue { defaults.set(skips.ids, forKey: Self.skipsKey) }
        }
    }
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let calendar = Calendar.autoupdatingCurrent
    @ObservationIgnored private let log = Logger(subsystem: "no.dathiaso.Next", category: "reminders")

    /// Skipped reminders are kept in `defaults`, so they stay at the back
    /// across restarts until they are completed or deleted.
    init(config: Config = Config(), defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        skips = SkipList(ids: defaults.stringArray(forKey: Self.skipsKey) ?? [])
    }

    /// Requests access if needed, then keeps the queue fresh: on store changes
    /// (including edits from other devices), every minute and at midnight.
    func start() async {
        await requestAccess()
        startObserving()
        await refresh()
    }

    @discardableResult
    func requestAccess() async -> Bool {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        log.info("Reminders authorization status: \(String(describing: status.rawValue), privacy: .public)")

        switch status {
        case .fullAccess:
            access = .granted
        case .notDetermined:
            let log = log
            let granted = await withCheckedContinuation { continuation in
                store.requestFullAccessToReminders { @Sendable granted, error in
                    if let error {
                        log.error("Access request failed: \(error.localizedDescription, privacy: .public)")
                    }
                    continuation.resume(returning: granted)
                }
            }
            log.info("Access request answered: \(granted, privacy: .public)")
            if granted {
                // A store created before access was granted can stay empty.
                store = EKEventStore()
            }
            access = granted ? .granted : .denied
        default:
            // .denied, .restricted, .writeOnly
            access = .denied
        }
        return access == .granted
    }

    /// Fetches incomplete reminders from the selected lists and rebuilds the queue.
    func refresh() async {
        if access != .granted {
            // Access may have been granted in System Settings since the last check.
            guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return }
            store = EKEventStore()
            access = .granted
        }

        let calendars = store.calendars(for: .reminder)
        let newLists = calendars
            .map { ReminderList(id: $0.calendarIdentifier, title: $0.title, account: $0.source?.title ?? "") }
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
        if newLists != lists { lists = newLists }

        generation += 1
        let thisGeneration = generation

        // Fetch from every list, not only the selected ones, so a skip is only
        // forgotten when its reminder is really completed or deleted.
        let all: [FetchedReminder]
        if calendars.isEmpty {
            all = []
        } else {
            let predicate = store.predicateForIncompleteReminders(
                withDueDateStarting: nil,
                ending: nil,
                calendars: calendars
            )
            let result = await withCheckedContinuation { continuation in
                store.fetchReminders(matching: predicate) { @Sendable reminders in
                    continuation.resume(returning: reminders.map(Self.fetchedReminders(from:)))
                }
            }
            guard let result else {
                log.error("Fetching reminders failed")
                return
            }
            all = result
        }

        // A newer refresh started while this one was fetching.
        guard thisGeneration == generation else { return }

        skips.keepOnly(Set(all.map(\.item.id)))
        let selected = config.listIDs
        fetched = all
            .filter { selected?.contains($0.listID) ?? true }
            .map(\.item)
        rebuild()
    }

    /// Marks the reminder completed in Reminders and saves.
    func complete(_ id: String) throws {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
            throw ServiceError.notFound
        }
        reminder.isCompleted = true
        try store.save(reminder, commit: true)
        log.info("Completed reminder")
        fetched.removeAll { $0.id == id }
        skips.remove(id)
        rebuild()
    }

    /// Moves the reminder to the back of the queue, where it stays until it is
    /// completed. Reminders itself is not touched.
    func skip(_ id: String) {
        skips.skip(id)
        rebuild()
    }

    // MARK: - Private

    private func rebuild(now: Date = .now) {
        let newQueue = Queue.build(
            from: fetched,
            skipped: skips.ids,
            includeUndated: config.includeUndated,
            now: now,
            calendar: calendar
        )
        if newQueue != queue { queue = newQueue }
    }

    private func startObserving() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let refresh: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        observers.append(center.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main, using: refresh))
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main, using: refresh))

        // Fire on the minute so a reminder due at 14:00 shows up at 14:00.
        let nextMinute = calendar.nextDate(
            after: .now,
            matching: DateComponents(second: 0),
            matchingPolicy: .nextTime
        ) ?? .now.addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    nonisolated private static func fetchedReminders(from reminders: [EKReminder]) -> [FetchedReminder] {
        let calendar = Calendar.autoupdatingCurrent
        return reminders.compactMap { reminder in
            guard !reminder.isCompleted else { return nil }
            let due = Queue.resolveDue(reminder.dueDateComponents, calendar: calendar)
            let item = ReminderItem(
                id: reminder.calendarItemIdentifier,
                title: reminder.title ?? "",
                due: due?.date,
                isAllDay: due?.isAllDay ?? false,
                created: reminder.creationDate
            )
            return FetchedReminder(item: item, listID: reminder.calendar?.calendarIdentifier ?? "")
        }
    }
}
