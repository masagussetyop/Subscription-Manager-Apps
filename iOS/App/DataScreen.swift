import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import SubscriptionCore

/// Backup, restore and CSV. A backup file is the only way data moves to or from the Mac.
struct DataScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @State private var picking: Picking?
    @State private var choosingFile = false
    @State private var shared: SharedFile?
    @State private var imported: CSVFile?
    @State private var restoring: Backup?
    @State private var done: String?
    @State private var automatic: [URL] = []

    private enum Picking {
        case backup, csv
        var types: [UTType] { self == .backup ? [.json] : [.commaSeparatedText, .plainText] }
    }
    private struct SharedFile: Identifiable {
        let id = UUID()
        let url: URL
    }
    private struct CSVFile: Identifiable {
        let id = UUID()
        let rows: [[String]]
    }

    var body: some View {
        List {
            Section {
                Button(state.t("Kirim backup…", "Send a backup…"), systemImage: "square.and.arrow.up", action: saveBackup)
                Button(state.t("Pulihkan dari backup…", "Restore from a backup…"), systemImage: "arrow.counterclockwise") {
                    pick(.backup)
                }
            } header: {
                Text("Backup")
            } footer: {
                Text(state.t("Pindah dari atau ke Mac lewat file ini, misalnya dengan AirDrop. Memulihkan menambah dan memperbarui, tidak menghapus. Backup otomatis harian juga disimpan di iPhone.",
                             "Move data from or to the Mac with this file, for example over AirDrop. Restoring adds and updates, never deletes. A daily automatic backup is also kept on this iPhone."))
            }
            if !automatic.isEmpty {
                Section(state.t("Backup otomatis", "Automatic backups")) {
                    ForEach(automatic, id: \.self) { file in
                        Button(backupDay(file), systemImage: "clock.arrow.circlepath") { open(automatic: file) }
                    }
                }
            }
            Section("CSV") {
                Button(state.t("Impor CSV…", "Import CSV…"), systemImage: "square.and.arrow.down") { pick(.csv) }
                Button(state.t("Ekspor CSV…", "Export CSV…"), systemImage: "square.and.arrow.up", action: export)
            }
            if let done {
                Label(done, systemImage: "checkmark.circle").foregroundStyle(.green)
            }
        }
        .onAppear { automatic = AutoBackup(folder: dataFolder.appending(path: "backups")).files() }
        // One importer for both: SwiftUI honours only one per view.
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: picking?.types ?? [.json]) { result in
            do {
                try open(result.get())
            } catch {
                state.errorMessage = state.t("Gagal membaca file", "Could not read the file") + ": \(error.localizedDescription)"
            }
        }
        .sheet(item: $shared) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
        .sheet(item: $imported) { file in
            ImportScreen(rows: file.rows) { done = state.t("\($0) langganan diimpor.", "\($0) subscriptions imported.") }
        }
        .alert(state.t("Pulihkan backup ini?", "Restore this backup?"), isPresented: Binding(
            get: { restoring != nil }, set: { if !$0 { restoring = nil } }), presenting: restoring) { backup in
            Button(state.t("Pulihkan", "Restore")) { restore(backup) }
            Button(state.t("Batal", "Cancel"), role: .cancel) {}
        } message: { backup in
            Text(state.t("\(backup.subscriptions.count) langganan dan \(backup.methods.count) metode bayar. Data dengan ID yang sama dan pengaturan akan ditimpa; centang yang lebih baru tetap ada.",
                         "\(backup.subscriptions.count) subscriptions and \(backup.methods.count) payment methods. Entries with the same ID and your settings are overwritten; newer ticks are kept."))
        }
    }

    /// "auto-2027-01-02.json" reads as the day.
    private func backupDay(_ file: URL) -> String {
        longDate(String(file.deletingPathExtension().lastPathComponent.dropFirst("auto-".count)), state.language)
    }

    private func open(automatic file: URL) {
        done = nil
        do {
            restoring = try Backup.read(Data(contentsOf: file))
        } catch {
            state.errorMessage = state.t("Gagal membaca file", "Could not read the file") + ": \(error.localizedDescription)"
        }
    }

    private func pick(_ kind: Picking) {
        done = nil
        picking = kind
        choosingFile = true
    }

    private func open(_ url: URL) throws {
        // Files from outside the app's own folders are only readable while access is held.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        if picking == .backup {
            restoring = try Backup.read(data)
            return
        }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let rows = parseCSV(text)
        guard rows.count > (hasHeader(rows) ? 1 : 0) else {
            state.errorMessage = state.t("File kosong atau hanya berisi judul kolom.", "The file is empty or only has a header row.")
            return
        }
        imported = CSVFile(rows: rows)
    }

    private func share(_ data: Data, as name: String) throws {
        let url = URL.temporaryDirectory.appending(path: name)
        try data.write(to: url, options: .atomic)
        shared = SharedFile(url: url)
    }

    private func saveBackup() {
        done = nil
        do {
            try share(Backup.make(context, trackingSince: state.trackingSince, logos: state.logos),
                      as: "langganan-backup-\(dayKey(Date(), calendar: appCalendar)).json")
        } catch {
            state.errorMessage = state.t("Gagal menyimpan backup", "Could not save the backup") + ": \(error.localizedDescription)"
        }
    }

    private func export() {
        done = nil
        do {
            let subs = try context.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
            try share(Data(writeCSV(exportRows(subs, calendar: appCalendar)).utf8), as: "langganan.csv")
        } catch {
            state.errorMessage = state.t("Gagal mengekspor", "Could not export") + ": \(error.localizedDescription)"
        }
    }

    private func restore(_ backup: Backup) {
        do {
            try backup.restore(into: context, logos: state.logos)
            if let since = backup.trackingSince { state.extendTracking(to: since) }
            state.adopt(backup.settings)
            if state.save(context) { done = state.t("Backup dipulihkan.", "Backup restored.") }
        } catch {
            context.rollback()
            state.errorMessage = state.t("Gagal memulihkan", "Could not restore") + ": \(error.localizedDescription)"
        }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct TrashScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @State private var entries: [Trash.Entry] = []

    var body: some View {
        List(entries) { entry in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.names.joined(separator: ", ")).lineLimit(3)
                    Text(entry.deletedAt.formatted(.dateTime.day().month(.wide).hour().minute().locale(state.language.locale)))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button(state.t("Pulihkan", "Restore")) {
                    state.restoreDeleted(entry, context)
                    entries = state.trash.entries()
                }
                .buttonStyle(.bordered)
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView(state.t("Tidak ada yang dihapus", "Nothing deleted"), systemImage: "trash",
                                       description: Text(state.t("Yang dihapus disimpan 30 hari.", "Deleted entries are kept for 30 days.")))
            }
        }
        .onAppear { entries = state.trash.entries() }
    }
}
