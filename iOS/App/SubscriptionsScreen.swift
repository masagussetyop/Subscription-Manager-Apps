import SwiftData
import SwiftUI
import SubscriptionCore

struct SubscriptionsScreen: View {
    enum Order: CaseIterable { case next, name, price }

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var records: [SubscriptionRecord]
    @State private var search = ""
    @State private var order = Order.next
    @State private var filter: SubStatus?
    @State private var editing: SubscriptionRecord?
    @State private var sharing: SubscriptionRecord?
    @State private var editMode = EditMode.inactive
    @State private var selected: Set<UUID> = []

    var body: some View {
        let shown = visible
        List(selection: $selected) {
            group(state.t("Patungan", "Shared"), shown.filter { !$0.info.members.isEmpty || !$0.info.owner.isEmpty })
            group(state.t("Pribadi", "Personal"), shown.filter { $0.info.members.isEmpty && $0.info.owner.isEmpty })
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView {
                    Label(state.t("Belum ada langganan", "No subscriptions yet"), systemImage: "creditcard")
                } actions: {
                    Button(state.t("Tambah langganan", "Add subscription")) { state.addingNew = true }
                        .buttonStyle(.borderedProminent)
                }
            } else if shown.isEmpty {
                ContentUnavailableView(state.t("Tidak ada yang cocok", "Nothing matches"), systemImage: "magnifyingglass",
                                       description: Text(state.t("Ubah pencarian atau filter status.", "Change the search or status filter.")))
            }
        }
        .searchable(text: $search, prompt: state.t("Cari", "Search"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if !records.isEmpty { EditButton() }
            }
            if editMode.isEditing {
                ToolbarItem(placement: .topBarLeading) {
                    // Only rows still shown: a filtered-out one must not be deleted unseen.
                    let chosen = shown.filter { selected.contains($0.id) }
                    Button(state.t("Hapus", "Delete") + " \(chosen.count)", role: .destructive) {
                        state.delete(subscriptions: chosen, context)
                        selected = []
                        editMode = .inactive
                    }
                    .disabled(chosen.isEmpty)
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu(state.t("Saring dan urutkan", "Filter and sort"), systemImage: "line.3.horizontal.decrease") {
                    Picker(state.t("Status", "Status"), selection: $filter) {
                        Text(state.t("Semua status", "All statuses")).tag(SubStatus?.none)
                        ForEach(SubStatus.allCases, id: \.self) { Text($0.label(state.language)).tag(SubStatus?.some($0)) }
                    }
                    Picker(state.t("Urutkan", "Sort by"), selection: $order) {
                        ForEach(Order.allCases, id: \.self) { Text(label($0)).tag($0) }
                    }
                }
                Button(state.t("Tambah", "Add"), systemImage: "plus") { state.addingNew = true }
            }
        }
        .environment(\.editMode, $editMode)
        .onChange(of: editMode.isEditing) { selected = [] }
        .sheet(item: $editing) { SubscriptionSheet(record: $0) }
        .sheet(item: $sharing) { SharedSheet(record: $0) }
    }

    @ViewBuilder private func group(_ title: String, _ list: [SubscriptionRecord]) -> some View {
        if !list.isEmpty {
            Section {
                ForEach(list) { record in
                    Group {
                        // A button would take the tap that should select the row.
                        if editMode.isEditing {
                            row(record)
                        } else {
                            Button { editing = record } label: { row(record) }
                        }
                    }
                        .foregroundStyle(.primary)
                        // Deleting can be undone, and is kept 30 days.
                        .swipeActions {
                            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) {
                                state.delete(subscriptions: [record], context)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            if !record.info.members.isEmpty {
                                Button(state.t("Patungan", "Shares"), systemImage: "person.2") { sharing = record }
                                    .tint(.indigo)
                            }
                        }
                }
            } header: {
                HStack {
                    Text("\(title) · \(list.count)")
                    Spacer()
                    Text(state.total(monthlyTotals(list.map(\.info))) + state.t(" per bulan", " a month"))
                        .monospacedDigit()
                }
            }
        }
    }

    private func row(_ record: SubscriptionRecord) -> some View {
        let info = record.info
        let date = next(info)
        // Nothing left to pay: a one-time that has passed, or the last installment.
        let done = info.status == .active && info.type != .recurring && date == nil
        return HStack(spacing: 12) {
            Monogram(name: info.name)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(info.title).fontWeight(.medium)
                    if info.status != .active || done {
                        Text(done ? state.t("Selesai", "Done") : info.status.label(state.language))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text([info.method?.name ?? state.t("Tanpa metode", "No method"), schedule(info)].joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
                if !info.owner.isEmpty {
                    Text(state.t("Bayar ke \(info.owner)", "Pay \(info.owner)")).font(.footnote).foregroundStyle(.tint)
                } else if !info.members.isEmpty {
                    Text(state.t("\(info.members.count + 1) orang · bagianmu ", "\(info.members.count + 1) people · you pay ")
                         + formatMoney(myShare(info)))
                        .font(.footnote).foregroundStyle(.tint)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Amount(money: effectiveMoney(info))
                Text(date.map { relativeDue($0, today: state.today, state.language) } ?? "—")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .opacity(info.status == .paused || info.status == .cancelled ? 0.55 : 1)
        .contentShape(Rectangle())
    }

    private func label(_ order: Order) -> String {
        switch order {
        case .next: state.t("Tagihan berikutnya", "Next charge")
        case .name: state.t("Nama", "Name")
        case .price: state.t("Harga", "Price")
        }
    }

    private func schedule(_ info: SubscriptionInfo) -> String {
        switch info.type {
        case .recurring: info.cycle.label(state.language)
        case .oneTime: info.type.label(state.language)
        case .fixed: info.cycle.label(state.language) + " \(paymentNumber(info, today: state.today, calendar: appCalendar))/\(info.paymentCount)"
        }
    }

    private func next(_ info: SubscriptionInfo) -> Date? {
        nextChargeDate(for: info, onOrAfter: state.today, calendar: appCalendar)
    }

    private func comparable(_ record: SubscriptionRecord) -> Decimal {
        let money = effectiveMoney(record.info)
        return convert(money, to: state.currency, rates: state.rates.rates)?.amount ?? money.amount
    }

    private var visible: [SubscriptionRecord] {
        records
            .filter { filter == nil || $0.statusRaw == filter?.rawValue }
            .filter { search.isEmpty || $0.info.title.localizedCaseInsensitiveContains(search) }
            .sorted { a, b in
                switch order {
                case .name: a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
                case .price: comparable(a) > comparable(b)
                case .next: (next(a.info) ?? .distantFuture, a.name) < (next(b.info) ?? .distantFuture, b.name)
                }
            }
    }
}
