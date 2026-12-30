import SwiftUI
import SwiftData
import SubscriptionCore

struct PaymentMethodsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @State private var name = ""
    @State private var kind = MethodKind.debit
    @State private var deleting: PaymentMethodRecord?

    var body: some View {
        List {
            HStack {
                TextField("Nama metode (tanpa nomor kartu)", text: $name).onSubmit(add)
                kindPicker($kind)
                Button("Tambah", action: add).disabled(trimmed.isEmpty)
            }
            ForEach(methods) { method in
                @Bindable var method = method
                HStack {
                    TextField("Nama", text: $method.name)
                        .onChange(of: method.name) { state.save(context) }
                    kindPicker($method.kind)
                        .onChange(of: method.kindRaw) { state.save(context) }
                    Text("\(method.subscriptions.count) langganan").foregroundStyle(.secondary)
                    Button("Hapus", systemImage: "trash", role: .destructive) { deleting = method }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
        }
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
        } message: {
            Text("Langganan yang memakainya tetap ada sebagai \"Tanpa metode\".")
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    private func add() {
        guard !trimmed.isEmpty else { return }
        context.insert(PaymentMethodRecord(name: trimmed, kind: kind))
        state.save(context)
        name = ""
    }

    private func kindPicker(_ selection: Binding<MethodKind>) -> some View {
        Picker("Jenis", selection: selection) {
            Text("Debit").tag(MethodKind.debit)
            Text("Kredit").tag(MethodKind.credit)
            Text("E-wallet").tag(MethodKind.ewallet)
            Text("Lainnya").tag(MethodKind.other)
        }
        .labelsHidden()
        .frame(width: 110)
    }
}
