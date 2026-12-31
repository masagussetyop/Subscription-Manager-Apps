import SwiftUI
import SwiftData
import SubscriptionCore

struct SettingsScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @AppStorage("reminderHour") private var hour = 9
    @AppStorage("downloadLogos") private var downloadLogos = true
    @AppStorage("autoRates") private var autoRates = true
    @AppStorage("checkEveryDays") private var checkEvery = 90
    @AppStorage("nickname") private var nickname = ""
    @State private var budgetText = ""
    @State private var offsets = Set(reminderOffsets())

    private var budgetCurrency: String { state.budget?.currency ?? state.currency }

    var body: some View {
        @Bindable var state = state
        Form {
            Section(state.t("Umum", "General")) {
                LabeledContent(state.t("Nama panggilan", "Nickname")) {
                    TextField(state.t("opsional", "optional"), text: $nickname).multilineTextAlignment(.trailing)
                }
                Picker(state.t("Bahasa", "Language"), selection: $state.language) {
                    Text("Bahasa Indonesia").tag(Language.id)
                    Text("English").tag(Language.en)
                }
            }

            Section {
                LabeledContent(state.t("Anggaran", "Budget") + " (\(budgetCurrency))") {
                    MoneyField(title: state.t("opsional", "optional"), text: $budgetText, currency: budgetCurrency)
                        .onChange(of: budgetText) { _, new in setBudget(new) }
                }
                Picker(state.t("Tanya \"masih dipakai?\"", "Ask \"still using it?\""), selection: $checkEvery) {
                    Text(state.t("Tidak pernah", "Never")).tag(0)
                    ForEach([30, 60, 90, 180], id: \.self) { Text(state.t("\($0) hari", "\($0) days")).tag($0) }
                }
            } header: {
                Text(state.t("Hemat", "Savings"))
            } footer: {
                Text(state.t("Ringkasan memperingatkan kalau anggaran terlewati.", "Summary warns when you go over the budget."))
            }

            Section(state.t("Pengingat", "Reminders")) {
                if state.scheduler.denied {
                    Text(state.t("Notifikasi dimatikan, jadi pengingat tidak muncul.", "Notifications are off, so reminders will not appear."))
                        .foregroundStyle(.red)
                    Button(state.t("Buka Pengaturan iPhone", "Open iPhone Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                ForEach(reminderChoices, id: \.self) { days in
                    Toggle(days == 0 ? state.t("Hari H", "Same day") : state.t("H-\(days)", "\(days)d before"), isOn: Binding(
                        get: { offsets.contains(days) },
                        set: { if $0 { offsets.insert(days) } else { offsets.remove(days) } }))
                }
                Picker(state.t("Jam pengingat", "Reminder time"), selection: $hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                }
                Button(state.t("Kirim notifikasi uji", "Send a test notification")) {
                    state.scheduler.sendTest(language: state.language)
                }
            }

            Section {
                Picker(state.t("Mata uang utama", "Default currency"), selection: $state.currency) {
                    ForEach(commonCurrencies, id: \.self) { Text($0) }
                }
                Toggle(state.t("Perbarui kurs otomatis", "Update rates automatically"), isOn: $autoRates)
                LabeledContent(state.t("Kurs terakhir", "Latest rates"),
                               value: state.rates.rates.map { longDate($0.date, state.language) } ?? state.t("Belum ada", "None yet"))
                Button(state.t("Perbarui sekarang", "Update now")) { Task { await state.rates.refresh(force: true) } }
                    .disabled(!autoRates)
            } header: {
                Text(state.t("Mata uang", "Currency"))
            } footer: {
                Text(state.rates.failed
                     ? state.t("Gagal memperbarui. Cek koneksi internet.", "Could not update. Check your connection.")
                     : state.t("Dari frankfurter.dev, tanpa mengirim data kamu.", "From frankfurter.dev, without sending your data."))
                    .foregroundStyle(state.rates.failed ? Color.red : Color.secondary)
            }

            calendarSection

            Section {
                Toggle(state.t("Unduh logo dari App Store", "Download logos from the App Store"), isOn: $downloadLogos)
            } footer: {
                Text(state.t("Nama layanan, bank, atau dompet dikirim ke Apple.", "The service, bank or wallet name is sent to Apple."))
            }
        }
        .onAppear { state.calendarSync.reload(language: state.language) }
        .onAppear { budgetText = state.budget.map { priceInput($0.amount, currency: $0.currency) } ?? "" }
        .onChange(of: hour) { state.reschedule(context) }
        .onChange(of: offsets) {
            UserDefaults.standard.set(offsets.sorted(by: >), forKey: "reminderOffsets")
            state.reschedule(context)
        }
        .onChange(of: autoRates) { Task { await state.rates.refresh() } }
        .onChange(of: state.language) { state.reschedule(context) }
        .onChange(of: state.currency) { state.reschedule(context) }
    }

    private var calendarSection: some View {
        let sync = state.calendarSync
        return Section {
            Toggle(state.t("Sinkronkan tagihan ke kalender", "Copy charges to a calendar"),
                   isOn: Binding(get: { sync.enabled }, set: setCalendarSync))
            if sync.enabled {
                Picker(state.t("Kalender tujuan", "Destination"),
                       selection: Binding(get: { sync.destination }, set: choose)) {
                    Text(state.t("Pilih…", "Choose…")).tag("")
                    ForEach(sync.destinations) { Text("\($0.account): \($0.name)").tag($0.id) }
                }
                .pickerStyle(.navigationLink)
                LabeledContent(state.t("Terakhir sinkron", "Last synced"),
                               value: lastSyncText(sync.lastSync, count: sync.lastCount, state.language))
            }
            if let problem = sync.problem {
                Text(problem).foregroundStyle(.red)
            }
        } header: {
            Text(state.t("Kalender", "Calendar"))
        } footer: {
            Text(state.t("Satu arah. Nama layanan dan harga tersimpan di akun kalender itu.",
                         "One way. Service names and prices are stored in that calendar account."))
        }
    }

    private func setCalendarSync(_ on: Bool) {
        let sync = state.calendarSync
        sync.enabled = on
        guard on else { return }
        Task {
            if await sync.requestAccess(language: state.language) { state.reschedule(context) } else { sync.enabled = false }
        }
    }

    private func choose(_ destination: String) {
        let sync = state.calendarSync
        let previous = sync.destination
        guard destination != previous else { return }
        sync.clear(previous)
        sync.forgetLastSync()
        sync.destination = destination
        state.reschedule(context)
    }

    private func setBudget(_ text: String) {
        let neutral = budgetCurrency == "IDR" || budgetCurrency == "EUR"
            ? text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            : text.replacingOccurrences(of: ",", with: "")
        let amount = Decimal(string: neutral, locale: Locale(identifier: "en_US_POSIX"))
        state.budget = amount.flatMap { $0 > 0 ? Money(amount: $0, currency: budgetCurrency) : nil }
    }
}
