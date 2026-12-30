# Subscription Manager

App menu bar macOS untuk mencatat langganan, mengingatkan sebelum ditagih, dan menunjukkan uang yang perlu disiapkan di tiap kartu.

## Fitur

- Pengingat H-7, H-3, H-1, dan di hari tagihan (bisa dipilih), digabung per kartu dan tanggal.
- Isi saldo per metode bayar (opsional): app memperingatkan kalau tidak cukup untuk 30 hari ke depan, dan saldo berkurang saat tagihan dicentang.
- Trial yang sudah lewat otomatis jadi aktif.
- Tombol "Sudah dibayar" langsung di notifikasi.
- Riwayat pembayaran per bulan, grafik 6 bulan, dan biaya per kategori.
- Kategori otomatis dari nama layanan, anggaran bulanan, dan pertanyaan berkala "masih dipakai?".
- Backup dan pulihkan semua data lewat satu file JSON.
- Tagihan bulan sebelumnya yang belum dicentang tetap muncul sebagai "Terlewat".
- Kebutuhan per kartu untuk 7 hari ke depan di menu bar.
- Total per bulan dan per tahun, dalam satu mata uang utama.
- Kalender bulanan yang menandai tanggal tagihan.
- Centang tagihan yang sudah dibayar; yang sudah dicentang tidak dihitung lagi dan tidak diingatkan.
- Mata uang utama bisa dipilih; mata uang lain dikonversi otomatis.
- Impor dan ekspor CSV (misalnya dari Google Sheet). Contoh: `samples/contoh.csv`.
- Bahasa Indonesia atau English (Pengaturan > Bahasa).
- Data disimpan di Mac kamu (`~/Library/Application Support/SubscriptionManager`). Tanpa akun, server, atau telemetry. Nomor kartu tidak pernah diminta.
- Pilihan layanan umum, atau ketik sendiri. Logo diambil sekali dari App Store: hanya nama layanan, bank, atau dompet digital yang dikirim ke Apple (bukan nama panggilan metode bayarmu), dan bisa dimatikan di Pengaturan.

## Build

Butuh macOS 14 ke atas dan Xcode (Swift 6).

```bash
swift test
```

```bash
./scripts/build-app.sh
```

```bash
open build/SubscriptionManager.app
```

Pindahkan app ke folder Applications sebelum menyalakan "Buka saat login".

## Batasan

- Tidak ada notifikasi saat Mac mati, dan bisa terlewat saat Mac tidur.
- Hanya 64 pengingat terdekat yang dijadwalkan; buka app sesekali agar jadwalnya diperbarui.
- Kurs diambil dari [Frankfurter](https://frankfurter.dev) (acuan Bank Sentral Eropa), jadi hasil konversi hanya perkiraan; kurs kartu bisa berbeda. Tidak ada data kamu yang dikirim, dan bisa dimatikan di Pengaturan.
- App belum dinotarisasi Apple, jadi salinan hasil unduhan akan diperingatkan Gatekeeper. Build dari source untuk menghindarinya.

## Logo

Ikon di `Resources/Logos/` diambil dari App Store dan tetap milik pemilik merek masing-masing. Lisensi MIT tidak berlaku untuk ikon tersebut.
