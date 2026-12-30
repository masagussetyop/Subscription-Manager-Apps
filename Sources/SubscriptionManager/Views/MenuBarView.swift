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
            Text("Perlu disiapkan (7 hari)").font(.headline)
            if needs.isEmpty {
                Text("Tidak ada tagihan 7 hari ke depan").foregroundStyle(.secondary)
            }
            ForEach(needs, id: \.method?.id) { need in
                row(need.method?.name ?? "Tanpa metode", formatTotals(need.totals))
            }
            if !upcoming.isEmpty {
                Divider()
                Text("Berikutnya").font(.headline)
                ForEach(upcoming, id: \.self) { charge in
                    row("\(shortDate(charge.date))  \(charge.sub.name)", formatMoney(charge.money))
                }
            }
            Divider()
            HStack {
                Button("+ Tambah") {
                    state.section = .subscriptions
                    state.addingNew = true
                    open()
                }
                Button("Buka app", action: open)
                Spacer()
                Button("Keluar") { NSApp.terminate(nil) }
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
