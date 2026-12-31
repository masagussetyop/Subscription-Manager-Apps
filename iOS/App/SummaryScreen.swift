import SwiftData
import SwiftUI
import SubscriptionCore

struct SummaryScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var records: [SubscriptionRecord]
    @AppStorage("checkEveryDays") private var checkEvery = 90
    @AppStorage("nickname") private var nickname = ""
    @State private var sharing: SubscriptionRecord?
    @State private var stopping: SubscriptionRecord?
    @State private var showPaid = false
    @State private var copied: Set<String> = []
    @Environment(\.openURL) private var openURL

    var body: some View {
        let subs = records.map(\.info)
        List {
            header
            if records.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label(state.t("Belum ada langganan", "No subscriptions yet"), systemImage: "creditcard")
                    } description: {
                        Text(state.t("Tambah satu, atau pulihkan backup dari Mac di menu Lainnya.",
                                     "Add one, or restore a backup from your Mac in More."))
                    } actions: {
                        Button(state.t("Tambah langganan", "Add subscription")) { state.addingNew = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                totals(subs)
                warnings(subs)
                charges(subs)
                owedToMe(subs)
                stillUsing(subs)
            }
        }
        .toolbar {
            Button(state.t("Tambah", "Add"), systemImage: "plus") { state.addingNew = true }
        }
        .sheet(item: $sharing) { SharedSheet(record: $0) }
        .confirmationDialog(state.t("Tandai \(stopping?.info.title ?? "") sudah berhenti?", "Mark \(stopping?.info.title ?? "") as stopped?"),
                            isPresented: Binding(get: { stopping != nil }, set: { if !$0 { stopping = nil } }),
                            titleVisibility: .visible, presenting: stopping) { record in
            if let link = cancelLink(record) {
                Button(state.t("Tandai dan buka link berhenti", "Mark and open cancellation page")) {
                    stop(record)
                    openURL(link)
                }
            }
            Button(state.t("Tandai berhenti", "Mark as stopped")) { stop(record) }
        } message: { _ in
            Text(state.t("Ini hanya menandai di app. Hentikan juga langganannya di layanan tersebut.",
                         "This only marks it here. Cancel it with the service as well."))
        }
    }

    private var header: some View {
        TimelineView(.everyMinute) { timeline in
            let now = timeline.date
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting(hour: appCalendar.component(.hour, from: now), name: nickname, language: state.language))
                    .font(.title2.weight(.bold))
                Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(state.language.locale)))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
    }

    private func totals(_ subs: [SubscriptionInfo]) -> some View {
        let week = upcomingCharges(subs, today: state.today, days: 7).filter { !$0.isPaid(calendar: appCalendar) }
        return Section {
            total(state.t("Disiapkan 7 hari", "Due in 7 days"), state.total(sum(week)), "calendar.badge.clock")
            total(state.t("Per bulan", "Per month"), state.total(monthlyTotals(subs)), "calendar")
            total(state.t("Per tahun", "Per year"), state.total(yearlyTotals(subs)), "chart.line.uptrend.xyaxis")
        } footer: {
            if let note = rateNote(subs) { Text(note) }
        }
    }

    private func total(_ title: String, _ value: String, _ icon: String) -> some View {
        LabeledContent {
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
        } label: {
            Label(title, systemImage: icon)
        }
    }

    @ViewBuilder private func warnings(_ subs: [SubscriptionInfo]) -> some View {
        if let over = overBudget(subs, budget: state.budget, rates: state.rates.rates), let budget = state.budget {
            Section {
                Label(state.t("Biaya per bulan lewat \(formatMoney(over)) dari anggaran \(formatMoney(budget)).",
                              "Monthly cost is \(formatMoney(over)) over your \(formatMoney(budget)) budget."),
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
        }
        let uncounted = budgetLeftOut(subs, budget: state.budget, rates: state.rates.rates)
        if !uncounted.isEmpty {
            let list = uncounted.joined(separator: ", ")
            Section {
                Label(state.t("Anggaran belum menghitung tagihan \(list): kurs belum tersedia.",
                              "The budget does not count \(list) charges yet: no exchange rate."),
                      systemImage: "questionmark.circle.fill")
                    .foregroundStyle(.orange)
            }
        }
        let short = shortfalls(state.owed(subs), rates: state.rates.rates)
        if !short.isEmpty {
            Section(state.t("Saldo kurang", "Low balance")) {
                ForEach(short, id: \.self) { item in
                    HStack(spacing: 12) {
                        MethodLogo(name: item.method.name, kind: item.method.kind, id: item.method.id)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.method.name)
                            Text(state.t("Untuk 30 hari ke depan", "For the next 30 days"))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(state.t("Kurang", "Short") + " " + formatMoney(item.missing))
                            .monospacedDigit().foregroundStyle(.red)
                    }
                }
            }
        }
    }

    @ViewBuilder private func charges(_ subs: [SubscriptionInfo]) -> some View {
        let missed = state.overdue(subs)
        if !missed.isEmpty {
            Section(state.t("Terlewat", "Overdue") + " · \(state.total(sum(missed)))") {
                ForEach(missed, id: \.self) { ChargeRow(charge: $0, records: records) }
            }
        }
        let month = monthCharges(subs)
        let open = month.filter { !$0.isPaid(calendar: appCalendar) }
        if !open.isEmpty {
            Section(state.t("Belum dibayar bulan ini", "Unpaid this month") + " · \(state.total(sum(open)))") {
                ForEach(open, id: \.self) { ChargeRow(charge: $0, records: records) }
            }
        }
        let week = upcomingCharges(subs, today: state.today, days: 7).filter { !$0.isPaid(calendar: appCalendar) }
        let needs = needsByMethod(week)
        Section(state.t("Perlu disiapkan per kartu", "To set aside per card")) {
            if needs.isEmpty {
                Label(state.t("Tidak ada tagihan 7 hari ke depan", "Nothing due in the next 7 days"),
                      systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            ForEach(needs, id: \.method?.id) { need in
                HStack(spacing: 12) {
                    MethodLogo(name: need.method?.name, kind: need.method?.kind, id: need.method?.id)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(need.method?.name ?? state.t("Tanpa metode", "No method"))
                        Text(state.t("sebelum", "before") + " \(shortDate(need.firstDate, state.language)) · \(need.names.joined(separator: ", "))")
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Text(state.total(need.totals)).fontWeight(.semibold).monospacedDigit()
                }
            }
        }
        let upcoming = Array(upcomingCharges(subs, today: state.today, days: 400)
            .filter { !$0.isPaid(calendar: appCalendar) }.prefix(5))
        if !upcoming.isEmpty {
            Section(state.t("Tagihan berikutnya", "Upcoming charges")) {
                ForEach(upcoming, id: \.self) { charge in
                    HStack(spacing: 12) {
                        Monogram(name: charge.sub.name, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(charge.sub.title)
                            Text(relativeDue(charge.date, today: state.today, state.language))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Amount(money: charge.money)
                    }
                }
            }
        }
        let paid = month.filter { $0.isPaid(calendar: appCalendar) }
        if !paid.isEmpty {
            Section {
                DisclosureGroup(state.t("Sudah dibayar", "Paid") + " · \(paid.count)/\(month.count)", isExpanded: $showPaid) {
                    ForEach(paid, id: \.self) { ChargeRow(charge: $0, records: records) }
                }
            }
        }
    }

    @ViewBuilder private func owedToMe(_ subs: [SubscriptionInfo]) -> some View {
        let owed = debts(for: subs, today: state.today, calendar: appCalendar)
        if !owed.isEmpty {
            let amounts = owed.reduce(into: [String: Decimal]()) { $0[$1.amount.currency, default: 0] += $1.amount.amount }
            Section(state.t("Patungan belum dibayar ke kamu", "Owed to you") + " · \(state.total(amounts))") {
                ForEach(owed, id: \.self) { debt in
                    let key = "\(debt.sub.id)-\(debt.member.id)-\(debt.amount.currency)"
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Monogram(name: debt.member.name, size: 32, circle: true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(debt.member.name) · \(debt.sub.title)")
                                Text(dates(debt)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Text(formatMoney(debt.amount)).monospacedDigit()
                        }
                        HStack {
                            Button(copied.contains(key) ? state.t("Tersalin", "Copied") : state.t("Salin pesan", "Copy message")) {
                                copy(debt)
                                copied.insert(key)
                            }
                            Button(state.t("Rincian", "Details")) { sharing = records.first { $0.id == debt.sub.id } }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    @ViewBuilder private func stillUsing(_ subs: [SubscriptionInfo]) -> some View {
        let asking = dueForCheck(subs, today: state.today, everyDays: checkEvery, since: state.trackingSince,
                                 calendar: appCalendar)
        if !asking.isEmpty {
            Section(state.t("Masih dipakai?", "Still using these?")) {
                ForEach(asking, id: \.id) { sub in
                    if let record = records.first(where: { $0.id == sub.id }) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                Monogram(name: sub.name, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sub.title)
                                    Text(state.t("Hemat", "Save") + " " + state.total(yearlyTotals([sub]))
                                         + state.t(" per tahun kalau berhenti", " a year by stopping"))
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            HStack {
                                Button(state.t("Masih dipakai", "Still using")) {
                                    record.checkedAt = Date()
                                    state.save(context)
                                }
                                Button(state.t("Berhenti…", "Stop…")) { stopping = record }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
    }

    private func dates(_ debt: Debt) -> String {
        debt.days.map { dayText($0, state.language) }.joined(separator: ", ")
    }

    private func copy(_ debt: Debt) {
        UIPasteboard.general.string = state.t(
            "Hai \(debt.member.name), patungan \(debt.sub.name): \(formatMoney(debt.amount)) untuk tagihan \(dates(debt)). Makasih!",
            "Hi \(debt.member.name), your \(debt.sub.name) share: \(formatMoney(debt.amount)) for \(dates(debt)). Thanks!")
    }

    private func cancelLink(_ record: SubscriptionRecord) -> URL? {
        guard let url = URL(string: record.cancelURL), ["http", "https"].contains(url.scheme) else { return nil }
        return url
    }

    private func stop(_ record: SubscriptionRecord) {
        record.setStatus(.cancelled)
        state.save(context)
    }

    private func sum(_ charges: [Charge]) -> [String: Decimal] {
        charges.reduce(into: [:]) { $0[$1.money.currency, default: 0] += $1.money.amount }
    }

    private func monthCharges(_ subs: [SubscriptionInfo]) -> [Charge] {
        guard let month = appCalendar.dateInterval(of: .month, for: state.today),
              let last = appCalendar.date(byAdding: .day, value: -1, to: month.end) else { return [] }
        return SubscriptionCore.charges(for: subs, from: month.start, through: last, calendar: appCalendar)
    }

    /// Explains a converted total, or why one could not be converted.
    private func rateNote(_ subs: [SubscriptionInfo]) -> String? {
        let foreign = subs.map { effectiveMoney($0) }.filter { $0.currency != state.currency }
        if foreign.isEmpty { return nil }
        if foreign.contains(where: { state.approximately($0) == nil }) {
            return state.t("Sebagian kurs belum tersedia, jadi belum dijumlahkan.",
                           "Some rates are unavailable, so those are not added up.")
        }
        return state.t("Total dalam \(state.currency) memakai kurs \(state.rates.rates?.date ?? ""); perkiraan.",
                       "Totals in \(state.currency) use rates from \(state.rates.rates?.date ?? ""); approximate.")
    }
}
