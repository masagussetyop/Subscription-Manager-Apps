import Charts
import SwiftData
import SwiftUI
import SubscriptionCore

private enum TrendStyle: String, CaseIterable { case bar, line, area }
private enum ShareStyle: String, CaseIterable { case bars, donut }

struct HistoryView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]
    @AppStorage("historyChart") private var trend = TrendStyle.bar
    @AppStorage("historyMonths") private var range = 6
    @AppStorage("categoryChart") private var share = ShareStyle.bars
    /// Months opened or closed by hand; the newest starts open.
    @State private var toggled: Set<String> = []

    var body: some View {
        let subs = records.map(\.info)
        let history = payments(for: subs)
        let totals = monthlySpending(history, in: state.currency, rates: state.rates.rates)
        let keys = monthKeys()
        let paid = keys.reduce(Decimal()) { $0 + (totals[$1] ?? 0) }
        let paidMonths = keys.filter { (totals[$0] ?? 0) > 0 }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    metric(state.t("Bulan ini", "This month"), label(totals[keys.last ?? ""] ?? 0))
                    metric(state.t("Rata-rata per bulan", "Monthly average"), label(paidMonths == 0 ? 0 : paid / Decimal(paidMonths)))
                    metric(state.t("Total \(range) bulan", "Last \(range) months"), label(paid))
                }
                .fixedSize(horizontal: false, vertical: true)

                chartCard(state.t("Pembayaran", "Payments")) {
                    Picker(state.t("Rentang", "Range"), selection: $range) {
                        Text(state.t("6 bulan", "6 months")).tag(6)
                        Text(state.t("12 bulan", "12 months")).tag(12)
                    }
                    Picker(state.t("Grafik", "Chart"), selection: $trend) {
                        Text(state.t("Batang", "Bar")).tag(TrendStyle.bar)
                        Text(state.t("Garis", "Line")).tag(TrendStyle.line)
                        Text("Area").tag(TrendStyle.area)
                    }
                } content: {
                    spendingChart(totals, keys)
                }
                chartCard(state.t("Biaya per bulan menurut kategori", "Monthly cost by category")) {
                    Picker(state.t("Grafik", "Chart"), selection: $share) {
                        Text(state.t("Batang", "Bar")).tag(ShareStyle.bars)
                        Text("Donut").tag(ShareStyle.donut)
                    }
                } content: {
                    categoryChart(subs)
                }

                Text(state.t("Riwayat", "History")).font(.title3.weight(.semibold))
                if history.isEmpty {
                    Card {
                        Text(state.t("Belum ada. Centang tagihan yang sudah dibayar.", "Nothing yet. Tick the charges you have paid."))
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(months(in: history), id: \.self) { month in
                    monthCard(month, history.filter { $0.day.hasPrefix(month) }, newest: month == months(in: history).first)
                }
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private func monthCard(_ month: String, _ rows: [Payment], newest: Bool) -> some View {
        let total = rows.reduce(into: [String: Decimal]()) { $0[$1.money.currency, default: 0] += $1.money.amount }
        let open = Binding(get: { newest != toggled.contains(month) },
                           set: { _ in toggled.formSymmetricDifference([month]) })
        return Card {
            DisclosureGroup(isExpanded: open) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(rows.enumerated()), id: \.element) { index, payment in
                        if index > 0 { Divider() }
                        row(payment)
                    }
                }
                .padding(.top, 12)
            } label: {
                HStack {
                    Text(monthName(month, format: "MMMM yyyy")).font(.headline)
                    Spacer()
                    Text("\(rows.count) · \(state.total(total))").foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }

    /// A titled card with the chart's own choices beside the title.
    private func chartCard<Options: View, Content: View>(_ title: String, @ViewBuilder options: () -> Options,
                                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title).font(.headline)
                Spacer()
                options()
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
            }
            Card { VStack(alignment: .leading, spacing: 12) { content() } }
        }
    }

    private func monthKeys() -> [String] {
        (0..<range).reversed().compactMap { back in
            appCalendar.date(byAdding: .month, value: -back, to: state.today)
                .map { String(dayKey($0, calendar: appCalendar).prefix(7)) }
        }
    }

    private func spendingChart(_ totals: [String: Decimal], _ keys: [String]) -> some View {
        Chart(keys, id: \.self) { key in
            let amount = totals[key] ?? 0
            let x = PlottableValue.value("Bulan", monthName(key, format: "MMM"))
            let y = PlottableValue.value("Total", number(amount))
            switch trend {
            case .bar:
                BarMark(x: x, y: y, width: .ratio(0.5))
                    .cornerRadius(4)
                    .annotation(position: .top) { amountNote(amount) }
            case .line:
                LineMark(x: x, y: y)
                PointMark(x: x, y: y)
                    .annotation(position: .top) { amountNote(amount) }
            case .area:
                AreaMark(x: x, y: y).opacity(0.25)
                LineMark(x: x, y: y)
                PointMark(x: x, y: y)
                    .annotation(position: .top) { amountNote(amount) }
            }
        }
        .chartYAxis(.hidden)
        .frame(height: 200)
    }

    @ViewBuilder private func amountNote(_ amount: Decimal) -> some View {
        // Twelve months leave no room for full amounts.
        if amount > 0 {
            Text(range > 6 ? number(amount).formatted(.number.notation(.compactName).locale(state.language.locale))
                           : label(amount))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func categoryChart(_ subs: [SubscriptionInfo]) -> some View {
        let costs = categoryCosts(subs, in: state.currency, rates: state.rates.rates)
        let largest = costs.first.map { number($0.amount) } ?? 0
        let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .red]
        if costs.isEmpty {
            Text(state.t("Belum ada langganan aktif.", "No active subscriptions yet.")).foregroundStyle(.secondary)
        } else if share == .donut {
            HStack(spacing: 24) {
                Chart(Array(costs.enumerated()), id: \.element) { index, cost in
                    SectorMark(angle: .value("Total", number(cost.amount)), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(3)
                        .foregroundStyle(colors[index % colors.count])
                }
                .frame(width: 180, height: 180)
                VStack(spacing: 8) {
                    ForEach(Array(costs.enumerated()), id: \.element) { index, cost in
                        HStack(spacing: 8) {
                            Circle().fill(colors[index % colors.count]).frame(width: 10, height: 10)
                            Text(categoryName(cost)).lineLimit(1)
                            Spacer()
                            Text(label(cost.amount)).monospacedDigit()
                        }
                    }
                }
            }
        } else {
            ForEach(costs, id: \.self) { cost in
                HStack(spacing: 12) {
                    Text(categoryName(cost))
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

    private func categoryName(_ cost: CategoryCost) -> String {
        cost.name.isEmpty ? state.t("Tanpa kategori", "No category") : categoryLabel(cost.name, state.language)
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
