# PARVE---PEMROGRAMAN-MOBILE-PROJECT
Repo untuk project pemrograman mobile & Admin Web PARVE (Parkir & Valet Digital).

## Pembaruan Admin Web (`admin_web/`)

### 1. Halaman `Tarif & Petugas` — Batas Waktu, Extend & Akumulasi
- **Pengaturan Tarif & Batas Waktu** (`admin_web/dashboard.html`, `admin_web/js/dashboard.js`):
  - **Batas Waktu Awal**: default `120` menit (2 jam).
  - **Mulai Expired Sebelum Habis**: default `15` menit sebelum batas waktu berakhir.
  - **Durasi Extend Waktu**: default `30` menit per perpanjangan.
  - **Biaya Extend Waktu**: default `Rp15.000` per extend.
  - **Biaya Akumulasi per Jam Jika Habis Waktu**: default `Rp20.000/jam` apabila waktu habis dan user tidak melakukan extend.
- **Pantauan Waktu Parkir & Tambah Waktu User**:
  - Menampilkan ringkasan tiket aktif, tiket masuk peringatan/akumulasi, dan tiket yang pernah extend.
  - Tabel pemantauan waktu masuk, batas waktu, stopwatch real-time, total biaya user, status waktu (`Waktu Aman`, `Mulai Expired`, `Masuk Akumulasi`, `Selesai`), tombol extend, dan daftar **Riwayat Tambah Waktu User**.

### 2. Perhitungan Biaya & Sinkronisasi Real-Time (`admin_web/js/store.js`)
- Menambahkan `getTicketTimeInfo()` dan `getTicketFeeBreakdown()` untuk menghitung sisa waktu, biaya dasar per jam, biaya extend (`Rp15.000`), serta biaya akumulasi keterlambatan (`Rp20.000/jam`) secara otomatis.
- Pembaruan setiap 1 detik di `tickRealTime()` dan deteksi sinkronisasi extend dari Supabase pada polling berkala.
- Penyelesaian tiket (`completeTicket()`) otomatis memasukkan biaya akumulasi jika tiket melewati batas waktu tanpa extend.

### 3. Penyesuaian Tampilan `Tiket & Valet Aktif` & `Ringkasan` (`admin_web/dashboard.html`, `admin_web/js/dashboard.js`, `admin_web/css/dashboard.css`)
- Menghapus badge `Habis Waktu` di dekat nama pelanggan serta menghapus teks rincian `2 jam...` / `Lewat...` di bawah stopwatch.
- Kolom **Durasi Parkir** hanya menampilkan stopwatch berjalan.
- Kolom **Status & Total Biaya** menampilkan badge status (seperti `Terparkir aman`) beserta **`Total Biaya`** user secara real-time di bawahnya (termasuk di daftar **Tiket Aktif Terbaru** pada halaman **Ringkasan**).
- Modal **Detail Tiket** menampilkan rincian durasi, batas waktu, biaya extend/akumulasi, tombol extend, serta riwayat tambah waktu.

### 4. Skema Supabase (`admin_web/supabase_schema.sql`)
- Menambahkan kolom pada `public.app_settings`: `default_duration_minutes`, `warning_threshold_minutes`, `extension_step_minutes`, `extension_fee` (default `15000`), dan `overtime_hourly_rate` (default `20000`).
- Menambahkan kolom pada `public.tickets`: `booked_duration_minutes`, `extended_minutes`, `extension_count`, `last_extended_at`, `expires_at`, `extension_history`, dan `overtime_hourly_rate`.

