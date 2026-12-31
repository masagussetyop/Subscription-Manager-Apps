import Foundation

/// What the desktop widget shows. The app writes it; the widget cannot read the database.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable {
        public var title: String
        public var date: Date
        /// The billed price as text, in its own currency.
        public var price: String
        /// The same in the default currency; nil when there is no rate.
        public var amount: Decimal?

        public init(title: String, date: Date, price: String, amount: Decimal?) {
            self.title = title
            self.date = date
            self.price = price
            self.amount = amount
        }
    }

    public var currency: String
    public var language: Language
    public var items: [Item]

    public init(currency: String, language: Language, items: [Item]) {
        self.currency = currency
        self.language = language
        self.items = items
    }

    /// Items from `day` on, so a snapshot written yesterday drops what has passed.
    public func upcoming(from day: Date, calendar: Calendar) -> [Item] {
        items.filter { $0.date >= calendar.startOfDay(for: day) }
    }

    public func due(within days: Int, of day: Date, calendar: Calendar) -> Money {
        let end = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: day)) ?? day
        let total = upcoming(from: day, calendar: calendar).filter { $0.date <= end }.compactMap(\.amount).reduce(0, +)
        return Money(amount: total, currency: currency)
    }

    /// Charges left out of `due` for want of a rate, so the total can say it is short.
    public func unconverted(within days: Int, of day: Date, calendar: Calendar) -> Int {
        let end = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: day)) ?? day
        return upcoming(from: day, calendar: calendar).filter { $0.date <= end && $0.amount == nil }.count
    }
}

/// Unticked charges for the next two months.
public func widgetSnapshot(_ subs: [SubscriptionInfo], today: Date, currency: String, language: Language,
                           rates: ExchangeRates?, calendar: Calendar) -> WidgetSnapshot {
    let end = calendar.date(byAdding: .day, value: 62, to: today) ?? today
    let items = charges(for: subs, from: today, through: end, calendar: calendar)
        .filter { !$0.isPaid(calendar: calendar) }
        .prefix(40)
        .map { WidgetSnapshot.Item(title: $0.sub.title, date: $0.date, price: formatMoney($0.money),
                                   amount: convert($0.money, to: currency, rates: rates)?.amount) }
    return WidgetSnapshot(currency: currency, language: language, items: Array(items))
}
