import SwiftUI
import SwiftData
import SubscriptionCore

struct MenuBarView: View {
    @Environment(AppState.self) private var state
    @Environment(\.openWindow) private var openWindow
    @Query private var records: [SubscriptionRecord]

    var body: some View {
        let subs = records.map(\.info)
        let today = state.today
        let needs = needsByMethod(upcomingCharges(subs, today: today, days: 7))
        let upcoming = upcomingCharges(subs, today: today, days: 400).prefix(5)
        VStack(alignment: .leading, spacing: 6) {
            Text(state.t("Perlu disiapkan (7 hari)", "To set aside (7 days)")).font(.headline)
            if needs.isEmpty {
                Text(state.t("Tidak ada tagihan 7 hari ke depan", "Nothing due in the next 7 days")).foregroundStyle(.secondary)
            }
            ForEach(needs, id: \.method?.id) { need in
                row(need.method?.name ?? state.t("Tanpa metode", "No method"), formatTotals(need.totals))
            }
            if !upcoming.isEmpty {
                Divider()
                Text(state.t("Berikutnya", "Upcoming")).font(.headline)
                ForEach(upcoming, id: \.self) { charge in
                    row("\(shortDate(charge.date, state.language))  \(charge.sub.name)", formatMoney(charge.money))
                }
            }
            Divider()
            HStack {
                Button(state.t("+ Tambah", "+ Add")) {
                    state.section = .subscriptions
                    state.addingNew = true
                    open()
                }
                Button(state.t("Buka app", "Open app"), action: open)
                Spacer()
                Button(state.t("Keluar", "Quit")) { NSApp.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 320)
        .onAppear { state.today = Date() }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).lineLimit(1)
            Spacer()
            Text(value).monospacedDigit()
        }
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
