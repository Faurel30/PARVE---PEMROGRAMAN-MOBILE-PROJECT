# PARVE Midtrans Snap Backend (Node.js)

Mini server perantara (tanpa perlu `npm install`) untuk menghubungkan aplikasi Flutter **PARVE** ke **Midtrans Snap Sandbox** secara aman dan bebas CORS.

## Cara Menjalankan

1. Daftar / login ke [Midtrans Sandbox Dashboard](https://dashboard.sandbox.midtrans.com).
2. Pastikan mode di pojok kiri atas adalah **Sandbox**.
3. Buka menu **Settings → Access Keys**, lalu salin **Server Key** (`SB-Mid-server-...`) dan **Client Key** (`SB-Mid-client-...`).
4. Buka file `midtrans_backend/.env` dan tempel kunci tersebut.
5. Jalankan server dari terminal PowerShell:
   ```powershell
   cd "C:\Users\ASUS\Documents\MATKUL\SEMS 5\PEMOB\Parve_Project\midtrans_backend"
   node server.js
   ```
6. Pastikan muncul status `Server Key : TERKONFIGURASI` di `http://localhost:3001`.
7. Untuk simulasi bayar (VA / QRIS / GoPay / ShopeePay), gunakan [simulator.sandbox.midtrans.com](https://simulator.sandbox.midtrans.com).
