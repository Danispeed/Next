import Foundation

/// Pure queue rules: what is due now, in what order, and where skipped items go.
enum Queue {
    /// Turns Reminders' due date components into a date. Components without an
    /// hour are all-day reminders and resolve to the start of that day in the
    /// local time zone. Timed components keep their own time zone when they have one.
    static func resolveDue(
        _ components: DateComponents?,
        calendar: Calendar
    ) -> (date: Date, isAllDay: Bool)? {
        guard var components else { return nil }
        let isAllDay = components.hour == nil
        if isAllDay {
            components.timeZone = nil
        }
        components.calendar = nil
        guard let date = calendar.date(from: components) else { return nil }
        return (date, isAllDay)
    }

    /// Due now means the due time has passed, or the reminder is all-day and
    /// due today or earlier.
    static func isDue(_ item: ReminderItem, now: Date, calendar: Calendar) -> Bool {
        guard let due = item.due else { return false }
        if item.isAllDay {
            return calendar.startOfDay(for: due) <= calendar.startOfDay(for: now)
        }
        return due <= now
    }

    /// Unskipped reminders sorted by due date then creation date, followed by
    /// skipped reminders in the order they were skipped.
    static func build(
        from items: [ReminderItem],
        skipped: [String],
        includeUndated: Bool,
        now: Date,
        calendar: Calendar
    ) -> [ReminderItem] {
        let eligible = items.filter { item in
            item.due == nil ? includeUndated : isDue(item, now: now, calendar: calendar)
        }
        let skippedIDs = Set(skipped)
        let fresh = eligible
            .filter { !skippedIDs.contains($0.id) }
            .sorted(by: precedes)
        let byID = Dictionary(eligible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let back = skipped.compactMap { byID[$0] }
        return fresh + back
    }

    /// Oldest due date first, then oldest creation date. Undated reminders last.
    static func precedes(_ a: ReminderItem, _ b: ReminderItem) -> Bool {
        if let order = ascending(a.due, b.due) { return order }
        if let order = ascending(a.created, b.created) { return order }
        return a.id < b.id
    }

    /// nil when equal, so the caller falls through to the next key. nil dates sort last.
    private static func ascending(_ a: Date?, _ b: Date?) -> Bool? {
        switch (a, b) {
        case let (a?, b?): a == b ? nil : a < b
        case (.some, nil): true
        case (nil, .some): false
        case (nil, nil): nil
        }
    }
}

/// Skipped reminder IDs in the order they were skipped. A skipped reminder
/// stays at the back of the queue until it is completed or deleted.
struct SkipList: Equatable, Sendable {
    private(set) var ids: [String]

    init(ids: [String] = []) {
        self.ids = ids
    }

    /// Moves the reminder to the very back, also if it was skipped before.
    mutating func skip(_ id: String) {
        ids.removeAll { $0 == id }
        ids.append(id)
    }

    mutating func remove(_ id: String) {
        ids.removeAll { $0 == id }
    }

    /// Forgets reminders that no longer exist as incomplete reminders.
    mutating func keepOnly(_ existing: Set<String>) {
        ids.removeAll { !existing.contains($0) }
    }
}
