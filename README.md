# PARVE — Parkir & Valet Digital

> **Parkir tenang. Pergi tanpa repot.**

**PARVE** adalah ekosistem layanan **Parkir & Valet Digital** terintegrasi yang menghubungkan tiga aktor utama — **Pengguna (User App)**, **Petugas Valet (Petugas App)**, dan **Administrator (Admin Web Dashboard)** — secara *real-time* melalui satu backend cloud **Supabase (PostgreSQL)**.

---

## Arsitektur Sistem

```mermaid
flowchart TB
  subgraph Clients["Frontend Clients"]
    U["Aplikasi User (Flutter / Dart)<br/>branch: user"]
    P["Aplikasi Petugas Valet (Flutter / Dart)<br/>branch: petugas"]
    A["Admin Web Dashboard (HTML5 / CSS3 / JS ES6+)<br/>branch: admin-website"]
  end

  subgraph Backend["Backend & Database (Supabase Cloud)"]
    API["PostgREST API & RPC"]
    RT["Supabase Realtime (WebSocket)"]
    DB[("PostgreSQL 15+<br/>8 Tabel Terpadu + Triggers + Views + RLS")]
  end

  U <-->|supabase ^2.16.5| API
  P <-->|supabase_flutter ^2.18.3| API
  P <-->|Live Subscription| RT
  A <-->|Native Fetch PostgREST| API
  API <--> DB
  RT <--> DB
```

---

## Tech Stack

### 1. Frontend

| Aktor / Modul | Branch | Framework & Bahasa | Library / Teknologi Utama | Fitur Inti |
|---|---|---|---|---|
| **Aplikasi User** | `user` | **Flutter** (Material 3) & **Dart** (`^3.13.4`) | `supabase ^2.16.5`, `image_picker ^1.1.2`, `cupertino_icons ^1.0.8`, `ValueNotifier` (`AuthStore`) | Pemesanan valet, pilih jam kedatangan bebas & durasi prabayar, countdown tiket aktif, notifikasi sisa ≤ 30 menit, **Extend Waktu**, biaya akumulasi overtime, proteksi 1 mobil 1 tiket aktif (+ multi-mobil bersamaan), Dompet PARVE & Midtrans Sandbox |
| **Aplikasi Petugas** | `petugas` | **Flutter** (Material 3) & **Dart** (`^3.13.4`) | `supabase_flutter ^2.18.3`, `mobile_scanner ^7.4.2`, `cupertino_icons ^1.0.8`, font lokal **Plus Jakarta Sans** | Autentikasi petugas valet, scan kamera tiket/kendaraan, antrean drop-off & penempatan slot parkir, countdown & peringatan waktu habis, notifikasi penjemputan ke lobi, serah terima kunci |
| **Website Admin** | `admin-website` | **HTML5**, **CSS3** (Custom Properties Light/Dark Theme), **Vanilla JavaScript ES6+** | Native `Fetch API` PostgREST Client (tanpa bundler/CDN eksternal), `localStorage` cache, real-time polling | Ringkasan operasional, monitoring tiket & stopwatch/countdown real-time, okupansi 5 mall, ledger transaksi & top-up dompet, data pengguna & kendaraan, pengaturan tarif global & daftar petugas |

---

### 2. Backend & Database

| Komponen | Teknologi | Peran di Sistem PARVE |
|---|---|---|
| **Database & BaaS** | **Supabase** (**PostgreSQL 15+**) | Satu basis data cloud terpusat yang digunakan bersama secara *real-time* oleh User App, Petugas App, dan Admin Web |
| **REST & RPC Layer** | **PostgREST** & **PL/pgSQL RPC** | Endpoint REST otomatis (`/rest/v1/...`) dan stored procedure atomik `public.extend_parking_ticket(...)` dengan `FOR UPDATE` lock untuk mencegah *race condition* saat perpanjangan waktu |
| **Sinkronisasi Live** | **Supabase Realtime** | Publikasi `supabase_realtime` aktif pada seluruh tabel operasional agar perubahan status tiket, extend waktu, dan slot mall tersinkronisasi lintas aktor |
| **Database Triggers** | **PL/pgSQL Triggers** | `trg_tickets_sync_time_fields` (menyelaraskan `parking_duration_minutes`, `expires_at`, dan `parking_expires_at` otomatis) serta `trg_tickets_sync_mall_occupancy` (menghitung ulang `malls.occupied_slots` secara atomik) |
| **Integritas & Performa** | **Constraints, Indexes & Views** | Partial Unique Index `uq_tickets_active_plate_per_user` (1 mobil maks 1 tiket aktif; mobil berbeda tetap bisa aktif bersamaan), `CHECK` constraints, index performa, serta view monitoring `v_active_tickets_monitor` |
| **Keamanan & Migrasi** | **Row Level Security (RLS)** & **SQL Migrations** | RLS aktif di seluruh tabel, enkripsi TLS/HTTPS, serta skrip migrasi idempotent terstruktur (`supabase/migrations/` & `supabase_schema.sql`) |

---

## Skema Tarif & Aturan Parkir

| Komponen Biaya | Tarif | Keterangan |
|---|---|---|
| **Layanan Valet** | `Rp35.000` | Dibayar di muka saat pemesanan |
| **Parkir Awal Prabayar** | `Rp5.000 / jam` | Dibayar di muka sesuai durasi yang dipilih user (contoh: 2 jam = `Rp10.000`, total awal `Rp45.000`) |
| **Extend Waktu** | `Rp15.000 / jam` | Perpanjangan durasi parkir sebelum/saat kuota berakhir melalui halaman **Extend Waktu** |
| **Biaya Akumulasi (Overtime)** | `Rp20.000 / jam` | Berlaku otomatis jika kuota waktu habis dan user **tidak** melakukan extend, dibayarkan saat pengambilan kendaraan |

**Aturan Operasional Kunci:**
- **Notifikasi Peringatan**: Sistem memberi peringatan otomatis ketika sisa waktu parkir **≤ 30 menit**.
- **Anti Tiket Ganda per Kendaraan**: Satu plat nomor hanya boleh memiliki **1 tiket aktif** dalam satu waktu; user tetap dapat memesan tiket di jam yang sama menggunakan **kendaraan lain** tanpa menimpa tiket aktif sebelumnya.
- **Standar Waktu**: Seluruh timestamp (`parking_started_at`, `expires_at`, `last_extended_at`) disimpan dalam format **UTC (`TIMESTAMPTZ`)**.

---

## Struktur Database Terpadu (8 Tabel Utama)

| Tabel | Fungsi |
|---|---|
| `public.profiles` | Data akun pengguna/petugas/admin serta saldo Dompet PARVE |
| `public.malls` | Daftar 5 mall resmi PARVE (`Summarecon Mall Bekasi`, `Grand Indonesia`, `PIM 2`, `Senayan City`, `Pacific Place Jakarta`) & okupansi slot |
| `public.vehicles` | Daftar kendaraan tersimpan milik masing-masing pengguna |
| `public.tickets` | Tiket valet aktif & riwayat (durasi prabayar, extend, `expires_at`, tarif, petugas, status penjemputan) |
| `public.ticket_extensions` | Audit ledger terpisah untuk setiap transaksi perpanjangan waktu (*Foreign Key* ke `tickets.ticket_code`) |
| `public.wallet_transactions` | Riwayat mutasi kredit/debit Dompet PARVE |
| `public.app_settings` | Konfigurasi tarif & ambang batas waktu global (singleton row) |
| `public.valet_officers` | Daftar petugas valet aktif beserta penempatan mall & shift |

---

## Struktur Branch Repository

| Branch | Deskripsi |
|---|---|
| `main` | Dokumentasi utama proyek (`README.md`) & referensi UI/UX PARVE |
| `user` | Source code **Aplikasi Mobile User** (Flutter) + skema & migrasi SQL terpadu (`supabase_schema.sql`, `supabase/migrations/`) |
| `petugas` | Source code **Aplikasi Mobile Petugas Valet** (Flutter) |
| `admin-website` | Source code **Website Admin Dashboard** (`admin_web/` — HTML, CSS, JS) |

---

## Cara Menjalankan Proyek

### 1. Setup Database Supabase (Satu Kali)
1. Buka **Supabase Dashboard → SQL Editor → New Query**.
2. Jalankan skrip idempotent `supabase_schema.sql` (tersedia di branch `user`, atau jalankan file berurutan di `supabase/migrations/`).

### 2. Aplikasi User (`branch: user`)
```bash
git checkout user
flutter pub get
flutter run -d chrome   # atau device Android/iOS
```

### 3. Aplikasi Petugas (`branch: petugas`)
```bash
git checkout petugas
flutter pub get
flutter run
```

### 4. Website Admin (`branch: admin-website`)
```bash
git checkout admin-website
# Buka admin_web/index.html menggunakan Live Server / static HTTP server lokal
```


kelompok 9 :
1. M. Faurel Al Farizi
2. Calvin Ananta Pratama
3. Fahmi Hartanto
4. Hamadah Hilmi
5. Ariel Zaidan
