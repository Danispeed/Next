import Foundation

/// A reminder as the queue sees it. Plain value type with no EventKit types,
/// so the queue logic is testable and can later be sent over serial.
struct ReminderItem: Identifiable, Equatable, Sendable {
    /// EventKit calendarItemIdentifier.
    let id: String
    let title: String
    /// Resolved due date. Start of the day for all-day reminders.
    let due: Date?
    let isAllDay: Bool
    let created: Date?
}
