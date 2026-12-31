import Foundation

/// An all-day calendar entry for one charge.
public struct CalendarEvent: Hashable, Sendable {
    public var title: String
    public var date: Date
    public var notes: String
    /// "subscription id|billing day".
    public var key: String
}

/// Written into every event's notes, so syncing never touches events the user made.
public let calendarEventMark = "[subscription-manager]"

/// Charges from the start of this month to a year ahead.
public func calendarEvents(_ subs: [SubscriptionInfo], today: Date, language: Language, calendar: Calendar) -> [CalendarEvent] {
    let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
    let end = calendar.date(byAdding: .month, value: 12, to: today) ?? today
    let note = language.pick("Dibuat oleh Subscription Manager. Ubah di app, bukan di sini.",
                             "Made by Subscription Manager. Change it in the app, not here.")
    return charges(for: subs, from: start, through: end, calendar: calendar).map { charge in
        let key = "\(charge.sub.id.uuidString)|\(dayKey(charge.date, calendar: calendar))"
        return CalendarEvent(title: (charge.isPaid(calendar: calendar) ? "✓ " : "") + "\(charge.sub.title): \(formatMoney(charge.money))",
                      date: charge.date, notes: note + "\n" + calendarEventMark + " " + key, key: key)
    }
}

/// Whether an event is this device's to replace: one it wrote or is about to write, or one from before events had keys.
/// Another device's events are left alone.
public func ownsEvent(notes: String, keys: Set<String>) -> Bool {
    guard let mark = notes.range(of: calendarEventMark) else { return false }
    let key = notes[mark.upperBound...].prefix { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
    return key.isEmpty || keys.contains(key)
}
