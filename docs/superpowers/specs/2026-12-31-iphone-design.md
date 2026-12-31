# Rancangan: versi iPhone

## Tujuan

Melihat dan mencatat langganan dari iPhone, dengan hitungan yang sama persis dengan app Mac.

## Pendekatan yang dipertimbangkan

| Pendekatan | Untung | Rugi | Keputusan |
| --- | --- | --- | --- |
| SwiftUI native, kode dibagi dengan app Mac | Logika, model data, dan backup sama | Tampilan iPhone harus dibuat sendiri | **Dipilih** |
| Proyek iPhone terpisah dengan salinan kode | App Mac tidak disentuh | Dua salinan logika yang akan berbeda | Ditolak |
| Web app (PWA) | Tanpa sertifikat Apple | Logika ditulis ulang, pengingat lemah | Ditolak |

## Keputusan

- **Data:** pindah lewat file backup JSON (pilihan pemilik). Tidak ada sinkron otomatis, tidak ada server.
- **Pemasangan:** Apple ID gratis lewat Xcode (pilihan pemilik). Harus dipasang ulang tiap 7 hari.
- **Minimal iOS 17** (kebutuhan SwiftData).
- Bahasa Indonesia dan Inggris, seperti app Mac. Tanpa paket pihak ketiga.

## Susunan kode

- `SubscriptionCore` tetap apa adanya.
- Penyimpanan, backup, keadaan app, draf form, logo, dan jadwal notifikasi dipindah ke target bersama yang dipakai Mac dan iPhone. Bagian khusus platform (gambar, panel file, clipboard) dibedakan dengan `#if os`.
- Proyek Xcode di `iOS/` untuk app iPhone, memakai paket Swift ini.
- Perilaku app Mac tidak berubah. Semua tes lama harus tetap lulus.

## Layar

Tab bar di bawah:

1. **Ringkasan:** sapaan, total, saldo kurang, tagihan belum dibayar.
2. **Kalender:** bulan dengan logo, ketuk tanggal untuk melihat atau menambah.
3. **Langganan:** daftar Patungan dan Pribadi, geser untuk hapus, tombol tambah.
4. **Riwayat:** grafik dan biaya per kategori.
5. **Lainnya:** Metode Bayar, Pengaturan, backup dan pulihkan, impor dan ekspor CSV, Baru dihapus, Yang baru.

Pengingat memakai notifikasi lokal dengan tombol Sudah dibayar.

## Tahapan

1. Pisahkan kode bersama; app Mac tetap jalan dan lulus tes.
2. App iPhone jalan di simulator dengan Ringkasan, Langganan, tambah dan ubah.
3. Metode Bayar, Kalender, Riwayat.
4. Notifikasi, pengaturan, backup lewat app Files, CSV.
5. Pasang ke iPhone asli.

## Tidak dikerjakan sekarang

Sinkron iCloud, widget iPhone, sinkron kalender, App Store dan TestFlight, iPad khusus.

## Batasan yang perlu diketahui

- Memulihkan backup hanya menambah dan memperbarui. Yang dihapus di satu perangkat tidak ikut terhapus di perangkat lain.
- Kalau data diubah di dua perangkat, file yang dipulihkan menimpa perubahan pada catatan yang sama.
- iOS hanya menjadwalkan 64 pengingat; app perlu dibuka sesekali.

## Yang harus dipastikan di awal

Xcode 27.3 di Mac ini hanya menunjukkan runtime simulator iOS 26.5. Tahap 1 memastikan build iOS berhasil sebelum kerja lain.
