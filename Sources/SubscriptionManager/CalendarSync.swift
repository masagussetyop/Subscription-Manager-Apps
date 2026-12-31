#if os(macOS)
import AppKit
#endif
import EventKit
import SubscriptionCore

/// Where the events go: an existing calendar, or a new one inside an account.
struct CalendarDestination: Identifiable, Hashable {
    let id: String
    let account: String
    let name: String
}

/// One-way copy of the charges into a calendar. Accounts themselves live in System Settings.
@MainActor @Observable final class CalendarSync {
    private let store = EKEventStore()
    private(set) var destinations: [CalendarDestination] = []
    private(set) var problem: String?
    /// When the calendar was last known to match the app, and how many events that was.
    private(set) var lastSync = UserDefaults.standard.object(forKey: "calendarLastSync") as? Date
    private(set) var lastCount = UserDefaults.standard.integer(forKey: "calendarLastCount")

    var enabled = UserDefaults.standard.bool(forKey: "calendarSync") {
        didSet { UserDefaults.standard.set(enabled, forKey: "calendarSync") }
    }
    /// "calendar:<id>" or "new:<account id>".
    var destination = UserDefaults.standard.string(forKey: "calendarDestination") ?? "" {
        didSet { UserDefaults.standard.set(destination, forKey: "calendarDestination") }
    }

    var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess(language: Language) async -> Bool {
        let granted = (try? await store.requestFullAccessToEvents()) ?? false
        #if os(macOS)
        let help = language.pick("Izinkan akses di System Settings > Privacy & Security > Calendars.",
                                 "Allow access in System Settings > Privacy & Security > Calendars.")
        #else
        let help = language.pick("Izinkan akses penuh di Pengaturan > Privasi & Keamanan > Kalender.",
                                 "Allow full access in Settings > Privacy & Security > Calendars.")
        #endif
        problem = granted ? nil : help
        if granted { reload(language: language) }
        return granted
    }

    func openAccounts() {
        #if os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    /// Call again after an account was added.
    func reload(language: Language) {
        guard allowed else { return }
        store.refreshSourcesIfNecessary()
        let existing = store.calendars(for: .event).filter(\.allowsContentModifications).map {
            CalendarDestination(id: "calendar:" + $0.calendarIdentifier, account: $0.source.title, name: $0.title)
        }
        // Some accounts, Google among them, refuse new calendars; saving then reports it.
        let writable = Set(store.calendars(for: .event).filter(\.allowsContentModifications).map(\.source.sourceIdentifier))
        let fresh = store.sources.filter {
            acceptsNewCalendar($0.sourceType, hasWritableCalendar: writable.contains($0.sourceIdentifier))
        }.map {
            CalendarDestination(id: "new:" + $0.sourceIdentifier, account: $0.title,
                                name: language.pick("Buat kalender \"Langganan\"", "Create a \"Subscriptions\" calendar"))
        }
        destinations = (fresh + existing).sorted {
            ($0.account.lowercased(), $0.id.hasPrefix("new:") ? 0 : 1, $0.name) < ($1.account.lowercased(), $1.id.hasPrefix("new:") ? 0 : 1, $1.name)
        }
    }

    /// Replaces this app's events from the start of the month on. Older ones stay as a record.
    func sync(_ events: [CalendarEvent], language: Language) {
        guard enabled, allowed, !destination.isEmpty else { return }
        do {
            guard let target = try target(language: language) else {
                problem = language.pick("Kalender tujuan tidak ditemukan. Pilih lagi.", "That calendar is gone. Choose again.")
                return
            }
            let keys = Set(events.map(\.key))
            let mine = written.union(keys)
            let signature = target.calendarIdentifier + events.map { "\($0.key)\($0.title)" }.joined()
            let wanted = events.count
            guard signature != UserDefaults.standard.string(forKey: "calendarSignature")
                    || ownEvents(in: target, keys: mine).count != wanted else { return finished(wanted) }
            for event in ownEvents(in: target, keys: mine) { try store.remove(event, span: .thisEvent, commit: false) }
            for item in events {
                let event = EKEvent(eventStore: store)
                event.calendar = target
                event.title = item.title
                event.notes = item.notes
                event.startDate = item.date
                event.endDate = item.date
                event.isAllDay = true
                try store.save(event, span: .thisEvent, commit: false)
            }
            try store.commit()
            UserDefaults.standard.set(signature, forKey: "calendarSignature")
            written = keys
            finished(wanted)
        } catch {
            store.reset()
            problem = error.localizedDescription
        }
    }

    /// The charges this device has put in the calendar, so that only those are taken out again.
    private var written: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "calendarWritten") ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: "calendarWritten") }
    }

    private func finished(_ count: Int) {
        problem = nil
        record(Date(), count)
    }

    /// A new destination has not been written to yet.
    func forgetLastSync() { record(nil, 0) }

    private func record(_ date: Date?, _ count: Int) {
        lastSync = date
        lastCount = count
        UserDefaults.standard.set(date, forKey: "calendarLastSync")
        UserDefaults.standard.set(count, forKey: "calendarLastCount")
    }

    /// Takes this app's events out of a calendar that is no longer the destination.
    func clear(_ previous: String) {
        guard allowed, previous.hasPrefix("calendar:"),
              let calendar = store.calendar(withIdentifier: String(previous.dropFirst(9))) else { return }
        do {
            for event in ownEvents(in: calendar, keys: written) { try store.remove(event, span: .thisEvent, commit: false) }
            try store.commit()
        } catch {
            store.reset()
            problem = error.localizedDescription
        }
    }

    private func target(language: Language) throws -> EKCalendar? {
        if destination.hasPrefix("calendar:") {
            return store.calendar(withIdentifier: String(destination.dropFirst(9)))
        }
        guard let source = store.source(withIdentifier: String(destination.dropFirst(4))) else { return nil }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = language.pick("Langganan", "Subscriptions")
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        // From now on write into the calendar just made.
        destination = "calendar:" + calendar.calendarIdentifier
        reload(language: language)
        return calendar
    }

    private func ownEvents(in calendar: EKCalendar, keys: Set<String>) -> [EKEvent] {
        let month = appCalendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        let end = appCalendar.date(byAdding: .month, value: 14, to: month) ?? month
        return store.events(matching: store.predicateForEvents(withStart: month, end: end, calendars: [calendar]))
            .filter { ownsEvent(notes: $0.notes ?? "", keys: keys) && $0.startDate >= month }
    }
}

/// Holiday feeds and read-only shares are listed as accounts too, but nothing can be made in them.
func acceptsNewCalendar(_ type: EKSourceType, hasWritableCalendar: Bool) -> Bool {
    type == .local || ([.calDAV, .exchange].contains(type) && hasWritableCalendar)
}

func lastSyncText(_ date: Date?, count: Int, today: Date = Date(), _ language: Language) -> String {
    guard let date else { return language.pick("Belum pernah", "Never") }
    let day = appCalendar.isDate(date, inSameDayAs: today) ? language.pick("Hari ini", "Today") : shortDate(date, language, today: today)
    let time = date.formatted(.dateTime.hour().minute().locale(language.locale))
    return "\(day), \(time) · " + language.pick("\(count) acara", count == 1 ? "1 event" : "\(count) events")
}
