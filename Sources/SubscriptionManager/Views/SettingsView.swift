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
    @AppStorage("checkEveryDays") private var checkEvery = 90
    @AppStorage("nickname") private var nickname = ""
    @State private var budgetText = ""
    @State private var offsets = Set(reminderOffsets())
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var choosingFile = false
    @State private var showingNews = false
    @State private var showingTrash = false
    @State private var imported: CSVFile?
    @State private var restoring: Backup?

    private struct CSVFile: Identifiable {
        let id = UUID()
        let rows: [[String]]
    }

    var body: some View {
        // The margins centre the column, so the scroll bar stays at the window's edge.
        GeometryReader { space in
            form.contentMargins(.horizontal, max(20, (space.size.width - 720) / 2), for: .scrollContent)
        }
        .onAppear {
            budgetText = state.budget.map { priceInput($0.amount, currency: $0.currency) } ?? ""
        }
        .onChange(of: hour) { state.reschedule(context) }
        .onChange(of: offsets) {
            UserDefaults.standard.set(offsets.sorted(by: >), forKey: "reminderOffsets")
            state.reschedule(context)
        }
        .onChange(of: autoRates) { Task { await state.rates.refresh() } }
        .onChange(of: state.language) { state.reschedule(context) }
        .onChange(of: state.currency) { state.reschedule(context) }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.commaSeparatedText, .plainText], onCompletion: load)
        .sheet(item: $imported) { ImportView(rows: $0.rows) }
        .sheet(isPresented: $showingNews) { WhatsNewView() }
        .sheet(isPresented: $showingTrash) { TrashView() }
        .alert(state.t("Pulihkan backup ini?", "Restore this backup?"), isPresented: Binding(
            get: { restoring != nil }, set: { if !$0 { restoring = nil } }), presenting: restoring) { backup in
            Button(state.t("Pulihkan", "Restore")) { restore(backup) }
            Button(state.t("Batal", "Cancel"), role: .cancel) {}
        } message: { backup in
            Text(state.t("\(backup.subscriptions.count) langganan dan \(backup.methods.count) metode bayar. Data dengan ID yang sama dan pengaturan akan ditimpa; centang yang lebih baru tetap ada.",
                         "\(backup.subscriptions.count) subscriptions and \(backup.methods.count) payment methods. Entries with the same ID and your settings are overwritten; newer ticks are kept."))
        }
    }

    private var form: some View {
        @Bindable var state = state
        return Form {
            Section(state.t("Umum", "General")) {
                SettingRow("person.fill", .blue, state.t("Nama panggilan", "Nickname"),
                           state.t("Dipakai untuk sapaan di Ringkasan.", "Used to greet you in Summary.")) {
                    TextField(state.t("Nama panggilan", "Nickname"), text: $nickname, prompt: Text(state.t("opsional", "optional")))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 180)
                }
                SettingRow("globe", .indigo, state.t("Bahasa", "Language")) {
                    Picker(state.t("Bahasa", "Language"), selection: $state.language) {
                        Text("Bahasa Indonesia").tag(Language.id)
                        Text("English").tag(Language.en)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingRow("power", .gray, state.t("Buka saat login", "Open at login")) {
                    Toggle(state.t("Buka saat login", "Open at login"), isOn: Binding(get: { atLogin }, set: setLogin))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                SettingRow("photo.fill", .purple, state.t("Unduh logo dari App Store", "Download logos from the App Store"),
                           state.t("Nama layanan, bank, atau dompet dikirim ke Apple.", "The service, bank or wallet name is sent to Apple.")) {
                    Toggle(state.t("Unduh logo dari App Store", "Download logos from the App Store"), isOn: $downloadLogos)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }

            Section(state.t("Pengingat", "Reminders")) {
                SettingRow("bell.fill", .red, state.t("Kapan diingatkan", "When to remind"),
                           offsets.isEmpty ? state.t("Tidak ada pengingat.", "No reminders.")
                                           : state.t("Sebelum dan saat tagihan.", "Before and on the charge date.")) {
                    HStack(spacing: 14) {
                        ForEach(reminderChoices, id: \.self) { days in
                            Toggle(days == 0 ? state.t("Hari H", "Same day") : state.t("H-\(days)", "\(days)d before"), isOn: Binding(
                                get: { offsets.contains(days) },
                                set: { if $0 { offsets.insert(days) } else { offsets.remove(days) } }))
                                .toggleStyle(.checkbox)
                        }
                    }
                    .fixedSize()
                }
                SettingRow("clock.fill", .orange, state.t("Jam pengingat", "Reminder time")) {
                    Picker(state.t("Jam pengingat", "Reminder time"), selection: $hour) {
                        ForEach(0..<24, id: \.self) { Text(String(format: "%02d.00", $0)).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingRow("paperplane.fill", .blue, state.t("Notifikasi uji", "Test notification"),
                           state.t("Pastikan pengingat bisa muncul di Mac ini.", "Check that reminders can appear on this Mac.")) {
                    Button(state.t("Kirim", "Send")) { state.scheduler.sendTest(language: state.language) }
                }
            }

            calendarSection

            Section(state.t("Mata uang", "Currency")) {
                SettingRow("dollarsign.circle.fill", .green, state.t("Mata uang utama", "Default currency"),
                           state.t("Dipakai untuk total dan langganan baru.", "Used for totals and new subscriptions.")) {
                    Picker(state.t("Mata uang utama", "Default currency"), selection: $state.currency) {
                        ForEach(commonCurrencies, id: \.self) { Text($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingRow("arrow.triangle.2.circlepath", .mint, state.t("Perbarui kurs otomatis", "Update exchange rates automatically"),
                           state.t("Dari frankfurter.dev, tanpa mengirim data kamu.", "From frankfurter.dev, without sending your data.")) {
                    Toggle(state.t("Perbarui kurs otomatis", "Update exchange rates automatically"), isOn: $autoRates)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                SettingRow("chart.line.uptrend.xyaxis", .cyan, state.t("Kurs terakhir", "Latest rates"),
                           state.rates.failed ? state.t("Gagal memperbarui. Cek koneksi internet.", "Could not update. Check your connection.")
                                              : ratesDate,
                           warning: state.rates.failed) {
                    Button(state.t("Perbarui", "Update")) { Task { await state.rates.refresh(force: true) } }
                        .disabled(!autoRates)
                }
            }

            Section(state.t("Hemat", "Savings")) {
                SettingRow("banknote.fill", .green, state.t("Anggaran per bulan", "Monthly budget") + " (\(budgetCurrency))",
                           state.t("Peringatan di Ringkasan kalau terlewati.", "Summary warns when you go over.")) {
                    TextField(state.t("Anggaran", "Budget"), text: $budgetText, prompt: Text(state.t("opsional", "optional")))
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 180)
                        .onChange(of: budgetText) { _, new in setBudget(new) }
                }
                SettingRow("questionmark.circle.fill", .teal, state.t("Tanya \"masih dipakai?\"", "Ask \"still using it?\""),
                           state.t("Muncul di Ringkasan setelah selang waktu ini.", "Shows in Summary after this long.")) {
                    Picker(state.t("Tanya \"masih dipakai?\"", "Ask \"still using it?\""), selection: $checkEvery) {
                        Text(state.t("Tidak pernah", "Never")).tag(0)
                        ForEach([30, 60, 90, 180], id: \.self) { Text(state.t("\($0) hari", "\($0) days")).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            Section("Data") {
                SettingRow("externaldrive.fill", .blue, state.t("Backup", "Back up"),
                           state.t("Semua langganan, metode bayar, dan centang dalam satu file.",
                           "Every subscription, payment method and tick in one file.")) {
                    Button(state.t("Simpan…", "Save…"), action: saveBackup)
                }
                SettingRow("arrow.counterclockwise", .orange, state.t("Pulihkan dari backup", "Restore from a backup"),
                           state.t("Menambah dan memperbarui, tidak menghapus.", "Adds and updates, never deletes.")) {
                    Button(state.t("Pulihkan…", "Restore…"), action: openBackup)
                }
                SettingRow("clock.badge.checkmark.fill", .teal, state.t("Backup otomatis", "Automatic backups"),
                           state.t("Sekali sehari, 7 terakhir disimpan di Mac ini.", "Once a day; the last 7 are kept on this Mac.")) {
                    Button(state.t("Buka folder", "Open folder"), action: openBackupFolder)
                }
                SettingRow("trash.fill", .red, state.t("Baru dihapus", "Recently deleted"),
                           state.t("Bisa dipulihkan selama 30 hari.", "Can be restored for 30 days.")) {
                    Button(state.t("Lihat", "View")) { showingTrash = true }
                }
            }

            Section(state.t("Impor dan ekspor", "Import and export")) {
                SettingRow("square.and.arrow.down.fill", .green, state.t("Impor CSV", "Import CSV"),
                           state.t("Pindahkan catatan dari Google Sheet atau file lain.", "Bring in records from Google Sheets or another file.")) {
                    Button(state.t("Impor…", "Import…")) { choosingFile = true }
                }
                SettingRow("square.and.arrow.up.fill", .indigo, state.t("Ekspor CSV", "Export CSV"),
                           state.t("Simpan salinan semua langganan.", "Save a copy of every subscription.")) {
                    Button(state.t("Ekspor…", "Export…"), action: export)
                }
            }

            Section(state.t("Tentang", "About")) {
                SettingRow("sparkles", .yellow, state.t("Yang baru", "What's new"),
                           state.t("Catatan fitur dan pembenahan.", "Features and improvements by date.")) {
                    Button(state.t("Lihat", "View")) { showingNews = true }
                }
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    SettingRow("info.circle.fill", .gray, state.t("Versi", "Version")) {
                        Text(version).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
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
            guard rows.count > (hasHeader(rows) ? 1 : 0) else {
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

    private func openBackupFolder() {
        state.autoBackup(context)
        let folder = dataFolder.appending(path: "backups")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        } catch {
            state.errorMessage = state.t("Gagal membuka folder", "Could not open the folder") + ": \(error.localizedDescription)"
        }
    }

    private func saveBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "langganan-backup-\(dayKey(Date(), calendar: appCalendar)).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Backup.make(context, trackingSince: state.trackingSince, logos: state.logos).write(to: url, options: .atomic)
        } catch {
            state.errorMessage = state.t("Gagal menyimpan backup", "Could not save the backup") + ": \(error.localizedDescription)"
        }
    }

    // A panel, not a second .fileImporter: SwiftUI honours only one per view.
    private func openBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            restoring = try Backup.read(Data(contentsOf: url))
        } catch {
            state.errorMessage = state.t("File backup tidak bisa dibaca", "Could not read the backup file") + ": \(error.localizedDescription)"
        }
    }

    private func restore(_ backup: Backup) {
        do {
            try backup.restore(into: context, logos: state.logos)
            if let since = backup.trackingSince { state.extendTracking(to: since) }
            state.adopt(backup.settings)
            offsets = Set(reminderOffsets())
            budgetText = state.budget.map { priceInput($0.amount, currency: $0.currency) } ?? ""
            state.save(context)
        } catch {
            context.rollback()
            state.errorMessage = state.t("Gagal memulihkan", "Could not restore") + ": \(error.localizedDescription)"
        }
    }

    private var calendarSection: some View {
        let sync = state.calendarSync
        return Section(state.t("Kalender", "Calendar")) {
            SettingRow("calendar", .red, state.t("Sinkronkan tagihan ke kalender", "Copy charges to a calendar"),
                       state.t("Satu arah. Nama layanan dan harga tersimpan di akun kalender itu.",
                               "One way. Service names and prices are stored in that calendar account.")) {
                Toggle(state.t("Sinkronkan tagihan ke kalender", "Copy charges to a calendar"),
                       isOn: Binding(get: { sync.enabled }, set: setCalendarSync))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            if sync.enabled {
                SettingRow("tray.full.fill", .blue, state.t("Kalender tujuan", "Destination")) {
                    Picker(state.t("Kalender tujuan", "Destination"),
                           selection: Binding(get: { sync.destination }, set: choose)) {
                        Text(state.t("Pilih…", "Choose…")).tag("")
                        ForEach(sync.destinations) { Text("\($0.account): \($0.name)").tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingRow("clock.arrow.circlepath", .teal, state.t("Terakhir sinkron", "Last synced")) {
                    Text(lastSyncText(sync.lastSync, count: sync.lastCount, state.language)).foregroundStyle(.secondary)
                }
                SettingRow("person.crop.circle.badge.plus", .indigo, state.t("Google, iCloud, atau Outlook", "Google, iCloud or Outlook"),
                           state.t("Ditambahkan di System Settings, lalu nyalakan Calendars.",
                                   "Added in System Settings, with Calendars turned on.")) {
                    Button(state.t("Tambah akun…", "Add account…")) { sync.openAccounts() }
                }
            }
            if let problem = sync.problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            }
        }
        .onAppear { sync.reload(language: state.language) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            sync.reload(language: state.language)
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

    private var budgetCurrency: String { state.budget?.currency ?? state.currency }

    private func setBudget(_ text: String) {
        let currency = budgetCurrency
        let formatted = formatPriceInput(text, currency: currency)
        if formatted != text { budgetText = formatted; return }
        let neutral = currency == "IDR" || currency == "EUR"
            ? formatted.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            : formatted.replacingOccurrences(of: ",", with: "")
        let amount = Decimal(string: neutral, locale: Locale(identifier: "en_US_POSIX"))
        state.budget = amount.flatMap { $0 > 0 ? Money(amount: $0, currency: currency) : nil }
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

/// One setting: its label, and the control centred against the whole row.
private struct SettingRow<Control: View>: View {
    let label: SettingLabel
    let control: Control

    init(_ icon: String, _ color: Color, _ title: String, _ subtitle: String? = nil, warning: Bool = false,
         @ViewBuilder control: () -> Control) {
        label = SettingLabel(icon, color, title, subtitle, warning: warning)
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            label
            Spacer(minLength: 0)
            control
        }
    }
}

/// A setting's title and explanation beside a coloured tile, as in System Settings.
private struct SettingLabel: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    var warning = false

    init(_ icon: String, _ color: Color, _ title: String, _ subtitle: String? = nil, warning: Bool = false) {
        self.icon = icon
        self.color = color
        self.title = title
        self.subtitle = subtitle
        self.warning = warning
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(warning ? Color.red : Color.secondary)
                }
            }
        }
    }
}
