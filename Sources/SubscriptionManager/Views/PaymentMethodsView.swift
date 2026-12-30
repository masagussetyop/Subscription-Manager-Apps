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
        Form {
            Section {
                TextField(state.t("Nama", "Name"), text: $name, prompt: Text("BCA Debit")).onSubmit(add)
                kindPicker($kind)
                HStack {
                    Spacer()
                    Button(state.t("Tambah metode", "Add method"), action: add)
                        .buttonStyle(.borderedProminent)
                        .disabled(trimmed.isEmpty)
                }
            } header: {
                Text(state.t("Metode baru", "New method"))
            } footer: {
                Text(state.t("Cukup nama panggilan. Jangan isi nomor kartu.", "A nickname is enough. Never enter a card number."))
                    .foregroundStyle(.secondary)
            }
            if !methods.isEmpty {
                Section(state.t("Tersimpan", "Saved")) {
                    ForEach(methods) { method in
                        @Bindable var method = method
                        HStack(spacing: 12) {
                            Image(systemName: method.kind.icon).foregroundStyle(.tint).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                TextField(state.t("Nama", "Name"), text: $method.name)
                                    .labelsHidden()
                                    .textFieldStyle(.plain)
                                    .multilineTextAlignment(.leading)
                                    .onChange(of: method.name) { state.save(context) }
                                Text("\(method.subscriptions.count) " + state.t("langganan", "subscriptions"))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            kindPicker($method.kind)
                                .labelsHidden()
                                .fixedSize()
                                .onChange(of: method.kindRaw) { state.save(context) }
                            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = method }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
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
    }
}
