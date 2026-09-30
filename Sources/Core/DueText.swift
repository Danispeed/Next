import Foundation

/// Short Norwegian due text: "i dag kl. 09:05", "i går", "3. sep.", "24. des. 2025".
enum DueText {
    static func string(for item: ReminderItem, now: Date, calendar: Calendar) -> String? {
        guard let due = item.due else { return nil }

        let day: String
        if calendar.isDate(due, inSameDayAs: now) {
            day = "i dag"
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(due, inSameDayAs: yesterday) {
            day = "i går"
        } else if calendar.isDate(due, equalTo: now, toGranularity: .year) {
            day = format(due, "d. MMM", calendar: calendar)
        } else {
            day = format(due, "d. MMM y", calendar: calendar)
        }

        if item.isAllDay { return day }
        return "\(day) kl. \(format(due, "HH:mm", calendar: calendar))"
    }

    private static func format(_ date: Date, _ pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "nb_NO")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
