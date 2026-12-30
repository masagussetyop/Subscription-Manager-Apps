import SwiftUI
import SwiftData
import ServiceManagement

struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @AppStorage("reminderHour") private var hour = 9
    @State private var atLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section("Pengingat (H-7, H-3, H-1)") {
                Picker("Jam", selection: $hour) {
                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                }
                Button("Kirim notifikasi uji") { state.scheduler.sendTest() }
            }
            Section("Umum") {
                Toggle("Buka saat login", isOn: Binding(get: { atLogin }, set: setLogin))
            }
        }
        .formStyle(.grouped)
        .onChange(of: hour) { state.reschedule(context) }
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
