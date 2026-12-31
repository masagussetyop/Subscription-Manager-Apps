import PhotosUI
import SwiftData
import SwiftUI
import SubscriptionCore

struct SubscriptionSheet: View {
    let record: SubscriptionRecord?

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var subscriptions: [SubscriptionRecord]
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @State private var draft: SubscriptionDraft
    @State private var methodID: UUID?
    @State private var newMethod = ""
    @State private var typingCategory = false
    @State private var failure: String?
    @State private var keepOldPrice = true
    @State private var restoreSkipped = false
    @State private var logoFailure: String?
    @State private var photo: PhotosPickerItem?
    @State private var service: String

    private static let other = "*other"

    init(record: SubscriptionRecord?, date: Date? = nil) {
        self.record = record
        var fresh = SubscriptionDraft()
        fresh.currency = UserDefaults.standard.string(forKey: "currency") ?? "IDR"
        if let date {
            fresh.anchor = date
            fresh.trialEnd = date
        }
        _draft = State(initialValue: record.map { SubscriptionDraft($0.info) } ?? fresh)
        _methodID = State(initialValue: record?.method?.id)
        let name = record?.name ?? ""
        _service = State(initialValue: name.isEmpty ? "" : serviceNames.contains(name) ? name : Self.other)
    }

    var body: some View {
        NavigationStack {
            Form {
                serviceSection
                billingSection
                SharingSection(draft: $draft)
                optionalSection
            }
            .scrollDismissesKeyboard(.interactively)
            .environment(\.calendar, appCalendar)
            .navigationTitle(record == nil ? state.t("Langganan baru", "New subscription") : state.t("Ubah langganan", "Edit subscription"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(state.t("Simpan", "Save"), action: save).disabled(draft.build() == nil)
                }
            }
            .saveFailureAlert($failure, state)
            .alert(state.t("Logo tidak bisa dipakai", "Could not use that logo"), isPresented: Binding(
                get: { logoFailure != nil }, set: { if !$0 { logoFailure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(logoFailure ?? "")
            }
            .onChange(of: photo) { usePhoto() }
        }
        // A stray swipe must not throw away what was typed.
        .interactiveDismissDisabled()
    }

    private var serviceSection: some View {
        Section {
            Picker(state.t("Layanan", "Service"), selection: $service) {
                Text(state.t("Pilih…", "Choose…")).tag("")
                Text(state.t("Lainnya…", "Other…")).tag(Self.other)
                ForEach(serviceNames, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.navigationLink)
            .onChange(of: service) { draft.name = service == Self.other ? "" : service }
            if service == Self.other {
                TextField(state.t("Nama layanan", "Service name"), text: $draft.name)
            }
            TextField(state.t("Akun / label (opsional)", "Account / label (optional)"), text: $draft.account)
            if let note = duplicateNote {
                Label(note, systemImage: "doc.on.doc").font(.footnote).foregroundStyle(.orange)
            }
            if !logoSlug(draft.name).isEmpty {
                HStack(spacing: 12) {
                    Monogram(name: draft.name)
                        .task(id: draft.name) { state.logos.loadLocal(draft.name) }
                    PhotosPicker(state.t("Ganti logo", "Change logo"), selection: $photo, matching: .images)
                        .buttonStyle(.borderless)
                    Spacer()
                    if state.logos.hasChosen(draft.name) {
                        Button(state.t("Otomatis", "Automatic")) { Task { await state.logos.removeChosen(draft.name) } }
                            .buttonStyle(.borderless)
                    }
                }
            }
            if priceChanged {
                Toggle(isOn: $keepOldPrice) {
                    Text(state.t("Tagihan lama tetap harga lama", "Keep the old price for earlier charges"))
                    Text(state.t("Matikan kalau hanya membetulkan salah ketik.", "Turn off if you are only fixing a typo."))
                }
            }
            Picker(state.t("Mata uang", "Currency"), selection: $draft.currency) {
                ForEach(currencies, id: \.self) { Text($0) }
            }
            .onChange(of: draft.currency) { old, new in
                draft.priceText = convertPriceInput(draft.priceText, from: old, to: new)
            }
            LabeledContent((draft.shared && draft.role == .contributor ? state.t("Bagianmu", "Your share") : state.t("Harga", "Price"))
                           + " (\(draft.currency))") {
                MoneyField(title: "0", text: $draft.priceText, currency: draft.currency)
            }
            if let approx = parseAmount(draft.priceText).flatMap({ state.approximately(Money(amount: $0, currency: draft.currency)) }) {
                LabeledContent(state.t("Kira-kira", "About"), value: approx)
            }
            if draft.currency != "IDR" {
                LabeledContent(state.t("Tagihan asli (Rp)", "Actual charge (Rp)")) {
                    MoneyField(title: state.t("otomatis", "automatic"), text: $draft.estimateText, currency: "IDR")
                }
            }
        }
    }

    private var billingSection: some View {
        Section(state.t("Penagihan", "Billing")) {
            Picker(state.t("Tipe", "Type"), selection: $draft.type) {
                ForEach(PaymentType.allCases, id: \.self) { Text($0.label(state.language)).tag($0) }
            }
            .onChange(of: draft.type) { if draft.type == .oneTime, draft.status == .trial { draft.status = .active } }
            if draft.type != .oneTime {
                Picker(state.t("Siklus", "Cycle"), selection: $draft.cycle) {
                    ForEach(cycles, id: \.self) { Text($0.label(state.language)).tag($0) }
                }
                if draft.type == .fixed {
                    LabeledContent(state.t("Jumlah pembayaran", "Number of payments")) {
                        TextField("12", text: $draft.paymentsText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Toggle(isOn: Binding(get: { draft.status == .trial }, set: { draft.status = $0 ? .trial : .active })) {
                    Text(state.t("Uji coba gratis", "Free trial"))
                    Text(state.t("Tagihan pertama saat trial berakhir.", "The first charge is when the trial ends."))
                }
            }
            if draft.status != .trial {
                Picker(state.t("Status", "Status"), selection: $draft.status) {
                    ForEach(SubStatus.allCases.filter { $0 != .trial }, id: \.self) { Text($0.label(state.language)).tag($0) }
                }
            }
            if draft.status == .trial {
                DatePicker(state.t("Trial berakhir", "Trial ends"), selection: $draft.trialEnd, displayedComponents: .date)
            } else {
                DatePicker(draft.type == .oneTime ? state.t("Tanggal bayar", "Payment date")
                           : draft.type == .fixed ? state.t("Pembayaran pertama", "First payment")
                           : state.t("Tanggal tagih", "Billing date"),
                           selection: $draft.anchor, displayedComponents: .date)
            }
            Picker(state.t("Metode bayar", "Payment method"), selection: $methodID) {
                Text(state.t("Tanpa metode", "No method")).tag(UUID?.none)
                ForEach(methods) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            if methodID == nil {
                TextField(state.t("Atau metode baru, mis. BCA Debit", "Or a new method, e.g. BCA Debit"), text: $newMethod)
            }
        }
    }

    private var optionalSection: some View {
        Section(state.t("Opsional", "Optional")) {
            Picker(state.t("Kategori", "Category"), selection: categoryChoice) {
                Text(automaticCategory).tag("")
                ForEach(categoryKeys, id: \.self) { Text(categoryLabel($0, state.language)).tag($0) }
                Text(state.t("Tulis sendiri…", "Type your own…")).tag(ownCategory)
            }
            if categoryChoice.wrappedValue == ownCategory {
                TextField(state.t("Nama kategori", "Category name"), text: $draft.category)
            }
            TextField(state.t("Link untuk berhenti", "Cancellation link"), text: $draft.cancelURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if let skipped = record?.skippedDays.count, skipped > 0 {
                Toggle(state.t("Kembalikan \(skipped) tagihan yang dilewati", "Bring back \(skipped) skipped charges"), isOn: $restoreSkipped)
            }
            TextField(state.t("Catatan", "Notes"), text: $draft.notes, axis: .vertical)
        }
    }

    private func usePhoto() {
        guard let item = photo else { return }
        photo = nil
        let name = draft.name
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw LogoStore.NotAnImage() }
                try state.logos.choose(data, for: name)
            } catch {
                logoFailure = error.localizedDescription
            }
        }
    }

    private var priceChanged: Bool {
        guard let record, let info = draft.build() else { return false }
        return effectiveMoney(info) != effectiveMoney(record.info)
    }

    /// Said while adding or editing, so a second account is noticed and labelled.
    private var duplicateNote: String? {
        let others = sameService(as: draft.name, in: subscriptions.map(\.info), excluding: record?.info.id)
        guard !others.isEmpty else { return nil }
        let cost = state.total(monthlyTotals(others))
        return state.t("Sudah ada \(others.count) \(draft.name) lain (\(cost) per bulan). Isi label supaya bisa dibedakan.",
                       "You already have \(others.count) other \(draft.name) (\(cost) a month). Add a label to tell them apart.")
    }

    private var ownCategory: String { "own" }

    private var categoryChoice: Binding<String> {
        Binding(get: {
            let key = categoryKey(draft.category)
            if typingCategory { return ownCategory }
            return key.isEmpty || categoryKeys.contains(key) ? key : ownCategory
        }, set: { choice in
            typingCategory = choice == ownCategory
            draft.category = choice == ownCategory ? "" : choice
        })
    }

    private var automaticCategory: String {
        let guess = effectiveCategory(SubscriptionInfo(name: draft.name, price: 0, anchor: draft.anchor))
        return state.t("Otomatis", "Automatic") + (guess.isEmpty ? "" : " (\(categoryLabel(guess, state.language)))")
    }

    private var currencies: [String] {
        commonCurrencies.contains(draft.currency) ? commonCurrencies : commonCurrencies + [draft.currency]
    }

    private var cycles: [BillingCycle] {
        let common: [BillingCycle] = [.weekly, .months(1), .months(2), .months(3), .months(6), .yearly]
        return common.contains(draft.cycle) ? common : common + [draft.cycle]
    }

    private func save() {
        guard let info = draft.build() else { return }
        var method = methods.first { $0.id == methodID }
        let typed = newMethod.trimmingCharacters(in: .whitespaces)
        if method == nil, !typed.isEmpty {
            method = methods.first { $0.name.localizedCaseInsensitiveCompare(typed) == .orderedSame }
            if method == nil {
                let created = PaymentMethodRecord(name: typed, kind: .other)
                context.insert(created)
                method = created
            }
        }
        let target = record ?? SubscriptionRecord()
        if record == nil { context.insert(target) }
        if restoreSkipped { target.skippedDays = [] }
        target.apply(info, method: method, keepOldPrice: keepOldPrice)
        if state.save(context) { return dismiss() }
        // Stay open with what was typed, and undo the half-made records so a retry does not double them.
        context.rollback()
        failure = state.errorMessage
        state.errorMessage = nil
    }
}

/// A money amount, plain while typing and grouped afterwards: rewriting the text under the cursor loses keystrokes.
struct MoneyField: View {
    let title: String
    @Binding var text: String
    let currency: String
    @FocusState private var typing: Bool

    var body: some View {
        TextField(title, text: $text)
            // The number pad's separator follows the phone's region, not the currency, so other currencies get both.
            .keyboardType(currency == "IDR" ? .numberPad : .numbersAndPunctuation)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($typing)
            .onChange(of: typing) {
                // A negative balance is shown after ticking more than it held; it is left as it is.
                guard !text.hasPrefix("-") else { return }
                text = typing ? text.filter { $0 != grouping } : formatPriceInput(text, currency: currency)
            }
    }

    private var grouping: Character { ["IDR", "EUR"].contains(currency) ? "." : "," }
}
