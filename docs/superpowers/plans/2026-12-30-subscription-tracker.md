# Subscription Manager (Mac, Fase 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App menu bar macOS yang mencatat langganan, mengingatkan sebelum ditagih, dan menunjukkan uang yang harus disiapkan per kartu.

**Architecture:** Satu Swift package. `SubscriptionCore` berisi logika murni (tanggal, total, pengingat, CSV) dengan unit test. `SubscriptionManager` berisi SwiftData, notifikasi, dan SwiftUI. `scripts/build-app.sh` membungkus hasil build menjadi `.app`, karena notifikasi butuh bundle.

**Tech Stack:** Swift, SwiftUI, SwiftData, UserNotifications, ServiceManagement, Swift Testing. Tanpa dependency pihak ketiga.

**Spec:** `docs/superpowers/specs/2026-12-30-subscription-tracker-design.md`

## Global Constraints

- macOS 14 ke atas (`.macOS(.v14)`), Xcode 27.3.
- Data lokal. Tanpa server, akun, atau telemetry.
- Tidak pernah meminta atau menyimpan nomor kartu.
- Uang memakai `Decimal`, mata uang default `"IDR"`, tanpa konversi kurs.
- Teks UI berbahasa Indonesia. Lisensi MIT.
- Semua fungsi tanggal menerima `Calendar` sebagai parameter. Test memakai Gregorian, `Asia/Jakarta`.
- Contoh data di repo hanya data rekaan.
- Git lokal saja. Tidak ada push.

## Review Focus

1. Tanggal 31, atau 29 Feb tahunan: jatuh di akhir bulan pendek, lalu kembali ke tanggal asal (Task 1).
2. Angka CSV `Rp 186.000`, `186,000`, `9.99`, `Rp186.000,00`: tidak boleh meleset seribu kali (Task 4).
3. Tanggal CSV `01/02/2027`: dibaca 1 Februari (Task 4).
4. Menghapus metode bayar yang masih dipakai: langganan tetap ada sebagai "Tanpa metode" (Task 5).
5. Baris CSV rusak, harga kosong atau negatif: dilaporkan dengan nomor baris, baris lain tetap masuk (Task 4).

## File Structure

```
Package.swift
scripts/build-app.sh
Resources/Info.plist
Sources/SubscriptionCore/
  Models.swift  BillingSchedule.swift  Money.swift
  Totals.swift  ReminderPlanner.swift  CSV.swift  CSVImport.swift
Sources/SubscriptionManager/
  App.swift  Persistence.swift  NotificationScheduler.swift
  Views/MainView.swift  Views/SubscriptionListView.swift  Views/SubscriptionForm.swift
  Views/PaymentMethodsView.swift  Views/SummaryView.swift  Views/MenuBarView.swift
  Views/SettingsView.swift  Views/ImportView.swift
Tests/SubscriptionCoreTests/
Tests/SubscriptionManagerTests/
README.md  LICENSE  .gitignore  samples/contoh.csv
```

---

### Task 1: Package, model inti, dan jadwal tagih

**Files:** Create `Package.swift`, `.gitignore` (`.build/`, `build/`, `.DS_Store`), `Sources/SubscriptionCore/Models.swift`, `BillingSchedule.swift`, `Tests/SubscriptionCoreTests/BillingScheduleTests.swift`

**Interfaces (Produces):** semua tipe `public`, `Sendable`, `Hashable`.

```swift
enum BillingCycle: Codable { case weekly, months(Int), yearly }   // bulanan = months(1)
enum SubStatus: String, Codable, CaseIterable { case active, trial, paused, cancelled }
enum MethodKind: String, Codable, CaseIterable { case debit, credit, ewallet, other }
struct PaymentMethodInfo { var id: UUID; var name: String; var kind: MethodKind }
struct SubscriptionInfo {
  var id: UUID; var name: String; var price: Decimal; var currency: String
  var idrEstimate: Decimal?; var cycle: BillingCycle; var anchor: Date
  var method: PaymentMethodInfo?; var category: String; var status: SubStatus
  var trialEnd: Date?; var notes: String; var cancelURL: String
}
func nextChargeDate(for sub: SubscriptionInfo, onOrAfter day: Date, calendar: Calendar) -> Date?
```

`SubscriptionInfo.init` memberi default: `id` baru, `currency "IDR"`, `cycle .months(1)`, `status .active`, sisanya kosong atau nil.

- [ ] **Step 1:** Buat `Package.swift` (library `SubscriptionCore` dan test-nya), jalankan `git init`.
- [ ] **Step 2: Tulis test gagal.** Sediakan helper `day("2027-01-31")` dan `cal`.

```swift
// anchor 2027-01-31, months(1)
#expect(next("2027-02-01") == day("2027-02-28"))
#expect(next("2027-03-01") == day("2027-03-31"))
// anchor 2028-02-29, yearly
#expect(next("2028-03-01") == day("2029-02-28"))
#expect(next("2031-03-01") == day("2032-02-29"))
// weekly, anchor 2027-01-01
#expect(next("2027-01-02") == day("2027-01-08"))
// tagihan hari ini tetap dihitung; anchor di masa depan dikembalikan apa adanya
#expect(next("2027-01-08") == day("2027-01-08"))
#expect(next("2026-12-01") == day("2027-01-01"))
// paused, cancelled -> nil
// trial, trialEnd 2027-03-10, anchor diabaikan:
#expect(next("2027-03-01") == day("2027-03-10"))
#expect(next("2027-03-11") == day("2027-04-10"))
// trial tanpa trialEnd memakai anchor
```

- [ ] **Step 3:** `swift test` → gagal (simbol belum ada).
- [ ] **Step 4:** Implementasi. Tagihan ke-k selalu dihitung dari acuan, bukan dari tagihan sebelumnya, supaya tanggal tidak bergeser:

```swift
let base = calendar.startOfDay(for: sub.status == .trial ? (sub.trialEnd ?? sub.anchor) : sub.anchor)
// k = 0,1,2…: calendar.date(byAdding: component, value: k * step, to: base)
// kembalikan yang pertama >= startOfDay(day)
```

`months(n)` dengan n < 1 diperlakukan 1.

- [ ] **Step 5:** `swift test` → PASS. Commit `feat: add core models and billing schedule` (sertakan `docs/`).

### Task 2: Uang, total, dan kebutuhan per kartu

**Files:** Create `Money.swift`, `Totals.swift`, `Tests/SubscriptionCoreTests/TotalsTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:

```swift
struct Money { var amount: Decimal; var currency: String }
func effectiveMoney(_ sub: SubscriptionInfo) -> Money      // non-IDR dengan idrEstimate -> IDR
func formatMoney(_ money: Money) -> String                 // "Rp340.000", "USD 9,99"
struct Charge { var sub: SubscriptionInfo; var date: Date; var money: Money }
func charges(for subs: [SubscriptionInfo], from: Date, through: Date, calendar: Calendar) -> [Charge]  // urut tanggal, lalu nama
struct MethodNeed { var method: PaymentMethodInfo?; var totals: [String: Decimal]; var firstDate: Date; var names: [String] }
func needsByMethod(_ charges: [Charge]) -> [MethodNeed]    // urut firstDate, lalu nama metode
func monthlyTotals(_ subs: [SubscriptionInfo]) -> [String: Decimal]
func yearlyTotals(_ subs: [SubscriptionInfo]) -> [String: Decimal]
```

- [ ] **Step 1: Test gagal.**
  - Netflix 186000, Spotify 54990, iCloud 99010 di metode yang sama → satu `MethodNeed`, `totals == ["IDR": 340000]`, `formatMoney` = `"Rp340.000"`.
  - USD 9.99 tanpa estimasi → `totals["USD"] == 9.99`; dengan estimasi 165000 → masuk `"IDR"`.
  - Langganan mingguan muncul 2 kali pada rentang hari ini s/d +7.
  - `yearlyTotals`: weekly 10000 → 520000; months(3) 300000 → 1200000; yearly 1200000 → 1200000. `monthlyTotals` = tahunan / 12.
  - Total memasukkan `active` dan `trial`, tidak `paused`/`cancelled`.
- [ ] **Step 2:** `swift test` → gagal.
- [ ] **Step 3:** Implementasi. Format dengan locale `id_ID`; IDR tanpa desimal.
- [ ] **Step 4:** `swift test` → PASS. Commit `feat: add totals per payment method`.

### Task 3: Perencana pengingat

**Files:** Create `ReminderPlanner.swift`, `Tests/SubscriptionCoreTests/ReminderPlannerTests.swift`

**Interfaces:**
- Consumes: `charges`, `needsByMethod`, `formatMoney`.
- Produces:

```swift
struct Reminder { var id: String; var fireDate: Date; var title: String; var body: String }
func planReminders(_ subs: [SubscriptionInfo], now: Date, offsets: [Int] = [7, 3, 1],
                   hour: Int = 9, limit: Int = 64, calendar: Calendar) -> [Reminder]
```

Aturan: satu pengingat per (metode, tanggal tagih, offset). `body` = `"<metode>: siapkan <total> sebelum <d MMM> (<nama, nama>)"`, metode kosong = `"Tanpa metode"`, beberapa mata uang digabung dengan `" + "`. `title` = `"Tagihan H-<n>"`, atau `"Trial berakhir H-<n>"` bila ada tagihan pertama trial di grup. `id` = `"<methodID|none>|<yyyy-MM-dd>|<offset>"`. Lihat tagihan sampai 400 hari ke depan, buang `fireDate <= now`, urutkan, ambil `limit`.

- [ ] **Step 1: Test gagal.**
  - Tiga langganan di "BCA Debit" tanggal 5 Jan 2027, `now` 2026-12-20 → `body == "BCA Debit: siapkan Rp340.000 sebelum 5 Jan (Netflix, Spotify, iCloud)"`, `fireDate` pertama 29 Des 09.00.
  - `now` 2027-01-03 10.00 → untuk tagihan 5 Jan hanya tersisa H-1.
  - 100 langganan beda tanggal → `count == 64`, urut naik.
  - paused → tidak ada pengingat. Trial → title `"Trial berakhir H-7"`.
- [ ] **Step 2:** `swift test` → gagal.
- [ ] **Step 3:** Implementasi. Urutan nama mengikuti urutan input.
- [ ] **Step 4:** `swift test` → PASS. Commit `feat: plan grouped reminders`.

### Task 4: CSV import dan export

**Files:** Create `CSV.swift`, `CSVImport.swift`, `Tests/SubscriptionCoreTests/CSVTests.swift`

**Interfaces (Produces):**

```swift
func parseCSV(_ text: String) -> [[String]]   // pemisah , atau ; (dideteksi dari header), kutip, CRLF, BOM
func writeCSV(_ rows: [[String]]) -> String
enum ImportField: CaseIterable { case name, price, currency, idrEstimate, cycle, date, method, category, status, trialEnd, notes, cancelURL }
struct RowError { var line: Int; var reason: String }
struct ImportResult { var subscriptions: [SubscriptionInfo]; var errors: [RowError] }
func guessMapping(header: [String]) -> [ImportField: Int]   // nama kolom Indonesia dan Inggris
func importRows(_ rows: [[String]], mapping: [ImportField: Int], today: Date, calendar: Calendar) -> ImportResult
func exportRows(_ subs: [SubscriptionInfo]) -> [[String]]
func parseAmount(_ text: String) -> Decimal?
```

Aturan:
- `parseAmount`: buang simbol/kode mata uang. Jika ada `.` dan `,`, pemisah paling kanan adalah desimal. Jika hanya satu jenis: diikuti tepat 3 digit = ribuan, selain itu desimal. Negatif atau kosong = nil.
- Tanggal: `yyyy-MM-dd`, `dd/MM/yyyy`, `d MMM yyyy` (id dan en), atau angka 1–31 (tanggal dalam bulan; acuan = bulan terdekat mulai `today` yang punya tanggal itu).
- Siklus: `mingguan/weekly`, `bulanan/monthly`, `tahunan/yearly`, `N bulan`; kosong = bulanan.
- Wajib: nama, harga, tanggal. `method` hanya membawa nama (`kind .other`).
- Export memakai header `nama,harga,mata_uang,perkiraan_idr,siklus,tanggal,metode,kategori,status,trial_berakhir,catatan,link_berhenti`.

- [ ] **Step 1: Test gagal.**
  - `parseAmount`: `"Rp 186.000"`→186000, `"186,000"`→186000, `"9.99"`→9.99, `"Rp186.000,00"`→186000, `"-5"`→nil, `""`→nil.
  - `"01/02/2027"` → 1 Feb 2027.
  - `parseCSV("a;\"b;c\"\r\n")` → `[["a","b;c"]]`.
  - 3 baris data, baris kedua harganya kosong → 2 langganan, 1 error dengan `line == 3`.
  - Round trip: `importRows(parseCSV(writeCSV(exportRows(x))))` menghasilkan field yang sama (kecuali `id`, `kind` metode).
- [ ] **Step 2:** `swift test` → gagal.
- [ ] **Step 3:** Implementasi.
- [ ] **Step 4:** `swift test` → PASS. Commit `feat: add CSV import and export`.

### Task 5: App, penyimpanan, dan pengelolaan langganan

**Files:** Modify `Package.swift`; create `Sources/SubscriptionManager/{App,Persistence}.swift`, `Views/{MainView,SubscriptionListView,SubscriptionForm,PaymentMethodsView}.swift`, `Resources/Info.plist`, `scripts/build-app.sh`, `Tests/SubscriptionManagerTests/PersistenceTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:

```swift
@Model final class PaymentMethodRecord   // id, name, kind; relasi subscriptions dengan deleteRule .nullify
@Model final class SubscriptionRecord    // field sama dengan SubscriptionInfo; method: PaymentMethodRecord?
extension SubscriptionRecord { var info: SubscriptionInfo; func apply(_ info: SubscriptionInfo, method: PaymentMethodRecord?) }
func makeContainer(inMemory: Bool) throws -> ModelContainer
```

- [ ] **Step 1: Test gagal** (container in-memory): `apply` lalu `info` mengembalikan nilai yang sama; menghapus metode yang dipakai menyisakan langganan dengan `method == nil`.
- [ ] **Step 2:** `swift test` → gagal. **Step 3:** Implementasi model. **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Buat UI: daftar dengan cari, urut (nama, harga, tagihan berikutnya), filter status; form tambah/ubah (nama wajib, harga > 0, tanggal akhir trial wajib bila status trial, perkiraan Rp hanya bila mata uang bukan IDR); hapus dengan konfirmasi; kelola metode bayar.
- [ ] **Step 6:** `Info.plist`: `CFBundleIdentifier dev.subscriptionmanager.app`, `LSMinimumSystemVersion 14.0`. `build-app.sh`: `swift build -c release`, susun `build/SubscriptionManager.app`, `codesign --force --sign -`.
- [ ] **Step 7:** `./scripts/build-app.sh && open build/SubscriptionManager.app`. Tambah, ubah, hapus satu langganan; tutup dan buka lagi, data tetap ada.
- [ ] **Step 8:** Commit `feat: add app shell and subscription management`.

### Task 6: Ringkasan dan menu bar

**Files:** Create `Views/SummaryView.swift`, `Views/MenuBarView.swift`; modify `App.swift`, `MainView.swift`

**Interfaces:** Consumes Task 2 (`charges` dari hari ini s/d +7, `needsByMethod`, `monthlyTotals`, `yearlyTotals`). Scene: `MenuBarExtra(.window)` dan `Window(id: "main")`.

- [ ] **Step 1:** Ringkasan: total per bulan, per tahun, kebutuhan per kartu 7 hari.
- [ ] **Step 2:** Menu bar sesuai sketsa di spec: "Perlu disiapkan (7 hari)", "Berikutnya" (5 tagihan), "+ Tambah", "Buka app", "Keluar". Keadaan kosong: "Tidak ada tagihan 7 hari ke depan".
- [ ] **Step 3:** Build, buka, cocokkan angka dengan 3 data rekaan di metode yang sama. Commit `feat: add summary and menu bar`.

### Task 7: Notifikasi dan pengaturan

**Files:** Create `NotificationScheduler.swift`, `Views/SettingsView.swift`; modify `App.swift`

**Interfaces:**
- Consumes: `planReminders`.
- Produces: `@MainActor @Observable final class NotificationScheduler { private(set) var denied: Bool; func reschedule(_ subs: [SubscriptionInfo], hour: Int) async }`

- [ ] **Step 1:** `reschedule`: minta izin, `removeAllPendingNotificationRequests`, pasang `UNCalendarNotificationTrigger` per `Reminder`. Tidak melakukan apa pun bila `Bundle.main.bundleIdentifier == nil`.
- [ ] **Step 2:** Panggil saat app dibuka, setiap `ModelContext.didSave`, saat jam pengingat berubah, dan saat Mac bangun (`NSWorkspace.didWakeNotification`).
- [ ] **Step 3:** Pengaturan: jam pengingat (default 9), "Buka saat login" (`SMAppService.mainApp`, default mati), tombol "Kirim notifikasi uji" (5 detik). Banner di jendela utama bila `denied`.
- [ ] **Step 4:** Build, buka, tekan notifikasi uji → muncul. Cek juga dengan izin dimatikan → banner muncul. Commit `feat: schedule local reminders`.

### Task 8: Layar import/export

**Files:** Create `Views/ImportView.swift`; modify `SettingsView.swift`

**Interfaces:** Consumes Task 4 dan `apply` dari Task 5.

- [ ] **Step 1:** Pilih file → cocokkan kolom (awal dari `guessMapping`) → pratinjau jumlah berhasil dan daftar error per baris → "Impor". Metode dicocokkan berdasarkan nama tanpa beda huruf besar; yang belum ada dibuat. Langganan dengan nama sama ditandai "sudah ada" dan default tidak diimpor.
- [ ] **Step 2:** Export lewat save panel.
- [ ] **Step 3:** Build, impor `samples/contoh.csv` (buat di task ini, sertakan 1 baris rusak), lalu export. Commit `feat: add import and export screens`.

### Task 9: README dan lisensi

**Files:** Create `README.md`, `LICENSE`

- [ ] **Step 1:** README: fungsi, syarat, `swift test`, `./scripts/build-app.sh`, batasan (tidak ada notifikasi saat Mac mati; app hasil unduhan belum dinotarisasi). LICENSE MIT dengan "Copyright (c) 2026 Subscription Manager contributors".
- [ ] **Step 2:** Dari clone bersih: `swift test` dan `./scripts/build-app.sh` sukses. Commit `docs: add README and license`.
