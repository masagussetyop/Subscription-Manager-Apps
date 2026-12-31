import Foundation

// A billing date is a day, not a moment. It is stored as noon UTC of that day, so changing
// time zone cannot move it. Older records hold local midnight and are read as they are.

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

public func isStoredDay(_ date: Date) -> Bool {
    date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86400) == 43200
}

public func storedDay(_ date: Date, calendar: Calendar) -> Date {
    guard !isStoredDay(date) else { return date }
    var parts = calendar.dateComponents([.year, .month, .day], from: date)
    parts.hour = 12
    return utc.date(from: parts) ?? date
}

public func localDay(_ stored: Date, calendar: Calendar) -> Date {
    guard isStoredDay(stored) else { return stored }
    return calendar.date(from: utc.dateComponents([.year, .month, .day], from: stored)) ?? stored
}
