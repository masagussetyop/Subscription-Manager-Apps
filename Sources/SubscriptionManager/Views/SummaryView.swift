import SwiftUI
import SwiftData
import SubscriptionCore

struct SummaryView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]
    @State private var sharing: SubscriptionRecord?
    @AppStorage("checkEveryDays") private var checkEvery = 90
    @AppStorage("nickname") private var nickname = ""
    @State private var showPaid = false

    var body: some View {
        let subs = records.map(\.info)
        // Money still to prepare: ticked charges are done.
        let week = upcomingCharges(subs, today: state.today, days: 7).filter { !$0.isPaid(calendar: appCalendar) }
        let thisMonth = monthCharges(subs)
        let needs = needsByMethod(week)
        var due: [String: Decimal] = [:]
        for charge in week { due[charge.money.currency, default: 0] += charge.money.amount }
        let upcoming = Array(upcomingCharges(subs, today: state.today, days: 400).filter { !$0.isPaid(calendar: appCalendar) }.prefix(5))

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                HStack(spacing: 12) {
                    metric(state.t("Disiapkan 7 hari", "Due in 7 days"), state.total(due), "calendar.badge.clock")
                    metric(state.t("Per bulan", "Per month"), state.total(monthlyTotals(subs)), "calendar")
                    metric(state.t("Per tahun", "Per year"), state.total(yearlyTotals(subs)), "chart.line.uptrend.xyaxis")
                }
                .fixedSize(horizontal: false, vertical: true)

                if let note = rateNote(subs) {
                    Text(note).font(.caption).foregroundStyle(.secondary).padding(.top, -16)
                }

                if let over = overBudget(subs, budget: state.budget, rates: state.rates.rates), let budget = state.budget {
                    Card {
                        Label(state.t("Biaya per bulan lewat \(formatMoney(over)) dari anggaran \(formatMoney(budget)).",
                                      "Monthly cost is \(formatMoney(over)) over your \(formatMoney(budget)) budget."),
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                let uncounted = budgetLeftOut(subs, budget: state.budget, rates: state.rates.rates)
                if !uncounted.isEmpty {
                    let list = uncounted.joined(separator: ", ")
                    Card {
                        Label(state.t("Anggaran belum menghitung tagihan \(list): kurs belum tersedia.",
                                      "The budget does not count \(list) charges yet: no exchange rate."),
                              systemImage: "questionmark.circle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                let short = shortfalls(state.owed(subs), rates: state.rates.rates)
                if !short.isEmpty {
                    section(state.t("Saldo kurang", "Low balance")) {
                        ForEach(Array(short.enumerated()), id: \.element) { index, item in
                            if index > 0 { Divider() }
                            ShortfallRow(short: item)
                        }
                    }
                }
                let missed = state.overdue(subs)
                if !missed.isEmpty {
                    let owed = missed.reduce(into: [String: Decimal]()) { $0[$1.money.currency, default: 0] += $1.money.amount }
                    section(state.t("Terlewat", "Overdue") + " · \(missed.count) · \(state.total(owed))") {
                        paymentRows(missed)
                    }
                }
                if !thisMonth.isEmpty {
                    let open = thisMonth.filter { !$0.isPaid(calendar: appCalendar) }
                    let remaining = open.reduce(into: [String: Decimal]()) { $0[$1.money.currency, default: 0] += $1.money.amount }
                    if !open.isEmpty {
                        section(state.t("Belum dibayar bulan ini", "Unpaid this month")
                                + " · \(open.count) · \(state.total(remaining))") {
                            paymentRows(open)
                        }
                    }
                }

                section(state.t("Perlu disiapkan per kartu", "To set aside per card")) {
                    if needs.isEmpty {
                        Label(state.t("Tidak ada tagihan 7 hari ke depan", "Nothing due in the next 7 days"),
                              systemImage: "checkmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(needs.enumerated()), id: \.element.method?.id) { index, need in
                        if index > 0 { Divider() }
                        HStack(spacing: 12) {
                            MethodLogo(name: need.method?.name, kind: need.method?.kind, id: need.method?.id)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(need.method?.name ?? state.t("Tanpa metode", "No method")).font(.headline)
                                Text(state.t("sebelum", "before") + " \(shortDate(need.firstDate, state.language)) · \(need.names.joined(separator: ", "))")
                                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            Text(state.total(need.totals)).font(.title3.weight(.semibold)).monospacedDigit()
                        }
                    }
                }

                if !upcoming.isEmpty {
                    section(state.t("Tagihan berikutnya", "Upcoming charges")) {
                        ForEach(Array(upcoming.enumerated()), id: \.element) { index, charge in
                            if index > 0 { Divider() }
                            HStack(spacing: 12) {
                                Monogram(name: charge.sub.name)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(charge.sub.title)
                                    Text(relativeDue(charge.date, today: state.today, state.language))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(formatMoney(charge.money)).monospacedDigit()
                                    if let approx = state.approximately(charge.money) {
                                        Text(approx).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    }
                                }
                            }
                        }
                    }
                }

                let owedToMe = debts(for: subs, today: state.today, calendar: appCalendar)
                if !owedToMe.isEmpty {
                    let sum = owedToMe.reduce(into: [String: Decimal]()) { $0[$1.amount.currency, default: 0] += $1.amount.amount }
                    section(state.t("Patungan belum dibayar ke kamu", "Owed to you") + " · \(state.total(sum))") {
                        ForEach(Array(owedToMe.enumerated()), id: \.element) { index, debt in
                            if index > 0 { Divider() }
                            DebtRow(debt: debt) { sharing = records.first { $0.id == debt.sub.id } }
                        }
                    }
                }

                let paid = thisMonth.filter { $0.isPaid(calendar: appCalendar) }
                if !paid.isEmpty {
                    Card {
                        DisclosureGroup(isExpanded: $showPaid) {
                            VStack(alignment: .leading, spacing: 12) { paymentRows(paid) }
                                .padding(.top, 12)
                        } label: {
                            Text(state.t("Sudah dibayar", "Paid") + " · \(paid.count)/\(thisMonth.count)")
                                .font(.headline)
                        }
                    }
                }

                let asking = dueForCheck(subs, today: state.today, everyDays: checkEvery, since: state.trackingSince,
                                         calendar: appCalendar)
                if !asking.isEmpty {
                    section(state.t("Masih dipakai?", "Still using these?") + " · \(asking.count)") {
                        ForEach(Array(asking.enumerated()), id: \.element.id) { index, sub in
                            if let record = records.first(where: { $0.id == sub.id }) {
                                if index > 0 { Divider() }
                                CheckRow(record: record)
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $sharing) { SharedSheet(record: $0) }
    }

    private var header: some View {
        TimelineView(.everyMinute) { timeline in
            let now = timeline.date
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting(hour: appCalendar.component(.hour, from: now), name: nickname, language: state.language))
                    .font(.largeTitle.weight(.bold))
                Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(state.language.locale))
                     + " · " + now.formatted(.dateTime.hour().minute().locale(state.language.locale)))
                    .font(.title3).foregroundStyle(.secondary).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func paymentRows(_ list: [Charge]) -> some View {
        ForEach(Array(list.enumerated()), id: \.element) { index, charge in
            if index > 0 { Divider() }
            let paid = charge.isPaid(calendar: appCalendar)
            let late = !paid && charge.date < appCalendar.startOfDay(for: state.today)
            HStack(spacing: 12) {
                PaidToggle(charge: charge, records: records)
                Monogram(name: charge.sub.name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(charge.sub.title).strikethrough(paid)
                    Text(chargeDetail(charge, late: late))
                        .font(.subheadline).foregroundStyle(late ? Color.red : Color.secondary)
                }
                Spacer()
                if late { SkipButton(charge: charge, records: records) }
                Text(formatMoney(charge.money)).monospacedDigit()
            }
            .opacity(paid ? 0.55 : 1)
        }
    }

    /// Built in steps: one long concatenation is too slow to type-check for older compilers.
    private func chargeDetail(_ charge: Charge, late: Bool) -> String {
        var parts: [String] = [shortDate(charge.date, state.language),
                               charge.sub.method?.name ?? state.t("Tanpa metode", "No method")]
        if late { parts.append(state.t("terlewat", "overdue")) }
        return parts.joined(separator: " · ")
    }

    private func monthCharges(_ subs: [SubscriptionInfo]) -> [Charge] {
        guard let month = appCalendar.dateInterval(of: .month, for: state.today),
              let last = appCalendar.date(byAdding: .day, value: -1, to: month.end) else { return [] }
        return charges(for: subs, from: month.start, through: last, calendar: appCalendar)
    }

    private func metric(_ title: String, _ value: String, _ icon: String) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon).font(.subheadline).foregroundStyle(.secondary)
                Text(value)
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Card { VStack(alignment: .leading, spacing: 12) { content() } }
        }
    }

    /// Explains a converted total, or why one could not be converted.
    private func rateNote(_ subs: [SubscriptionInfo]) -> String? {
        let foreign = subs.map { effectiveMoney($0) }.filter { $0.currency != state.currency }
        if foreign.isEmpty { return nil }
        if foreign.contains(where: { state.approximately($0) == nil }) {
            return state.t("Sebagian kurs belum tersedia, jadi belum dijumlahkan. Cek Pengaturan.",
                           "Some rates are unavailable, so those are not added up. Check Settings.")
        }
        return state.t("Total dalam \(state.currency) memakai kurs \(state.rates.rates?.date ?? ""); perkiraan.",
                       "Totals in \(state.currency) use rates from \(state.rates.rates?.date ?? ""); approximate.")
    }
}
