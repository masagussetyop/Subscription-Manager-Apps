import SubscriptionCore
import SwiftUI
import WidgetKit

private struct Entry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

private func readSnapshot() -> WidgetSnapshot? {
    #if os(macOS)
    // The sandbox moves the home folder, so the app's file is found from the real one.
    guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
    let file = URL(filePath: String(cString: home))
        .appending(path: "Library/Application Support/SubscriptionManager/widget.json")
    #else
    // On the iPhone the app and the widget share only their app group.
    guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String,
          let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
    let file = folder.appending(path: "widget.json")
    #endif
    return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
}

private struct Provider: TimelineProvider {
    private static let sample = WidgetSnapshot(currency: "IDR", language: .id, items: [
        .init(title: "Netflix", date: Date().addingTimeInterval(2 * 86400), price: "Rp186.000", amount: 186000),
        .init(title: "Spotify", date: Date().addingTimeInterval(5 * 86400), price: "Rp59.000", amount: 59000),
    ])

    func placeholder(in context: Context) -> Entry { Entry(date: Date(), snapshot: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), snapshot: readSnapshot() ?? (context.isPreview ? Self.sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // Redrawn just after midnight so "in 2 days" stays right; the app also asks for a reload on changes.
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        completion(Timeline(entries: [Entry(date: Date(), snapshot: readSnapshot())],
                            policy: .after(tomorrow.addingTimeInterval(60))))
    }
}

private struct WidgetBody: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let calendar = Calendar.current
        if let snapshot = entry.snapshot {
            let language = snapshot.language
            let items = snapshot.upcoming(from: entry.date, calendar: calendar)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(language.pick("Disiapkan 7 hari", "Due in 7 days")).font(.caption).foregroundStyle(.secondary)
                    Text(formatMoney(snapshot.due(within: 7, of: entry.date, calendar: calendar)))
                        .font(.title3.weight(.semibold)).minimumScaleFactor(0.6).lineLimit(1)
                    let left = snapshot.unconverted(within: 7, of: entry.date, calendar: calendar)
                    if left > 0 {
                        Text(language.pick("+\(left) tanpa kurs", "+\(left) without a rate"))
                            .font(.caption2).foregroundStyle(.orange).lineLimit(1)
                    }
                }
                Divider()
                if items.isEmpty {
                    Text(language.pick("Tidak ada tagihan", "Nothing due")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(items.prefix(rows).enumerated()), id: \.offset) { _, item in
                    row(item, language: language, calendar: calendar)
                }
                Spacer(minLength: 0)
            }
        } else {
            Text("Buka Subscription Manager sekali.\nOpen Subscription Manager once.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private var rows: Int {
        switch family {
        case .systemSmall: 2
        case .systemMedium: 3
        default: 9
        }
    }

    @ViewBuilder private func row(_ item: WidgetSnapshot.Item, language: Language, calendar: Calendar) -> some View {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: entry.date), to: item.date).day ?? 0
        let when = days == 0 ? language.pick("hari ini", "today")
            : days == 1 ? language.pick("besok", "tomorrow") : language.pick("\(days) hari", "\(days) days")
        HStack(spacing: 4) {
            Text(item.title).lineLimit(1)
            Spacer(minLength: 4)
            if family != .systemSmall {
                Text(item.price).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
            Text(when).foregroundStyle(days <= 1 ? .red : .secondary).lineLimit(1)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .font(.caption)
    }
}

private struct UpcomingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "upcoming", provider: Provider()) { entry in
            WidgetBody(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tagihan / Upcoming charges")
        .description("Tagihan terdekat dan uang yang perlu disiapkan. / The next charges and what to set aside.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct SubscriptionWidgets: WidgetBundle {
    var body: some Widget { UpcomingWidget() }
}
