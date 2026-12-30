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
                LabeledContent("Per bulan", value: total(monthlyTotals(subs)))
                LabeledContent("Per tahun", value: total(yearlyTotals(subs)))
            }
            Section("Perlu disiapkan (7 hari)") {
                if needs.isEmpty {
                    Text("Tidak ada tagihan 7 hari ke depan").foregroundStyle(.secondary)
                }
                ForEach(needs, id: \.method?.id) { need in
                    LabeledContent {
                        Text(formatTotals(need.totals)).bold()
                    } label: {
                        Text(need.method?.name ?? "Tanpa metode")
                        Text("sebelum \(shortDate(need.firstDate)): \(need.names.joined(separator: ", "))")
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
