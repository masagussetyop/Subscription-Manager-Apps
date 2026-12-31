import Charts
import SwiftData
import SwiftUI
import SubscriptionCore

private enum TrendStyle: String, CaseIterable { case bar, line, area }
private enum ShareStyle: String, CaseIterable { case bars, donut }

struct HistoryScreen: View {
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
        let months = months(in: history)

        List {
            Section {
                LabeledContent(state.t("Bulan ini", "This month"), value: label(totals[keys.last ?? ""] ?? 0))
                LabeledContent(state.t("Rata-rata per bulan", "Monthly average"), value: label(paidMonths == 0 ? 0 : paid / Decimal(paidMonths)))
                LabeledContent(state.t("Total \(range) bulan", "Last \(range) months"), value: label(paid))
            }
            Section(state.t("Pembayaran", "Payments")) {
                Picker(state.t("Rentang", "Range"), selection: $range) {
                    Text(state.t("6 bulan", "6 months")).tag(6)
                    Text(state.t("12 bulan", "12 months")).tag(12)
                }
                .pickerStyle(.segmented)
                Picker(state.t("Grafik", "Chart"), selection: $trend) {
                    Text(state.t("Batang", "Bar")).tag(TrendStyle.bar)
                    Text(state.t("Garis", "Line")).tag(TrendStyle.line)
                    Text("Area").tag(TrendStyle.area)
                }
                .pickerStyle(.segmented)
                spendingChart(totals, keys).padding(.vertical, 8)
            }
            Section(state.t("Biaya per bulan menurut kategori", "Monthly cost by category")) {
                categoryChart(subs)
            }
            if history.isEmpty {
                Section(state.t("Riwayat", "History")) {
                    Text(state.t("Belum ada. Centang tagihan yang sudah dibayar.", "Nothing yet. Tick the charges you have paid."))
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(months, id: \.self) { month in
                monthSection(month, history.filter { $0.day.hasPrefix(month) }, newest: month == months.first)
            }
        }
    }

    private func monthSection(_ month: String, _ rows: [Payment], newest: Bool) -> some View {
        let total = rows.reduce(into: [String: Decimal]()) { $0[$1.money.currency, default: 0] += $1.money.amount }
        let open = Binding(get: { newest != toggled.contains(month) },
                           set: { _ in toggled.formSymmetricDifference([month]) })
        return Section {
            DisclosureGroup(isExpanded: open) {
                ForEach(rows, id: \.self) { row($0) }
            } label: {
                HStack {
                    Text(monthName(month, format: "MMMM yyyy")).fontWeight(.semibold)
                    Spacer()
                    Text("\(rows.count) · \(state.total(total))").font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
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
                BarMark(x: x, y: y, width: .ratio(0.6))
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
        // A phone has no room for full amounts above each month.
        if amount > 0 {
            Text(number(amount).formatted(.number.notation(.compactName).locale(state.language.locale)))
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func categoryChart(_ subs: [SubscriptionInfo]) -> some View {
        let costs = categoryCosts(subs, in: state.currency, rates: state.rates.rates)
        let largest = costs.first.map { number($0.amount) } ?? 0
        let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .red]
        if costs.isEmpty {
            Text(state.t("Belum ada langganan aktif.", "No active subscriptions yet.")).foregroundStyle(.secondary)
        } else {
            Picker(state.t("Grafik", "Chart"), selection: $share) {
                Text(state.t("Batang", "Bar")).tag(ShareStyle.bars)
                Text("Donut").tag(ShareStyle.donut)
            }
            .pickerStyle(.segmented)
            if share == .donut {
                Chart(Array(costs.enumerated()), id: \.element) { index, cost in
                    SectorMark(angle: .value("Total", number(cost.amount)), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(3)
                        .foregroundStyle(colors[index % colors.count])
                }
                .frame(height: 200)
                .padding(.vertical, 8)
                ForEach(Array(costs.enumerated()), id: \.element) { index, cost in
                    HStack(spacing: 8) {
                        Circle().fill(colors[index % colors.count]).frame(width: 10, height: 10)
                        Text(categoryName(cost))
                        Spacer()
                        Text(label(cost.amount)).monospacedDigit()
                    }
                }
            } else {
                ForEach(costs, id: \.self) { cost in
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(categoryName(cost), value: label(cost.amount))
                        GeometryReader { space in
                            RoundedRectangle(cornerRadius: 4).fill(Color.accentColor)
                                .frame(width: max(4, space.size.width * number(cost.amount) / largest))
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
    }

    private func categoryName(_ cost: CategoryCost) -> String {
        cost.name.isEmpty ? state.t("Tanpa kategori", "No category") : categoryLabel(cost.name, state.language)
    }

    private func row(_ payment: Payment) -> some View {
        HStack(spacing: 12) {
            Monogram(name: payment.sub.name, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(payment.sub.title)
                Text(date(payment.day).map { shortDate($0, state.language) } ?? payment.day)
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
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
        formatter.locale = state.language.locale
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private func number(_ amount: Decimal) -> Double { NSDecimalNumber(decimal: amount).doubleValue }

    private func label(_ amount: Decimal) -> String {
        formatMoney(Money(amount: amount, currency: state.currency))
    }
}
