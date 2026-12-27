import Foundation

// The reading streak: days in a row on which you marked at least one lesson
// (or company) read. Uses the phone's own time zone, like review cards.
enum Streak {
    /// Gregorian on purpose, so "Sunday" means Sunday whatever calendar the phone uses.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// Days in a row with a read, ending today. If you haven't read anything
    /// yet today, the streak still counts up to yesterday: it isn't broken
    /// until a whole day passes with nothing read.
    static func current(readDates: [Date], now: Date = .now, calendar: Calendar = calendar) -> Int {
        let days = Set(readDates.map { calendar.startOfDay(for: $0) })
        var day = calendar.startOfDay(for: now)
        if !days.contains(day) {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// True if something was read today.
    static func readToday(readDates: [Date], now: Date = .now, calendar: Calendar = calendar) -> Bool {
        readDates.contains { calendar.isDate($0, inSameDayAs: now) }
    }

    /// How many reads in the last 7 days, today included (for the Sunday recap).
    static func readThisWeek(readDates: [Date], now: Date = .now, calendar: Calendar = calendar) -> Int {
        let today = calendar.startOfDay(for: now)
        guard let weekStart = calendar.date(byAdding: .day, value: -6, to: today) else { return 0 }
        return readDates.filter { $0 >= weekStart && $0 <= now }.count
    }

    /// Sunday, when the weekly recap shows.
    static func isSunday(_ now: Date = .now, calendar: Calendar = calendar) -> Bool {
        calendar.component(.weekday, from: now) == 1     // 1 = Sunday in the Gregorian calendar
    }
}
