# Desain: Subscription Tracker untuk Mac (Fase 1)

Tanggal: 2026-12-30. Nama kerja: "Subscription Manager".
Tanda **[usul]** = diisi oleh Claude, belum kamu putuskan. Koreksi kalau tidak cocok.

## Latar belakang

Langganan sekarang dicatat di Google Sheet. Tiga masalahnya:

1. Tidak ada notifikasi sebelum tanggal tagih.
2. Sering lupa nama file catatannya.
3. Saldo kartu debit/kredit kurang saat ditagih.

Pemakai pertama adalah pembuatnya sendiri. Fase 1 lalu dirilis open source.

## Tujuan

- Diingatkan sebelum tagihan jatuh tempo.
- Semua langganan ada di satu tempat, terbuka dari menu bar.
- Tahu berapa uang yang harus disiapkan di tiap kartu dan kapan.
- Mencatat langganan baru terasa lebih mudah daripada di Sheet.

## Bukan tujuan (fase 1)

- Mencatat saldo atau menyambung ke bank.
- App iPhone, ekspor kalender, sinkronisasi cloud, akun.
- Import dari screenshot atau rekening koran.
- ~~Konversi kurs otomatis.~~ Diubah 2026-12-30 atas permintaan pengguna: kurs diambil otomatis dari Frankfurter dan bisa dimatikan.
- Menandai tagihan "sudah dibayar". **[usul]**

Gagal kalau: pengingat terlewat padahal Mac menyala, angka per kartu salah, atau mengisi data terasa lebih repot daripada Sheet.

## Keputusan teknis

- SwiftUI native, macOS 14 ke atas **[usul]**, Xcode 27.3.
- Data lokal dengan SwiftData **[usul]**. Tanpa server, tanpa telemetry.
- Notifikasi lokal lewat `UNUserNotificationCenter`.
- Lisensi MIT **[usul]**.

## Data

**Langganan:** nama, harga, mata uang (default IDR), siklus (mingguan, bulanan, tiap N bulan, tahunan), tanggal tagih acuan, metode bayar, kategori, status (aktif, trial, jeda, berhenti), tanggal trial berakhir, catatan, link untuk berhenti.

**Metode bayar:** nama bebas (misal "BCA Debit") dan jenis (debit, kredit, e-wallet, lainnya). App tidak pernah meminta atau menyimpan nomor kartu.

**Mata uang asing [usul]:** boleh isi "perkiraan dalam Rp" secara manual. Angka itu dipakai di total per kartu. Kalau kosong, nilainya ditampilkan terpisah dalam mata uang aslinya.

## Aturan

- Tanggal tagih berikutnya maju otomatis setelah lewat.
- Tagihan tanggal 29-31 jatuh di hari terakhir bulan yang lebih pendek, lalu kembali ke tanggal asal di bulan berikutnya.
- Status jeda dan berhenti tidak dihitung dan tidak diingatkan.
- Status trial diingatkan sebelum trial berakhir. Setelah itu dianggap aktif dan ditagih mulai tanggal berakhirnya trial. **[usul]**

## Pengingat

- H-7, H-3, H-1 pukul 09.00 **[usul]**.
- Tagihan di kartu yang sama pada tanggal yang sama digabung jadi satu notifikasi: "BCA Debit: siapkan Rp340.000 sebelum 5 Jan (Netflix, Spotify, iCloud)".
- Jadwal dibuat ulang setiap data berubah dan setiap app dibuka.
- Hanya pengingat terdekat yang dijadwalkan (maksimal 64) **[usul]**.
- Opsi "buka saat login" supaya jadwal selalu segar **[usul]**.
- Kalau izin notifikasi ditolak, app menampilkan peringatan.
- Batasan yang diterima: tidak ada notifikasi saat Mac mati, dan bisa terlewat saat Mac tidur.

## Layar

**Menu bar:** kebutuhan per kartu untuk 7 hari ke depan, daftar tagihan terdekat, tombol tambah dan buka app.

```
Perlu disiapkan (7 hari)
  BCA Debit       Rp340.000
  Jago Kredit     Rp 54.990
Berikutnya
  5 Jan  Netflix  Rp186.000
  5 Jan  Spotify  Rp 54.990
+ Tambah          Buka app
```

**Jendela utama:**
- Ringkasan: total per bulan, total per tahun, kebutuhan per kartu.
- Daftar langganan: cari, urutkan, filter status, tambah, ubah, hapus.
- Metode bayar.
- Pengaturan: waktu pengingat, buka saat login, import/export.

## Import dan export [usul]

- Import CSV (hasil download Google Sheet) dengan layar untuk mencocokkan kolom dan melihat pratinjau. Baris yang tidak terbaca ditampilkan, tidak dibuang diam-diam.
- Export CSV sebagai cadangan.

## Pendekatan yang dipertimbangkan

| Cara | Untung | Rugi |
|---|---|---|
| **SwiftUI (dipilih)** | Notif terjadwal jalan walau app ditutup, menu bar mudah, ringan | Hanya Mac |
| Tauri | Ringan, lintas platform | Notif terjadwal dan menu bar perlu kerja tambahan |
| Electron | Banyak contoh dan kontributor | Berat, app harus tetap berjalan |

Dipilih SwiftUI karena masalah utamanya notifikasi dan akses cepat di Mac.

Untuk pengingat dipilih notifikasi Mac saja. Ekspor kalender dan app iPhone ditunda.

Untuk saldo dipilih menampilkan jumlah yang harus disiapkan, tanpa mencatat saldo.

## Open source

- README berisi cara build dari source.
- Tidak ada data pribadi di repo; contoh data memakai data rekaan.
- File unduhan siap pakai tanpa peringatan Gatekeeper butuh Apple Developer Program (sekitar US$99/tahun). Bisa diputuskan saat rilis.

## Pengujian

Unit test untuk: perhitungan tanggal tagih berikutnya, total per kartu, total bulanan/tahunan, pemilihan jadwal pengingat, dan pembacaan CSV.

## Diserahkan ke pembuat

Struktur kode, ikon, warna, dan detail tata letak, mengikuti gaya standar macOS.
