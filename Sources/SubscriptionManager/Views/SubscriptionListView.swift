import SwiftUI
import SwiftData
import SubscriptionCore

struct SubscriptionListView: View {
    enum Order: String, CaseIterable { case next = "Tagihan berikutnya", name = "Nama", price = "Harga" }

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
                    Text([info.method?.name ?? "Tanpa metode", info.status.label, info.category]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(formatMoney(effectiveMoney(info)))
                    Text(next(info).map(shortDate) ?? "-").font(.caption).foregroundStyle(.secondary)
                }
                Button("Ubah", systemImage: "pencil") { editing = record }
                Button("Hapus", systemImage: "trash", role: .destructive) { deleting = record }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView("Belum ada langganan", systemImage: "creditcard",
                                       description: Text("Tekan + untuk menambah, atau impor CSV di Pengaturan."))
            }
        }
        .searchable(text: $search, prompt: "Cari")
        .toolbar {
            Picker("Status", selection: $filter) {
                Text("Semua status").tag(SubStatus?.none)
                ForEach(SubStatus.allCases, id: \.self) { Text($0.label).tag(SubStatus?.some($0)) }
            }
            Picker("Urutkan", selection: $order) {
                ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Button("Tambah", systemImage: "plus") { state.addingNew = true }
        }
        .sheet(item: $editing) { SubscriptionForm(record: $0) }
        .confirmationDialog("Hapus \(deleting?.name ?? "")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Hapus", role: .destructive) {
                if let deleting {
                    context.delete(deleting)
                    state.save(context)
                }
                deleting = nil
            }
            Button("Batal", role: .cancel) { deleting = nil }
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
    var label: String {
        switch self {
        case .active: "Aktif"
        case .trial: "Trial"
        case .paused: "Jeda"
        case .cancelled: "Berhenti"
        }
    }
}
