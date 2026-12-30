import SwiftUI
import SwiftData
import ServiceManagement
import UniformTypeIdentifiers
import SubscriptionCore

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @AppStorage("reminderHour") private var hour = 9
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var choosingFile = false
    @State private var imported: CSVFile?

    private struct CSVFile: Identifiable {
        let id = UUID()
        let rows: [[String]]
    }

    var body: some View {
        Form {
            Section("Pengingat (H-7, H-3, H-1)") {
                Picker("Jam", selection: $hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                }
                Button("Kirim notifikasi uji") { state.scheduler.sendTest() }
            }
            Section("Data") {
                Button("Impor CSV…") { choosingFile = true }
                Button("Ekspor CSV…", action: export)
            }
            Section("Umum") {
                Toggle("Buka saat login", isOn: Binding(get: { atLogin }, set: setLogin))
            }
        }
        .formStyle(.grouped)
        .onChange(of: hour) { state.reschedule(context) }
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
                state.errorMessage = "File kosong atau hanya berisi judul kolom."
                return
            }
            imported = CSVFile(rows: rows)
        } catch {
            state.errorMessage = "Gagal membaca file: \(error.localizedDescription)"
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
            state.errorMessage = "Gagal mengekspor: \(error.localizedDescription)"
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
            state.errorMessage = "Gagal mengubah pengaturan login: \(error.localizedDescription)"
        }
        atLogin = SMAppService.mainApp.status == .enabled
    }
}
