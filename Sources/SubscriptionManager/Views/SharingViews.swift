import SwiftData
import SwiftUI
import SubscriptionCore

/// The "shared account" part of the form: who splits the bill and how much each pays.
struct SharingSection: View {
    @Binding var draft: SubscriptionDraft
    @Environment(AppState.self) private var state

    var body: some View {
        Section(state.t("Patungan", "Shared account")) {
            Toggle(state.t("Akun ini patungan", "This account is shared"), isOn: $draft.shared)
                .onChange(of: draft.shared) { if draft.shared && draft.members.isEmpty { draft.members = [MemberDraft()] } }
            if draft.shared {
                Picker(state.t("Peranmu", "Your role"), selection: $draft.role) {
                    Text(state.t("Aku yang bayar tagihan", "I pay the bill")).tag(SharedRole.owner)
                    Text(state.t("Aku ikut patungan", "I chip in")).tag(SharedRole.contributor)
                }
                if draft.role == .contributor {
                    TextField(state.t("Bayar ke", "Pay to"), text: $draft.ownerName,
                              prompt: Text(state.t("Nama yang berlangganan", "Who subscribes")))
                    Text(state.t("Isi harga dengan bagianmu saja. Centang dibayar artinya sudah kamu transfer.",
                                 "Enter only your share as the price. Ticking it paid means you have sent it."))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach($draft.members) { $member in
                        HStack {
                            TextField(state.t("Nama", "Name"), text: $member.name, prompt: Text(state.t("Nama orang", "Person")))
                                .labelsHidden()
                            TextField(state.t("Bagian", "Share"), text: $member.amountText, prompt: Text(evenShare))
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 120)
                                .onChange(of: member.amountText) { _, new in
                                    let formatted = formatPriceInput(new, currency: billed)
                                    if formatted != new { member.amountText = formatted }
                                }
                            Button(state.t("Hapus orang", "Remove person"), systemImage: "minus.circle") {
                                draft.members.removeAll { $0.id == member.id }
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    }
                    HStack {
                        Button(state.t("Tambah orang", "Add person"), systemImage: "plus") { draft.members.append(MemberDraft()) }
                        Spacer()
                        Button(state.t("Bagi rata", "Split evenly")) {
                            for index in draft.members.indices { draft.members[index].amountText = "" }
                        }
                    }
                    if let info = draft.build() {
                        LabeledContent(state.t("Bagianmu", "Your share"), value: formatMoney(myShare(info)))
                    } else {
                        Text(state.t("Isi harga. Total bagian orang lain tidak boleh lebih dari harga.",
                                     "Enter the price. Other people's shares cannot exceed it."))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Text(state.t("Kosongkan jumlah untuk bagi rata. Kamu yang bayar tagihannya, mereka bayar ke kamu.",
                                 "Leave an amount empty for an even share. You pay the bill and they pay you."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// Custom amounts are in the currency the card is billed in.
    private var billed: String { draft.build().map { effectiveMoney($0).currency } ?? draft.currency }

    /// What an empty amount field will mean.
    private var evenShare: String {
        var probe = draft
        probe.members = [MemberDraft(name: "?")] + draft.members.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        probe.members[0].amountText = ""
        if draft.members.contains(where: { $0.name.trimmingCharacters(in: .whitespaces).isEmpty && $0.amountText.isEmpty }),
           let info = probe.build(), let share = shares(of: info).first {
            return formatMoney(Money(amount: share.amount, currency: billed))
        }
        if let info = draft.build(), let share = shares(of: info).first(where: { $0.member.amount == nil }) {
            return formatMoney(Money(amount: share.amount, currency: billed))
        }
        return state.t("rata", "even")
    }
}

private func dayDate(_ key: String) -> Date? {
    let parts = key.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return appCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
}

/// "5 Des" for a stored billing day.
func dayText(_ key: String, _ language: Language) -> String {
    dayDate(key).map { shortDate($0, language) } ?? key
}

/// One person who still owes, with a message ready to paste into a chat.
struct DebtRow: View {
    let debt: Debt
    let details: () -> Void
    @Environment(AppState.self) private var state
    @State private var copied = false

    var body: some View {
        HStack(spacing: 12) {
            Monogram(name: debt.member.name, size: 32, circle: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(debt.member.name) · \(debt.sub.title)")
                Text(debt.days.map { dayText($0, state.language) }.joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Text(formatMoney(debt.amount)).monospacedDigit()
            Button(copied ? state.t("Tersalin", "Copied") : state.t("Salin pesan", "Copy message"), action: copy)
            Button(state.t("Rincian…", "Details…"), action: details)
        }
    }

    private func copy() {
        let dates = debt.days.map { dayText($0, state.language) }.joined(separator: ", ")
        let text = state.t("Hai \(debt.member.name), patungan \(debt.sub.name): \(formatMoney(debt.amount)) untuk tagihan \(dates). Makasih!",
                           "Hi \(debt.member.name), your \(debt.sub.name) share: \(formatMoney(debt.amount)) for \(dates). Thanks!")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
    }
}

/// Every billing period per person, ticked when they have paid me.
struct SharedSheet: View {
    let record: SubscriptionRecord
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let info = record.info
        VStack(alignment: .leading, spacing: 0) {
            Text(state.t("Patungan", "Shared") + " · " + info.title).font(.title3.weight(.semibold)).padding(20)
            Form {
                ForEach(shares(of: info), id: \.member.id) { share in
                    Section("\(share.member.name) · \(formatMoney(Money(amount: share.amount, currency: effectiveMoney(info).currency)))") {
                        ForEach(periods(for: info, member: share.member, today: state.today, ahead: 3,
                                        calendar: appCalendar).reversed(), id: \.self) { day in
                            let paidOn = info.memberPaid[paymentKey(share.member.id, day)]
                            Toggle(isOn: Binding(get: { paidOn != nil }, set: {
                                record.setMemberPaid($0, member: share.member.id, day: day)
                                state.save(context)
                            })) {
                                Text(dayText(day, state.language))
                                Text(paidOn.map { state.t("Dibayar ", "Paid ") + dayText($0, state.language) }
                                     ?? (day > dayKey(state.today, calendar: appCalendar)
                                         ? state.t("Belum jatuh tempo", "Not due yet") : state.t("Belum bayar", "Not paid")))
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 440, height: 520)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button(state.t("Selesai", "Done")) { dismiss() } }
        }
    }
}
