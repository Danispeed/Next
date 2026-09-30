import Foundation

/// Short due text: "Today at 09:05", "Yesterday", "Sep 3", "Dec 24, 2025".
enum DueText {
    static func string(for item: ReminderItem, now: Date, calendar: Calendar) -> String? {
        guard let due = item.due else { return nil }

        let day: String
        if calendar.isDate(due, inSameDayAs: now) {
            day = "Today"
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(due, inSameDayAs: yesterday) {
            day = "Yesterday"
        } else if calendar.isDate(due, equalTo: now, toGranularity: .year) {
            day = format(due, "MMM d", calendar: calendar)
        } else {
            day = format(due, "MMM d, y", calendar: calendar)
        }

        if item.isAllDay { return day }
        return "\(day) at \(format(due, "HH:mm", calendar: calendar))"
    }

    private static func format(_ date: Date, _ pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
