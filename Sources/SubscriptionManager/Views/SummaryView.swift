import SwiftUI
import SwiftData
import SubscriptionCore

struct SummaryView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]

    var body: some View {
        let subs = records.map(\.info)
        let needs = needsByMethod(upcomingCharges(subs, today: state.today, days: 7))
        Form {
            Section("Total") {
                LabeledContent(state.t("Per bulan", "Per month"), value: total(monthlyTotals(subs)))
                LabeledContent(state.t("Per tahun", "Per year"), value: total(yearlyTotals(subs)))
            }
            Section(state.t("Perlu disiapkan (7 hari)", "To set aside (7 days)")) {
                if needs.isEmpty {
                    Text(state.t("Tidak ada tagihan 7 hari ke depan", "Nothing due in the next 7 days")).foregroundStyle(.secondary)
                }
                ForEach(needs, id: \.method?.id) { need in
                    LabeledContent {
                        Text(formatTotals(need.totals)).bold()
                    } label: {
                        Text(need.method?.name ?? state.t("Tanpa metode", "No method"))
                        Text(state.t("sebelum", "before") + " \(shortDate(need.firstDate, state.language)): \(need.names.joined(separator: ", "))")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func total(_ totals: [String: Decimal]) -> String {
        totals.isEmpty ? "Rp0" : formatTotals(totals)
    }
}
