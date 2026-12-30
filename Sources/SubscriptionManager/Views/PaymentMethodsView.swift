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
                TextField(state.t("Nama metode (tanpa nomor kartu)", "Method name (no card number)"), text: $name).onSubmit(add)
                kindPicker($kind)
                Button(state.t("Tambah", "Add"), action: add).disabled(trimmed.isEmpty)
            }
            ForEach(methods) { method in
                @Bindable var method = method
                HStack {
                    TextField(state.t("Nama", "Name"), text: $method.name)
                        .onChange(of: method.name) { state.save(context) }
                    kindPicker($method.kind)
                        .onChange(of: method.kindRaw) { state.save(context) }
                    Text("\(method.subscriptions.count) " + state.t("langganan", "subscriptions")).foregroundStyle(.secondary)
                    Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = method }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
        }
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
        } message: {
            Text(state.t("Langganan yang memakainya tetap ada sebagai \"Tanpa metode\".",
                         "Subscriptions using it are kept as \"No method\"."))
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
        Picker(state.t("Jenis", "Type"), selection: selection) {
            Text("Debit").tag(MethodKind.debit)
            Text(state.t("Kredit", "Credit")).tag(MethodKind.credit)
            Text("E-wallet").tag(MethodKind.ewallet)
            Text(state.t("Lainnya", "Other")).tag(MethodKind.other)
        }
        .labelsHidden()
        .frame(width: 110)
    }
}
