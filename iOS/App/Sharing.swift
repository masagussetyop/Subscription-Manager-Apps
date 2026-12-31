import SwiftData
import SwiftUI
import SubscriptionCore

/// The "shared account" part of the form: who splits the bill and how much each pays.
struct SharingSection: View {
    @Binding var draft: SubscriptionDraft
    @Environment(AppState.self) private var state

    var body: some View {
        Section {
            Toggle(state.t("Akun ini patungan", "This account is shared"), isOn: $draft.shared)
                .onChange(of: draft.shared) { if draft.shared && draft.members.isEmpty { draft.members = [MemberDraft()] } }
            if draft.shared {
                Picker(state.t("Peranmu", "Your role"), selection: $draft.role) {
                    Text(state.t("Aku yang bayar tagihan", "I pay the bill")).tag(SharedRole.owner)
                    Text(state.t("Aku ikut patungan", "I chip in")).tag(SharedRole.contributor)
                }
                if draft.role == .contributor {
                    TextField(state.t("Bayar ke (nama yang berlangganan)", "Pay to (who subscribes)"), text: $draft.ownerName)
                } else {
                    ForEach($draft.members) { $member in
                        HStack {
                            TextField(state.t("Nama orang", "Person"), text: $member.name)
                            MoneyField(title: evenShare, text: $member.amountText, currency: billed)
                                .frame(width: 130)
                        }
                        .swipeActions {
                            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) {
                                draft.members.removeAll { $0.id == member.id }
                            }
                        }
                    }
                    Button(state.t("Tambah orang", "Add person"), systemImage: "plus") { draft.members.append(MemberDraft()) }
                    Button(state.t("Bagi rata", "Split evenly"), systemImage: "equal.circle") {
                        for index in draft.members.indices { draft.members[index].amountText = "" }
                    }
                    if let info = draft.build() {
                        LabeledContent(state.t("Bagianmu", "Your share"), value: formatMoney(myShare(info)))
                    }
                }
            }
        } header: {
            Text(state.t("Patungan", "Shared account"))
        } footer: {
            if draft.shared {
                Text(draft.role == .contributor
                     ? state.t("Isi harga dengan bagianmu saja. Centang dibayar artinya sudah kamu transfer.",
                               "Enter only your share as the price. Ticking it paid means you have sent it.")
                     : state.t("Kosongkan jumlah untuk bagi rata. Total bagian orang lain tidak boleh lebih dari harga. Geser ke kiri untuk menghapus orang.",
                               "Leave an amount empty for an even share. Other shares cannot exceed the price. Swipe left to remove a person."))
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

/// Every billing period per person, ticked when they have paid me.
struct SharedSheet: View {
    let record: SubscriptionRecord
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let info = record.info
        NavigationStack {
            List {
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
                        }
                    }
                }
            }
            .navigationTitle(info.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(state.t("Selesai", "Done")) { dismiss() } }
            }
        }
    }
}
