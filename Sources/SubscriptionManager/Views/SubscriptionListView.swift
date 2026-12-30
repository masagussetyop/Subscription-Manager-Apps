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
    @State private var deleting: SubscriptionRecord?

    var body: some View {
        List(visible) { record in
            let info = record.info
            HStack {
                VStack(alignment: .leading) {
                    Text(info.name).font(.headline)
                    Text([info.method?.name ?? state.t("Tanpa metode", "No method"), info.status.label(state.language), info.category]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(formatMoney(effectiveMoney(info)))
                    Text(next(info).map { shortDate($0, state.language) } ?? "-").font(.caption).foregroundStyle(.secondary)
                }
                Button(state.t("Ubah", "Edit"), systemImage: "pencil") { editing = record }
                Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = record }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView(state.t("Belum ada langganan", "No subscriptions yet"), systemImage: "creditcard",
                                       description: Text(state.t("Tekan + untuk menambah, atau impor CSV di Pengaturan.", "Press + to add one, or import a CSV in Settings.")))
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
            Button(state.t("Tambah", "Add"), systemImage: "plus") { state.addingNew = true }
        }
        .sheet(item: $editing) { SubscriptionForm(record: $0) }
        .confirmationDialog(state.t("Hapus", "Delete") + " \(deleting?.name ?? "")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(state.t("Hapus", "Delete"), role: .destructive) {
                if let deleting {
                    context.delete(deleting)
                    state.save(context)
                }
                deleting = nil
            }
            Button(state.t("Batal", "Cancel"), role: .cancel) { deleting = nil }
        }
    }

    private func label(_ order: Order) -> String {
        switch order {
        case .next: state.t("Tagihan berikutnya", "Next charge")
        case .name: state.t("Nama", "Name")
        case .price: state.t("Harga", "Price")
        }
    }

    private func next(_ info: SubscriptionInfo) -> Date? {
        nextChargeDate(for: info, onOrAfter: state.today, calendar: appCalendar)
    }

    private var visible: [SubscriptionRecord] {
        records
            .filter { filter == nil || $0.statusRaw == filter?.rawValue }
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .sorted { a, b in
                switch order {
                case .name: a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
                case .price: effectiveMoney(a.info).amount > effectiveMoney(b.info).amount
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
