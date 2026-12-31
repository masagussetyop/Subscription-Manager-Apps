import UniformTypeIdentifiers
import SwiftUI
import SwiftData
import SubscriptionCore

struct SubscriptionForm: View {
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
        VStack(spacing: 0) {
            header
            form
        }
        .frame(width: 480, height: 560)
        .saveFailureAlert($failure, state)
        .alert(state.t("Logo tidak bisa dipakai", "Could not use that logo"), isPresented: Binding(
            get: { logoFailure != nil }, set: { if !$0 { logoFailure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(logoFailure ?? "")
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(state.t("Simpan", "Save"), action: save).disabled(draft.build() == nil)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            logoButton
            VStack(alignment: .leading, spacing: 2) {
                Text(record == nil ? state.t("Langganan baru", "New subscription") : state.t("Ubah langganan", "Edit subscription"))
                    .font(.title2.weight(.semibold))
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
                if state.logos.hasChosen(draft.name) {
                    Button(state.t("Pakai logo otomatis", "Use the automatic logo")) {
                        Task { await state.logos.removeChosen(draft.name) }
                    }
                    .buttonStyle(.link)
                    .font(.subheadline)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
    }

    /// Click or drop a picture to use your own logo. It applies to every entry with this name, right away.
    private var logoButton: some View {
        let named = !logoSlug(draft.name).isEmpty
        return Button(action: pickLogo) {
            Group {
                // Catalogue names may be looked up; a typed one only uses what is already here.
                if serviceNames.contains(service) || state.logos.image(for: draft.name) != nil {
                    Monogram(name: draft.name, size: 44)
                } else {
                    Image(systemName: "plus.app").font(.system(size: 36)).foregroundStyle(.secondary).frame(width: 44, height: 44)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if named {
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 16))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor)
                        .offset(x: 4, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!named)
        .help(state.t("Ganti logo", "Change logo"))
        .accessibilityLabel(state.t("Ganti logo", "Change logo"))
        .dropDestination(for: URL.self) { urls, _ in
            guard named, let url = urls.first else { return false }
            useLogo(url)
            return true
        }
        .task(id: draft.name) { state.logos.loadLocal(draft.name) }
    }

    private func pickLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        useLogo(url)
    }

    private func useLogo(_ url: URL) {
        do {
            try state.logos.choose(Data(contentsOf: url), for: draft.name)
        } catch {
            logoFailure = error.localizedDescription
        }
    }

    private var summary: String {
        guard let info = draft.build() else { return state.t("Isi layanan dan harga", "Choose a service and a price") }
        return "\(info.name) · \(formatMoney(Money(amount: info.price, currency: info.currency))) · \(info.type == .oneTime ? info.type.label(state.language) : info.cycle.label(state.language))"
    }

    private var priceApproximation: String? {
        parseAmount(draft.priceText).flatMap { state.approximately(Money(amount: $0, currency: draft.currency)) }
    }

    private var form: some View {
        Form {
            Section {
                Picker(state.t("Layanan", "Service"), selection: $service) {
                    Text(state.t("Pilih…", "Choose…")).tag("")
                    ForEach(serviceNames, id: \.self) { Text($0).tag($0) }
                    Divider()
                    Text(state.t("Lainnya…", "Other…")).tag(Self.other)
                }
                .onChange(of: service) { draft.name = service == Self.other ? "" : service }
                if service == Self.other {
                    TextField(state.t("Nama", "Name"), text: $draft.name, prompt: Text(state.t("Nama layanan", "Service name")))
                }
                TextField(state.t("Akun / label (opsional)", "Account / label (optional)"), text: $draft.account,
                          prompt: Text(state.t("Rumah, Kantor, email", "Home, Work, email")))
                if let note = duplicateNote {
                    Label(note, systemImage: "doc.on.doc").font(.callout).foregroundStyle(.orange)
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
                TextField((draft.shared && draft.role == .contributor ? state.t("Bagianmu", "Your share") : state.t("Harga", "Price")) + " (\(draft.currency))", text: $draft.priceText, prompt: Text("0"))
                    .monospacedDigit()
                    .onChange(of: draft.priceText) { _, new in
                        let formatted = formatPriceInput(new, currency: draft.currency)
                        if formatted != new { draft.priceText = formatted }
                    }
                if let approx = priceApproximation {
                    LabeledContent(state.t("Kira-kira", "About"), value: approx)
                }
                if draft.currency != "IDR" {
                    TextField(state.t("Tagihan asli dalam Rp (opsional)", "Actual charge in Rp (optional)"), text: $draft.estimateText,
                              prompt: Text(state.t("otomatis", "automatic")))
                        .monospacedDigit()
                        .onChange(of: draft.estimateText) { _, new in
                            let formatted = formatPriceInput(new, currency: "IDR")
                            if formatted != new { draft.estimateText = formatted }
                        }
                }
            }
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
                        TextField(state.t("Jumlah pembayaran", "Number of payments"), text: $draft.paymentsText, prompt: Text("12"))
                            .monospacedDigit()
                    }
                    Toggle(isOn: Binding(get: { draft.status == .trial }, set: { draft.status = $0 ? .trial : .active })) {
                        Text(state.t("Uji coba gratis", "Free trial"))
                        Text(state.t("Tagihan pertama saat trial berakhir.", "The first charge is when the trial ends."))
                    }
                }
                if draft.status != .trial {
                    Picker(state.t("Status", "Status"), selection: $draft.status) {
                        ForEach(SubStatus.allCases.filter { $0 != .trial }, id: \.self) { Text($0.label(state.language)) }
                    }
                }
                if draft.status == .trial {
                    DateField(title: state.t("Trial berakhir", "Trial ends"), date: $draft.trialEnd)
                } else {
                    DateField(title: draft.type == .oneTime ? state.t("Tanggal bayar", "Payment date")
                              : draft.type == .fixed ? state.t("Pembayaran pertama", "First payment")
                              : state.t("Tanggal tagih", "Billing date"), date: $draft.anchor)
                }
                Picker(state.t("Metode bayar", "Payment method"), selection: $methodID) {
                    Text(state.t("Tanpa metode", "No method")).tag(UUID?.none)
                    ForEach(methods) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                if methodID == nil {
                    TextField(state.t("Metode baru", "New method"), text: $newMethod, prompt: Text("BCA Debit"))
                }
            }
            SharingSection(draft: $draft)
            Section(state.t("Opsional", "Optional")) {
                Picker(state.t("Kategori", "Category"), selection: categoryChoice) {
                    Text(automaticCategory).tag("")
                    ForEach(categoryKeys, id: \.self) { Text(categoryLabel($0, state.language)).tag($0) }
                    Text(state.t("Tulis sendiri…", "Type your own…")).tag(ownCategory)
                }
                if categoryChoice.wrappedValue == ownCategory {
                    TextField(state.t("Nama kategori", "Category name"), text: $draft.category)
                }
                TextField(state.t("Link untuk berhenti", "Cancellation link"), text: $draft.cancelURL, prompt: Text("https://"))
                if let skipped = record?.skippedDays.count, skipped > 0 {
                    Toggle(state.t("Kembalikan \(skipped) tagihan yang dilewati", "Bring back \(skipped) skipped charges"), isOn: $restoreSkipped)
                }
                TextField(state.t("Catatan", "Notes"), text: $draft.notes, axis: .vertical)
            }
        }
        .formStyle(.grouped)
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
