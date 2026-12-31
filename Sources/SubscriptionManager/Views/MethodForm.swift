import SwiftUI
import SwiftData
import SubscriptionCore

/// Adds or edits a payment method, laid out like the subscription form.
struct MethodForm: View {
    let record: PaymentMethodRecord?

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MethodDraft
    @State private var failure: String?

    init(record: PaymentMethodRecord?) {
        self.record = record
        let currency = UserDefaults.standard.string(forKey: "currency") ?? "IDR"
        _draft = State(initialValue: record.map { MethodDraft($0, currency: currency) } ?? MethodDraft(currency: currency))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section {
                    TextField(state.t("Nama", "Name"), text: $draft.name, prompt: Text("BCA Debit"))
                        .onSubmit(save)
                    Picker(state.t("Jenis", "Type"), selection: $draft.kind) {
                        ForEach(MethodKind.allCases, id: \.self) { Text($0.label(state.language)).tag($0) }
                    }
                    if draft.kind.isCard {
                        Picker(state.t("Jaringan", "Network"), selection: $draft.network) {
                            Text(state.t("Tidak diisi", "Not set")).tag(CardNetwork?.none)
                            ForEach(CardNetwork.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                        }
                    }
                } footer: {
                    Text(state.t("Cukup nama panggilan. Jangan isi nomor kartu.", "A nickname is enough. Never enter a card number."))
                }
                Section {
                    TextField(state.t("Saldo", "Balance") + " (\(draft.currency))", text: $draft.balanceText,
                              prompt: Text(state.t("opsional", "optional")))
                        .onChange(of: draft.balanceText) { _, new in
                            // A negative balance is shown after ticking more than it held; typing starts from zero up.
                            guard !new.hasPrefix("-") else { return }
                            let formatted = formatPriceInput(new, currency: draft.currency)
                            if formatted != new { draft.balanceText = formatted }
                        }
                } footer: {
                    Text(state.t("Kalau diisi, app memperingatkan saat saldo tidak cukup.",
                                 "If set, the app warns when it will not cover the charges."))
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 480, height: 440)
        .saveFailureAlert($failure, state)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(state.t("Simpan", "Save"), action: save).disabled(!draft.isValid)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            MethodLogo(name: draft.trimmedName, kind: draft.kind, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(record == nil ? state.t("Metode pembayaran baru", "New payment method")
                                   : state.t("Ubah metode pembayaran", "Edit payment method"))
                    .font(.title2.weight(.semibold))
                Text(draft.isValid ? "\(draft.trimmedName) · \(draft.kind.label(state.language))" : state.t("Isi nama", "Enter a name"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
    }

    private func save() {
        guard draft.isValid else { return }
        let method = record ?? PaymentMethodRecord(name: draft.trimmedName, kind: draft.kind)
        if record == nil { context.insert(method) }
        draft.apply(to: method)
        if state.save(context) { return dismiss() }
        // Stay open with what was typed, and undo the half-made record so a retry does not double it.
        context.rollback()
        failure = state.errorMessage
        state.errorMessage = nil
    }
}
