import SwiftUI
import SwiftData
import ServiceManagement
import UniformTypeIdentifiers
import SubscriptionCore

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @AppStorage("reminderHour") private var hour = 9
    @AppStorage("downloadLogos") private var downloadLogos = true
    @AppStorage("autoRates") private var autoRates = true
    @State private var offsets = Set(reminderOffsets())
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var choosingFile = false
    @State private var imported: CSVFile?

    private struct CSVFile: Identifiable {
        let id = UUID()
        let rows: [[String]]
    }

    var body: some View {
        @Bindable var state = state
        Form {
            Section(state.t("Umum", "General")) {
                Picker(state.t("Bahasa", "Language"), selection: $state.language) {
                    Text("Bahasa Indonesia").tag(Language.id)
                    Text("English").tag(Language.en)
                }
                Toggle(state.t("Buka saat login", "Open at login"), isOn: Binding(get: { atLogin }, set: setLogin))
            }

            Section(state.t("Pengingat", "Reminders")) {
                LabeledContent {
                    HStack(spacing: 14) {
                        ForEach(reminderChoices, id: \.self) { days in
                            Toggle(days == 0 ? state.t("Hari H", "Same day") : state.t("H-\(days)", "\(days)d before"), isOn: Binding(
                                get: { offsets.contains(days) },
                                set: { if $0 { offsets.insert(days) } else { offsets.remove(days) } }))
                                .toggleStyle(.checkbox)
                        }
                    }
                } label: {
                    Text(state.t("Kapan diingatkan", "When to remind"))
                    Text(offsets.isEmpty ? state.t("Tidak ada pengingat.", "No reminders.")
                                         : state.t("Sebelum dan saat tagihan.", "Before and on the charge date."))
                }
                Picker(selection: $hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                } label: {
                    Text(state.t("Jam pengingat", "Reminder time"))
                }
                LabeledContent {
                    Button(state.t("Kirim", "Send")) { state.scheduler.sendTest(language: state.language) }
                } label: {
                    Text(state.t("Notifikasi uji", "Test notification"))
                    Text(state.t("Pastikan pengingat bisa muncul di Mac ini.", "Check that reminders can appear on this Mac."))
                }
            }

            Section(state.t("Mata uang", "Currency")) {
                Picker(selection: $state.currency) {
                    ForEach(commonCurrencies, id: \.self) { Text($0) }
                } label: {
                    Text(state.t("Mata uang utama", "Default currency"))
                    Text(state.t("Dipakai untuk total dan langganan baru.", "Used for totals and new subscriptions."))
                }
                Toggle(isOn: $autoRates) {
                    Text(state.t("Perbarui kurs otomatis", "Update exchange rates automatically"))
                    Text(state.t("Dari frankfurter.dev, tanpa mengirim data kamu.", "From frankfurter.dev, without sending your data."))
                }
                LabeledContent {
                    Button(state.t("Perbarui", "Update")) { Task { await state.rates.refresh(force: true) } }
                        .disabled(!autoRates)
                } label: {
                    Text(state.t("Kurs terakhir", "Latest rates"))
                    if state.rates.failed {
                        Text(state.t("Gagal memperbarui. Cek koneksi internet.", "Could not update. Check your connection."))
                            .foregroundStyle(.red)
                    } else {
                        Text(ratesDate)
                    }
                }
            }

            Section(state.t("Logo", "Logos")) {
                Toggle(isOn: $downloadLogos) {
                    Text(state.t("Unduh logo dari App Store", "Download logos from the App Store"))
                    Text(state.t("Nama layanan, bank, atau dompet dikirim ke Apple.", "The service, bank or wallet name is sent to Apple."))
                }
            }

            Section("Data") {
                LabeledContent {
                    Button(state.t("Impor…", "Import…")) { choosingFile = true }
                } label: {
                    Text(state.t("Impor CSV", "Import CSV"))
                    Text(state.t("Pindahkan catatan dari Google Sheet atau file lain.", "Bring in records from Google Sheets or another file."))
                }
                LabeledContent {
                    Button(state.t("Ekspor…", "Export…"), action: export)
                } label: {
                    Text(state.t("Ekspor CSV", "Export CSV"))
                    Text(state.t("Simpan salinan semua langganan.", "Save a copy of every subscription."))
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .onChange(of: hour) { state.reschedule(context) }
        .onChange(of: offsets) {
            UserDefaults.standard.set(offsets.sorted(by: >), forKey: "reminderOffsets")
            state.reschedule(context)
        }
        .onChange(of: autoRates) { Task { await state.rates.refresh() } }
        .onChange(of: state.language) { state.reschedule(context) }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.commaSeparatedText, .plainText], onCompletion: load)
        .sheet(item: $imported) { ImportView(rows: $0.rows) }
    }

    /// "2026-12-30" reads as "30 Desember 2026".
    private var ratesDate: String {
        guard let raw = state.rates.rates?.date else { return state.t("Belum ada", "None yet") }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: raw) else { return raw }
        return date.formatted(.dateTime.day().month(.wide).year().locale(state.language.locale))
    }

    private func load(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let data = try Data(contentsOf: url)
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
            let rows = parseCSV(text)
            guard rows.count > 1 else {
                state.errorMessage = state.t("File kosong atau hanya berisi judul kolom.", "The file is empty or only has a header row.")
                return
            }
            imported = CSVFile(rows: rows)
        } catch {
            state.errorMessage = state.t("Gagal membaca file", "Could not read the file") + ": \(error.localizedDescription)"
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "langganan.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let subs = try context.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
            try writeCSV(exportRows(subs, calendar: appCalendar)).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            state.errorMessage = state.t("Gagal mengekspor", "Could not export") + ": \(error.localizedDescription)"
        }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            state.errorMessage = state.t("Gagal mengubah pengaturan login", "Could not change the login setting") + ": \(error.localizedDescription)"
        }
        atLogin = SMAppService.mainApp.status == .enabled
    }
}
