import Charts
import SwiftData
import SwiftUI
import SubscriptionCore

struct HistoryView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]

    var body: some View {
        let subs = records.map(\.info)
        let history = payments(for: subs)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                section(state.t("Dibayar 6 bulan terakhir", "Paid in the last 6 months")) { spendingChart(history) }
                section(state.t("Biaya per bulan menurut kategori", "Monthly cost by category")) { categoryChart(subs) }
                if history.isEmpty {
                    section(state.t("Riwayat", "History")) {
                        Text(state.t("Belum ada. Centang tagihan yang sudah dibayar.", "Nothing yet. Tick the charges you have paid."))
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(months(in: history), id: \.self) { month in
                    let rows = history.filter { $0.day.hasPrefix(month) }
                    let total = rows.reduce(into: [String: Decimal]()) { $0[$1.money.currency, default: 0] += $1.money.amount }
                    section("\(monthName(month, format: "MMMM yyyy")) · \(state.total(total))") {
                        ForEach(Array(rows.enumerated()), id: \.element) { index, payment in
                            if index > 0 { Divider() }
                            row(payment)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func spendingChart(_ history: [Payment]) -> some View {
        let totals = monthlySpending(history, in: state.currency, rates: state.rates.rates)
        let keys = (0..<6).reversed().compactMap { back in
            appCalendar.date(byAdding: .month, value: -back, to: state.today)
                .map { String(dayKey($0, calendar: appCalendar).prefix(7)) }
        }
        Chart(keys, id: \.self) { key in
            let amount = totals[key] ?? 0
            BarMark(x: .value("Bulan", monthName(key, format: "MMM")), y: .value("Total", number(amount)), width: .ratio(0.5))
                .cornerRadius(4)
                .annotation(position: .top) {
                    if amount > 0 { Text(label(amount)).font(.caption).foregroundStyle(.secondary) }
                }
        }
        .chartYAxis(.hidden)
        .frame(height: 180)
    }

    @ViewBuilder
    private func categoryChart(_ subs: [SubscriptionInfo]) -> some View {
        let costs = categoryCosts(subs, in: state.currency, rates: state.rates.rates)
        let largest = costs.first.map { number($0.amount) } ?? 0
        if costs.isEmpty {
            Text(state.t("Belum ada langganan aktif.", "No active subscriptions yet.")).foregroundStyle(.secondary)
        } else {
            ForEach(costs, id: \.self) { cost in
                HStack(spacing: 12) {
                    Text(cost.name.isEmpty ? state.t("Tanpa kategori", "No category") : categoryLabel(cost.name, state.language))
                        .lineLimit(1)
                        .frame(width: 140, alignment: .leading)
                    GeometryReader { space in
                        RoundedRectangle(cornerRadius: 4).fill(Color.accentColor)
                            .frame(width: max(4, space.size.width * number(cost.amount) / largest))
                    }
                    .frame(height: 10)
                    Text(label(cost.amount)).monospacedDigit().frame(width: 130, alignment: .trailing)
                }
            }
        }
    }

    private func row(_ payment: Payment) -> some View {
        HStack(spacing: 12) {
            Monogram(name: payment.sub.name, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.sub.title)
                Text(date(payment.day).map { shortDate($0, state.language) } ?? payment.day).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Text(formatMoney(payment.money)).monospacedDigit()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Card { VStack(alignment: .leading, spacing: 12) { content() } }
        }
    }

    /// Newest first, as the history already is.
    private func months(in history: [Payment]) -> [String] {
        history.reduce(into: []) { keys, payment in
            let key = String(payment.day.prefix(7))
            if keys.last != key { keys.append(key) }
        }
    }

    private func date(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        return appCalendar.date(from: DateComponents(year: parts.first, month: parts.count > 1 ? parts[1] : 1,
                                                     day: parts.count > 2 ? parts[2] : 1))
    }

    private func monthName(_ key: String, format: String) -> String {
        guard let date = date(key) else { return key }
        let formatter = DateFormatter()
        formatter.calendar = appCalendar
        formatter.locale = Locale(identifier: state.language == .id ? "id_ID" : "en_US")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private func number(_ amount: Decimal) -> Double { NSDecimalNumber(decimal: amount).doubleValue }

    private func label(_ amount: Decimal) -> String {
        formatMoney(Money(amount: amount, currency: state.currency))
    }
}
