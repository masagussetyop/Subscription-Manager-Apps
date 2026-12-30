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
            Section(state.t("Bahasa", "Language")) {
                Picker(state.t("Bahasa", "Language"), selection: $state.language) {
                    Text("Bahasa Indonesia").tag(Language.id)
                    Text("English").tag(Language.en)
                }
            }
            Section(state.t("Mata uang", "Currency")) {
                Picker(state.t("Mata uang utama", "Default currency"), selection: $state.currency) {
                    ForEach(commonCurrencies, id: \.self) { Text($0) }
                }
                Toggle(state.t("Perbarui kurs otomatis (dari frankfurter.dev)", "Update exchange rates automatically (from frankfurter.dev)"),
                       isOn: $autoRates)
                LabeledContent(state.t("Kurs tanggal", "Rates from"), value: state.rates.rates?.date ?? state.t("belum ada", "none yet"))
                if state.rates.failed {
                    Text(state.t("Gagal memperbarui kurs. Cek koneksi internet.", "Could not update rates. Check your connection."))
                        .foregroundStyle(.secondary)
                }
                Button(state.t("Perbarui sekarang", "Update now")) { Task { await state.rates.refresh(force: true) } }
                    .disabled(!autoRates)
            }
            Section(state.t("Pengingat (H-7, H-3, H-1)", "Reminders (7, 3 and 1 day before)")) {
                Picker(state.t("Jam", "Time"), selection: $hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                }
                Button(state.t("Kirim notifikasi uji", "Send test notification")) { state.scheduler.sendTest(language: state.language) }
            }
            Section("Data") {
                Button(state.t("Impor CSV…", "Import CSV…")) { choosingFile = true }
                Button(state.t("Ekspor CSV…", "Export CSV…"), action: export)
            }
            Section(state.t("Umum", "General")) {
                Toggle(state.t("Unduh logo dari App Store (nama layanan, bank, atau dompet dikirim ke Apple)",
                               "Download logos from the App Store (sends the service, bank or wallet name to Apple)"), isOn: $downloadLogos)
                Toggle(state.t("Buka saat login", "Open at login"), isOn: Binding(get: { atLogin }, set: setLogin))
            }
        }
        .formStyle(.grouped)
        .onChange(of: hour) { state.reschedule(context) }
        .onChange(of: autoRates) { Task { await state.rates.refresh() } }
        .onChange(of: state.language) { state.reschedule(context) }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.commaSeparatedText, .plainText], onCompletion: load)
        .sheet(item: $imported) { ImportView(rows: $0.rows) }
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
