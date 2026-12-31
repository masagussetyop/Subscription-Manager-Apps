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
        let week = upcomingCharges(subs, today: today, days: 7).filter { !$0.isPaid(calendar: appCalendar) }
        let needs = needsByMethod(week)
        var due: [String: Decimal] = [:]
        for charge in week { due[charge.money.currency, default: 0] += charge.money.amount }
        let upcoming = upcomingCharges(subs, today: today, days: 400).filter { !$0.isPaid(calendar: appCalendar) }.prefix(5)

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.t("Perlu disiapkan (7 hari)", "To set aside (7 days)"))
                    .font(.subheadline).foregroundStyle(.secondary)
                Text(state.total(due))
                    .font(.system(.title, design: .rounded).weight(.semibold))
                    .monospacedDigit()
            }
            ForEach(needs, id: \.method?.id) { need in
                HStack(spacing: 8) {
                    Image(systemName: need.method?.kind.icon ?? "questionmark.circle").foregroundStyle(.tint).frame(width: 20)
                    Text(need.method?.name ?? state.t("Tanpa metode", "No method")).lineLimit(1)
                    Spacer()
                    Text(state.total(need.totals)).monospacedDigit()
                }
            }
            ForEach(shortfalls(state.owed(subs), rates: state.rates.rates), id: \.self) { short in
                Label(short.method.name + ": " + state.t("saldo kurang", "short by") + " " + formatMoney(short.missing),
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
            }
            let missed = state.overdue(subs)
            if !missed.isEmpty {
                Divider()
                Text(state.t("Terlewat", "Overdue") + " (\(missed.count))").font(.subheadline).foregroundStyle(.red)
                ForEach(missed.prefix(5), id: \.self) { charge in
                    HStack(spacing: 8) {
                        PaidToggle(charge: charge, records: records)
                        Monogram(name: charge.sub.name, size: 22)
                        Text(charge.sub.title).lineLimit(1)
                        Text(shortDate(charge.date, state.language)).font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        SkipButton(charge: charge, records: records)
                        Text(formatMoney(charge.money)).monospacedDigit()
                    }
                }
            }
            UndoBar()
            if !upcoming.isEmpty {
                Divider()
                Text(state.t("Berikutnya", "Upcoming")).font(.subheadline).foregroundStyle(.secondary)
                ForEach(upcoming, id: \.self) { charge in
                    HStack(spacing: 8) {
                        PaidToggle(charge: charge, records: records)
                        Monogram(name: charge.sub.name, size: 22)
                        Text(charge.sub.title).lineLimit(1)
                        Text(relativeDue(charge.date, today: today, state.language))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(formatMoney(charge.money)).monospacedDigit()
                    }
                }
            }
            Divider()
            HStack {
                Button(state.t("Tambah", "Add"), systemImage: "plus") {
                    state.section = .subscriptions
                    state.addingNew = true
                    open()
                }
                Button(state.t("Buka app", "Open app"), action: open)
                Spacer()
                Button(state.t("Keluar", "Quit")) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { state.today = Date() }
    }

    private func open() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
