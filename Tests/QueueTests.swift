import Foundation
import Testing

private let oslo: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    oslo.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func item(
    _ id: String,
    due: Date? = nil,
    allDay: Bool = false,
    created: Date? = nil
) -> ReminderItem {
    ReminderItem(id: id, title: id, due: due, isAllDay: allDay, created: created)
}

private func build(
    _ items: [ReminderItem],
    skipped: [String] = [],
    includeUndated: Bool = false,
    now: Date
) -> [String] {
    Queue.build(from: items, skipped: skipped, includeUndated: includeUndated, now: now, calendar: oslo)
        .map(\.id)
}

struct DueNowTests {
    let now = date(2026, 9, 30, 12, 0)

    @Test func timedReminderInThePastIsDue() {
        #expect(build([item("a", due: date(2026, 9, 30, 11, 59))], now: now) == ["a"])
    }

    @Test func timedReminderExactlyNowIsDue() {
        #expect(build([item("a", due: now)], now: now) == ["a"])
    }

    @Test func timedReminderLaterTodayIsNotDue() {
        #expect(build([item("a", due: date(2026, 9, 30, 12, 1))], now: now) == [])
    }

    @Test func allDayReminderTodayIsDueJustAfterMidnight() {
        let earlyMorning = date(2026, 9, 30, 0, 1)
        #expect(build([item("a", due: date(2026, 9, 30), allDay: true)], now: earlyMorning) == ["a"])
    }

    @Test func allDayReminderYesterdayIsDue() {
        #expect(build([item("a", due: date(2026, 9, 29), allDay: true)], now: now) == ["a"])
    }

    @Test func allDayReminderTomorrowIsNotDue() {
        let lateEvening = date(2026, 9, 30, 23, 59)
        #expect(build([item("a", due: date(2026, 10, 1), allDay: true)], now: lateEvening) == [])
    }

    @Test func undatedRemindersAreExcludedByDefault() {
        #expect(build([item("a")], now: now) == [])
    }

    @Test func undatedRemindersAreIncludedWhenEnabled() {
        #expect(build([item("a")], includeUndated: true, now: now) == ["a"])
    }
}

struct SortTests {
    let now = date(2026, 9, 30, 12, 0)

    @Test func oldestDueFirst() {
        let items = [
            item("today", due: date(2026, 9, 30, 9, 0)),
            item("lastWeek", due: date(2026, 9, 23, 9, 0)),
            item("yesterday", due: date(2026, 9, 29, 9, 0)),
        ]
        #expect(build(items, now: now) == ["lastWeek", "yesterday", "today"])
    }

    @Test func sameDueSortsByCreationDate() {
        let due = date(2026, 9, 30, 9, 0)
        let items = [
            item("newer", due: due, created: date(2026, 9, 2)),
            item("older", due: due, created: date(2026, 9, 1)),
        ]
        #expect(build(items, now: now) == ["older", "newer"])
    }

    @Test func allDayTodaySortsBeforeTimedToday() {
        let items = [
            item("timed", due: date(2026, 9, 30, 8, 0)),
            item("allDay", due: date(2026, 9, 30), allDay: true),
        ]
        #expect(build(items, now: now) == ["allDay", "timed"])
    }

    @Test func undatedSortLastByCreationDate() {
        let items = [
            item("undatedNew", created: date(2026, 9, 20)),
            item("dated", due: date(2026, 9, 30, 9, 0), created: date(2026, 9, 25)),
            item("undatedOld", created: date(2026, 9, 10)),
        ]
        #expect(build(items, includeUndated: true, now: now) == ["dated", "undatedOld", "undatedNew"])
    }
}

struct SkipTests {
    let now = date(2026, 9, 30, 12, 0)
    var items: [ReminderItem] {
        [
            item("a", due: date(2026, 9, 30, 8, 0)),
            item("b", due: date(2026, 9, 30, 9, 0)),
            item("c", due: date(2026, 9, 30, 10, 0)),
        ]
    }

    @Test func skippedGoToTheBackInSkipOrder() {
        #expect(build(items, skipped: ["b", "a"], now: now) == ["c", "b", "a"])
    }

    @Test func skippedItemsThatAreNoLongerDueAreDropped() {
        #expect(build(items, skipped: ["gone", "a"], now: now) == ["b", "c", "a"])
    }

    @Test func skippingAgainMovesToTheEnd() {
        var skips = SkipList()
        skips.skip("a")
        skips.skip("b")
        skips.skip("a")
        #expect(skips.ids == ["b", "a"])
    }

    @Test func skipsStartFromSavedIDs() {
        var skips = SkipList(ids: ["a", "b"])
        skips.skip("c")
        #expect(skips.ids == ["a", "b", "c"])
    }

    @Test func removeDropsOneSkip() {
        var skips = SkipList(ids: ["a", "b", "c"])
        skips.remove("b")
        #expect(skips.ids == ["a", "c"])
    }

    @Test func keepOnlyDropsRemindersThatAreGone() {
        var skips = SkipList(ids: ["done", "a", "deleted", "b"])
        skips.keepOnly(["a", "b", "notSkipped"])
        #expect(skips.ids == ["a", "b"])
    }

    @Test func skippedReminderStaysAtTheBackAcrossDays() {
        var skips = SkipList()
        skips.skip("a")
        let nextWeek = date(2026, 10, 7, 12, 0)
        #expect(build(items, skipped: skips.ids, now: nextWeek) == ["b", "c", "a"])
    }
}

struct ResolveDueTests {
    @Test func componentsWithoutHourAreAllDay() throws {
        let due = try #require(Queue.resolveDue(DateComponents(year: 2026, month: 9, day: 30), calendar: oslo))
        #expect(due.isAllDay)
        #expect(due.date == date(2026, 9, 30))
    }

    @Test func allDayIgnoresComponentTimeZone() throws {
        let components = DateComponents(timeZone: TimeZone(identifier: "America/Los_Angeles"), year: 2026, month: 9, day: 30)
        let due = try #require(Queue.resolveDue(components, calendar: oslo))
        #expect(due.date == date(2026, 9, 30))
    }

    @Test func timedUsesComponentTimeZone() throws {
        let components = DateComponents(timeZone: TimeZone(identifier: "UTC"), year: 2026, month: 9, day: 30, hour: 10, minute: 0)
        let due = try #require(Queue.resolveDue(components, calendar: oslo))
        #expect(!due.isAllDay)
        #expect(due.date == date(2026, 9, 30, 12, 0)) // Oslo is UTC+2 in September
    }

    @Test func floatingTimedUsesLocalTimeZone() throws {
        let components = DateComponents(year: 2026, month: 9, day: 30, hour: 10, minute: 30)
        let due = try #require(Queue.resolveDue(components, calendar: oslo))
        #expect(due.date == date(2026, 9, 30, 10, 30))
    }

    @Test func missingComponentsMeanNoDueDate() {
        #expect(Queue.resolveDue(nil, calendar: oslo) == nil)
    }
}

struct DueTextTests {
    let now = date(2026, 9, 30, 12, 0)

    private func text(_ item: ReminderItem) -> String? {
        DueText.string(for: item, now: now, calendar: oslo)
    }

    @Test func timedToday() {
        #expect(text(item("a", due: date(2026, 9, 30, 9, 5))) == "Today at 09:05")
    }

    @Test func timedYesterday() {
        #expect(text(item("a", due: date(2026, 9, 29, 18, 0))) == "Yesterday at 18:00")
    }

    @Test func allDayToday() {
        #expect(text(item("a", due: date(2026, 9, 30), allDay: true)) == "Today")
    }

    @Test func allDayOlderThisYear() {
        #expect(text(item("a", due: date(2026, 9, 3), allDay: true)) == "Sep 3")
    }

    @Test func timedOlderThisYear() {
        #expect(text(item("a", due: date(2026, 9, 3, 14, 0))) == "Sep 3 at 14:00")
    }

    @Test func olderThanThisYearIncludesYear() {
        #expect(text(item("a", due: date(2025, 12, 24), allDay: true)) == "Dec 24, 2025")
    }

    @Test func undatedHasNoText() {
        #expect(text(item("a")) == nil)
    }
}
