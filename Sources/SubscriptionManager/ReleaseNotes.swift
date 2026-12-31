import Foundation

/// What changed, newest first. Add to the top entry (or add a new day) along with each user-visible change.
struct ReleaseNote {
    struct Line {
        let id: String
        let en: String
    }

    /// yyyy-MM-dd
    let date: String
    let version: String
    let features: [Line]
    let fixes: [Line]
}

let releaseNotes = [
    ReleaseNote(date: "2026-12-31", version: "0.5.1", features: [], fixes: [
        .init(id: "Bar gulir di Pengaturan sekarang di tepi kanan jendela.", en: "The scroll bar in Settings is now at the window's right edge."),
        .init(id: "Baris Pengaturan dirapikan dan dikelompokkan ulang.", en: "Settings rows are aligned and regrouped."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.5.0", features: [
        .init(id: "Salah tekan Lewati bisa langsung diurungkan.", en: "Undo a skip right after you make it."),
        .init(id: "Tagihan terlewat di menu bar Mac juga bisa dilewati.", en: "Overdue charges in the Mac menu bar can be skipped too."),
        .init(id: "Pintasan di iPhone, untuk Shortcuts dan Siri: tagihan 7 hari ke depan dan biaya bulanan.", en: "Shortcuts on iPhone, for Shortcuts and Siri: what is due in 7 days and your monthly cost."),
    ], fixes: []),
    ReleaseNote(date: "2026-12-31", version: "0.4.0", features: [
        .init(id: "Lewati tagihan yang tidak pernah ditagih, tanpa memotong saldo. Bisa dikembalikan dari form langganan.", en: "Skip a charge that was never billed, without touching the balance. Bring it back from the subscription's form."),
    ], fixes: [
        .init(id: "Centang cicilan yang pernah dijeda ikut pindah saat tanggal tagih diubah.", en: "Ticks on a once-paused installment follow a changed billing date."),
        .init(id: "Cicilan yang dijeda atau dihentikan menampilkan jumlah pembayaran yang benar.", en: "A paused or stopped installment shows the right payment count."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.3.4", features: [], fixes: [
        .init(id: "Bulan jeda tidak lagi menghabiskan jatah pembayaran cicilan.", en: "Paused months no longer use up a fixed number of payments."),
        .init(id: "Tagihan yang jatuh tempo sebelum dijeda atau dihentikan tetap tampil sampai dibayar.", en: "What fell due before a pause or stop stays listed until paid."),
        .init(id: "Anggaran memberi tahu mata uang yang belum punya kurs.", en: "The budget says which currencies have no rate yet."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.3.3", features: [], fixes: [
        .init(id: "Widget memberi tahu tagihan yang belum punya kurs, jadi totalnya tidak diam-diam kurang.", en: "The widget says when a charge has no rate, so its total is not silently short."),
        .init(id: "iPhone tetap mengenali event kalendernya setelah app dipasang ulang.", en: "The iPhone still knows its own calendar events after a reinstall."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.3.2", features: [], fixes: [
        .init(id: "Memulihkan backup lama tidak lagi menghapus catatan jeda dan harga lama.", en: "Restoring an older backup no longer drops pauses and earlier prices."),
        .init(id: "Utang patungan dalam mata uang berbeda tidak lagi dijumlahkan jadi satu.", en: "Shared debts in different currencies are no longer added together."),
        .init(id: "Memulihkan setelah tanggal tagih diubah tidak mencatat lunas dua kali.", en: "Restoring after a billing date change no longer records a payment twice."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.3.1", features: [
        .init(id: "Saat harga diubah, tagihan lama bisa tetap memakai harga lama.", en: "When a price changes, earlier charges can keep the old one."),
        .init(id: "Backup ikut membawa pengaturan.", en: "Backups now carry your settings."),
        .init(id: "iPhone bisa memulihkan backup otomatis harian.", en: "The iPhone can restore its daily automatic backups."),
    ], fixes: [
        .init(id: "Bulan selama dijeda atau berhenti tidak lagi dianggap terlewat.", en: "Months spent paused or stopped are no longer overdue."),
        .init(id: "Centang lunas ikut pindah saat tanggal tagih diubah.", en: "Paid ticks follow a changed billing date."),
        .init(id: "Memulihkan backup lama tidak menghapus centang yang lebih baru.", en: "Restoring an older backup keeps newer ticks."),
        .init(id: "Sinkron kalender hanya mengganti acara buatan perangkat itu.", en: "Calendar sync only replaces that device's own events."),
        .init(id: "Widget dan pengingat langsung memakai kurs baru.", en: "The widget and reminders use new rates at once."),
        .init(id: "Logo yang gagal diunduh dicoba lagi.", en: "A logo that failed to download is tried again."),
    ]),
    ReleaseNote(date: "2026-12-31", version: "0.3.0", features: [
        .init(id: "Versi iPhone, dipasang lewat Xcode. Data dipindah dengan file backup.", en: "An iPhone version, installed with Xcode. Data moves with a backup file."),
        .init(id: "Widget dan sinkron kalender di iPhone.", en: "A widget and calendar sync on the iPhone."),
        .init(id: "Hapus banyak sekaligus di iPhone.", en: "Delete several at once on the iPhone."),
    ], fixes: []),
    ReleaseNote(date: "2026-12-31", version: "0.2.0", features: [
        .init(id: "Logo untuk iCloud+, Adobe, dan GitHub Copilot tanpa unduhan.", en: "Marks for iCloud+, Adobe and GitHub Copilot without downloading."),
        .init(id: "Yang dihapus bisa diurungkan, atau dipulihkan 30 hari dari Baru dihapus.", en: "Undo a deletion, or restore it for 30 days from Recently deleted."),
        .init(id: "Backup otomatis harian, 7 terakhir disimpan.", en: "A daily automatic backup; the last 7 are kept."),
        .init(id: "Logo pilihan sendiri ikut masuk backup.", en: "Your own logos are included in backups."),
        .init(id: "Hapus banyak langganan atau metode pembayaran sekaligus.", en: "Delete several subscriptions or payment methods at once."),
        .init(id: "Pilihan bentuk grafik dan rentang 6 atau 12 bulan di Riwayat.", en: "Chart styles and a 6 or 12 month range in History."),
        .init(id: "Sapaan dengan nama panggilan, tanggal, dan jam di Ringkasan.", en: "A greeting with your nickname, the date and time in Summary."),
        .init(id: "Patungan bisa sebagai yang bayar tagihan atau yang ikut patungan.", en: "In a shared account, you can be the one who pays or one who chips in."),
        .init(id: "Jaringan kartu Visa atau Mastercard pada metode pembayaran.", en: "Visa or Mastercard on a payment method."),
        .init(id: "Halaman \"Yang baru\" ini.", en: "This \"What's new\" page."),
        .init(id: "Daftar langganan dikelompokkan: Patungan dan Pribadi.", en: "The list is grouped into Shared and Personal."),
        .init(id: "Pakai gambar sendiri sebagai logo layanan.", en: "Use your own picture as a service's logo."),
        .init(id: "Logo sendiri juga untuk metode pembayaran.", en: "Your own picture on a payment method too."),
        .init(id: "Tipe langganan: Recurring, Fixed (berjangka), dan One-time.", en: "Subscription types: recurring, fixed-term and one-time."),
        .init(id: "Pilihan free trial di form langganan.", en: "A free trial switch in the subscription form."),
        .init(id: "Sinkron tagihan ke kalender, lengkap dengan waktu sinkron terakhir.", en: "Copy charges to a calendar, with the last sync time."),
        .init(id: "Widget desktop berisi tagihan terdekat.", en: "A desktop widget with upcoming charges."),
        .init(id: "Patungan: siapa ikut, berapa per orang, dan siapa sudah bayar.", en: "Shared accounts: who joins, each share, and who has paid."),
        .init(id: "Label akun untuk layanan yang sama lebih dari satu.", en: "Account labels for services you have more than once."),
        .init(id: "Kategori, anggaran bulanan, dan pertanyaan \"masih dipakai?\".", en: "Categories, a monthly budget and a \"still using it?\" check."),
        .init(id: "Riwayat pembayaran dan biaya per kategori.", en: "Payment history and cost by category."),
        .init(id: "Backup dan pulihkan semua data dalam satu file.", en: "Back up and restore everything as one file."),
        .init(id: "Peringatan saldo metode bayar tidak cukup.", en: "A warning when a method's balance will not cover its charges."),
        .init(id: "Tombol \"sudah dibayar\" di notifikasi, dan pengingat di hari H.", en: "A paid button on reminders, and a same-day reminder."),
    ], fixes: [
        .init(id: "Daftar kalender tujuan tidak lagi menawarkan akun yang hanya bisa dibaca.", en: "The calendar list no longer offers read-only accounts."),
        .init(id: "Ruang kosong di halaman Baru dihapus dihilangkan.", en: "No more empty space in Recently deleted."),
        .init(id: "Ikon app dan ikon menu bar baru.", en: "New app icon and menu bar icon."),
        .init(id: "Halaman metode pembayaran dirapikan.", en: "A tidier payment methods page."),
        .init(id: "Tambah dan ubah metode pembayaran lewat form seperti langganan.", en: "Payment methods are added and edited in a form, like subscriptions."),
        .init(id: "Susunan Ringkasan dirapikan.", en: "A tidier Summary layout."),
        .init(id: "Halaman Riwayat dirapikan.", en: "A tidier History page."),
        .init(id: "Ikon di menu Ubah dan Hapus.", en: "Icons in the Edit and Delete menu."),
        .init(id: "Ikon di tiap baris Pengaturan.", en: "Icons on every row in Settings."),
        .init(id: "Pemilih tanggal lebih lega.", en: "A roomier date picker."),
        .init(id: "Pengaturan disusun ulang dengan penjelasan singkat.", en: "Settings reorganised with short explanations."),
        .init(id: "Tanggal tidak bergeser saat zona waktu berubah.", en: "Dates no longer shift when the time zone changes."),
        .init(id: "Ekspor dan impor CSV lebih lengkap.", en: "Fuller CSV export and import."),
        .init(id: "Muncul peringatan kalau data gagal dibuka atau disimpan.", en: "A warning when data cannot be opened or saved."),
    ]),
    ReleaseNote(date: "2026-12-30", version: "0.1.0", features: [
        .init(id: "Versi pertama: langganan, metode bayar, ringkasan, menu bar, dan pengingat.", en: "First version: subscriptions, payment methods, summary, menu bar and reminders."),
        .init(id: "Impor dan ekspor CSV.", en: "CSV import and export."),
        .init(id: "Bahasa Indonesia dan Inggris.", en: "Indonesian and English."),
        .init(id: "Pilihan layanan dengan logo, serta logo bank dan dompet.", en: "A service picker with logos, plus bank and wallet logos."),
        .init(id: "Mata uang utama dengan kurs otomatis.", en: "A default currency with automatic exchange rates."),
        .init(id: "Kalender bulanan tagihan.", en: "A monthly calendar of charges."),
        .init(id: "Centang tagihan yang sudah dibayar.", en: "Tick off paid charges."),
    ], fixes: [
        .init(id: "Perapian tampilan ala macOS.", en: "A tidier, more Mac-like interface."),
        .init(id: "Baris baru tidak lagi menumpuk di daftar.", en: "New rows no longer overlap in the list."),
        .init(id: "Pembacaan nominal dan impor CSV diperbaiki.", en: "Fixed amount parsing and CSV import."),
    ]),
]
