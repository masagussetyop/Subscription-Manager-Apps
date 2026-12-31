import SwiftUI
import SwiftData
import SubscriptionCore

struct SubscriptionListView: View {
    enum Order: CaseIterable { case next, name, price }

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query private var records: [SubscriptionRecord]
    @State private var search = ""
    @State private var order = Order.next
    @State private var filter: SubStatus?
    @State private var editing: SubscriptionRecord?
    @State private var sharing: SubscriptionRecord?
    @State private var deleting: SubscriptionRecord?
    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var deletingMany = false

    var body: some View {
        // Not a List: on macOS its table gives a newly inserted row the default height until scrolled.
        content
        .safeAreaInset(edge: .top, spacing: 0) {
            if selecting {
                SelectionBar(selected: $selected, shown: visible.map(\.id), delete: { deletingMany = true }, done: stopSelecting)
            }
        }
        .searchable(text: $search, prompt: state.t("Cari", "Search"))
        .toolbar {
            Picker(state.t("Status", "Status"), selection: $filter) {
                Text(state.t("Semua status", "All statuses")).tag(SubStatus?.none)
                ForEach(SubStatus.allCases, id: \.self) { Text($0.label(state.language)).tag(SubStatus?.some($0)) }
            }
            Picker(state.t("Urutkan", "Sort by"), selection: $order) {
                ForEach(Order.allCases, id: \.self) { Text(label($0)).tag($0) }
            }
            Button(state.t("Pilih", "Select"), systemImage: "checklist") {
                if selecting { stopSelecting() } else { selecting = true }
            }
            .disabled(records.isEmpty)
            Button(state.t("Tambah", "Add"), systemImage: "plus") { state.addingNew = true }
        }
        .sheet(item: $editing) { SubscriptionForm(record: $0) }
        .sheet(item: $sharing) { SharedSheet(record: $0) }
        .confirmationDialog(state.t("Hapus", "Delete") + " \(deleting?.info.title ?? "")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(state.t("Hapus", "Delete"), role: .destructive) {
                if let deleting { state.delete(subscriptions: [deleting], context) }
                deleting = nil
            }
            Button(state.t("Batal", "Cancel"), role: .cancel) { deleting = nil }
        }
        .confirmationDialog(state.t("Hapus \(picked.count) langganan?", "Delete \(picked.count) subscriptions?"), isPresented: $deletingMany) {
            Button(state.t("Hapus", "Delete"), role: .destructive) {
                state.delete(subscriptions: picked, context)
                stopSelecting()
            }
            Button(state.t("Batal", "Cancel"), role: .cancel) {}
        } message: {
            Text(picked.map(\.info.title).joined(separator: ", ") + "\n"
                 + state.t("Bisa dipulihkan 30 hari lewat Pengaturan > Baru dihapus.",
                           "Can be restored for 30 days from Settings > Recently deleted."))
        }
    }

    /// Only what is both ticked and on screen.
    private var picked: [SubscriptionRecord] { visible.filter { selected.contains($0.id) } }

    private func stopSelecting() {
        selecting = false
        selected = []
    }

    @ViewBuilder private var content: some View {
        let shown = visible
        if records.isEmpty {
            ContentUnavailableView {
                Label(state.t("Belum ada langganan", "No subscriptions yet"), systemImage: "creditcard")
            } description: {
                Text(state.t("Tambah satu, atau impor CSV di Pengaturan.", "Add one, or import a CSV in Settings."))
            } actions: {
                Button(state.t("Tambah langganan", "Add subscription")) { state.addingNew = true }
                    .buttonStyle(.borderedProminent)
            }
        } else if shown.isEmpty {
            ContentUnavailableView(state.t("Tidak ada yang cocok", "Nothing matches"), systemImage: "magnifyingglass",
                                   description: Text(state.t("Ubah pencarian atau filter status.", "Change the search or status filter.")))
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    group(state.t("Patungan", "Shared"), shown.filter { !$0.info.members.isEmpty || !$0.info.owner.isEmpty })
                    group(state.t("Pribadi", "Personal"), shown.filter { $0.info.members.isEmpty && $0.info.owner.isEmpty })
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// One titled card; the order chosen in the toolbar holds inside it.
    @ViewBuilder private func group(_ title: String, _ list: [SubscriptionRecord]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(title) · \(list.count)").font(.headline)
                    Spacer()
                    Text(state.total(monthlyTotals(list.map(\.info))) + state.t(" per bulan", " a month"))
                        .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
                .accessibilityAddTraits(.isHeader)
                Card {
                    VStack(spacing: 0) {
                        ForEach(list) { record in
                            if record.id != list.first?.id { Divider().padding(.leading, 48) }
                            row(record)
                                .modifier(SelectableRow(id: record.id, selecting: selecting, selected: $selected) { editing = record })
                                .contextMenu { actions(record) }
                        }
                    }
                    .padding(.vertical, -10)
                }
            }
        }
    }

    private func row(_ record: SubscriptionRecord) -> some View {
        let info = record.info
        let date = next(info)
        return HStack(spacing: 12) {
            Monogram(name: info.name, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(info.title).font(.headline)
                    // Nothing left to pay: a one-time that has passed, or the last installment.
                    let done = info.status == .active && info.type != .recurring && date == nil
                    if info.status != .active || done {
                        Text(done ? state.t("Selesai", "Done") : info.status.label(state.language))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text([info.method?.name ?? state.t("Tanpa metode", "No method"), schedule(info), categoryLabel(effectiveCategory(info), state.language)]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                if !info.owner.isEmpty {
                    Text(state.t("Ikut patungan · bayar ke \(info.owner)", "Chipping in · pay \(info.owner)"))
                        .font(.subheadline).foregroundStyle(.tint)
                } else if !info.members.isEmpty {
                    Button(state.t("Patungan \(info.members.count + 1) orang · bagianmu ", "Shared by \(info.members.count + 1) · you pay ")
                           + formatMoney(myShare(info))) { sharing = record }
                        .buttonStyle(.link)
                        .font(.subheadline)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatMoney(effectiveMoney(info))).font(.body.weight(.medium)).monospacedDigit()
                if let approx = state.approximately(effectiveMoney(info)) {
                    Text(approx).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                Text(date.map { relativeDue($0, today: state.today, state.language) } ?? "—")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            // While picking, the whole row is one tick box.
            if !selecting {
                Menu { actions(record) } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel(state.t("Aksi", "Actions"))
            }
        }
        .padding(.vertical, 10)
        .opacity(info.status == .paused || info.status == .cancelled ? 0.55 : 1)
    }

    @ViewBuilder private func actions(_ record: SubscriptionRecord) -> some View {
        Group {
            Button(state.t("Ubah", "Edit"), systemImage: "pencil") { editing = record }
            Divider()
            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = record }
        }
        .labelStyle(.titleAndIcon)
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

extension SubStatus {
    func label(_ language: Language) -> String {
        switch self {
        case .active: language.pick("Aktif", "Active")
        case .trial: "Trial"
        case .paused: language.pick("Jeda", "Paused")
        case .cancelled: language.pick("Berhenti", "Cancelled")
        }
    }
}

extension PaymentType {
    func label(_ language: Language) -> String {
        switch self {
        case .recurring: language.pick("Berulang", "Recurring")
        case .fixed: language.pick("Berjangka", "Fixed")
        case .oneTime: language.pick("Sekali bayar", "One-time")
        }
    }
}
