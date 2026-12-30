import SwiftUI
import SwiftData
import SubscriptionCore

struct SummaryView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]

    var body: some View {
        let subs = records.map(\.info)
        let week = upcomingCharges(subs, today: state.today, days: 7)
        let needs = needsByMethod(week)
        var due: [String: Decimal] = [:]
        for charge in week { due[charge.money.currency, default: 0] += charge.money.amount }
        let upcoming = Array(upcomingCharges(subs, today: state.today, days: 400).prefix(5))

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    metric(state.t("Disiapkan 7 hari", "Due in 7 days"), state.total(due), "calendar.badge.clock")
                    metric(state.t("Per bulan", "Per month"), state.total(monthlyTotals(subs)), "calendar")
                    metric(state.t("Per tahun", "Per year"), state.total(yearlyTotals(subs)), "chart.line.uptrend.xyaxis")
                }
                .fixedSize(horizontal: false, vertical: true)

                if let note = rateNote(subs) {
                    Text(note).font(.caption).foregroundStyle(.secondary).padding(.top, -16)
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
                            Image(systemName: need.method?.kind.icon ?? "questionmark.circle")
                                .font(.title2).foregroundStyle(.tint).frame(width: 32)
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
                                    Text(charge.sub.name)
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
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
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
