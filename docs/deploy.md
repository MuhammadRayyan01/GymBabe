# Panduan Deploy GymBabe (Gratis — Backend + PostgreSQL + Web PWA)

Arsitektur yang digunakan (100% free tier, tanpa kartu kredit):
- **Backend Laravel + Database PostgreSQL:** [Render](https://render.com) menggunakan file `render.yaml`
- **Frontend Mobile Web / PWA:** **GitHub Pages** menggunakan `.github/workflows/deploy-web.yml`

---

## 1. Push Perubahan ke GitHub

Pastikan semua perubahan sudah di-commit dan di-push ke branch `main`:

```bash
cd /home/rayyan/GymBabe
git add -A
git commit -m "Resolve conflicts and add Render + GitHub Pages PWA deploy config"
git push origin main
```

---

## 2. Deploy Backend + PostgreSQL di Render (5 menit)

1. Buka [https://render.com](https://render.com) lalu daftar/masuk menggunakan **GitHub**.
2. Klik **New +** → pilih **Blueprint**.
3. Hubungkan repository `MuhammadRayyan01/GymBabe`.
4. Render akan otomatis membaca `render.yaml` dan membuat:
   - Database PostgreSQL (`gymbabe-db`)
   - Web Service Docker Laravel (`gymbabe-api`) lengkap dengan `APP_KEY`, `DB_URL`, dan migrasi database otomatis saat start.
5. Klik **Apply** dan tunggu build selesai (~3–5 menit).
6. Setelah status **Live**, salin URL service Anda, contoh:
   `https://gymbabe-api.onrender.com`
7. Cek health check dengan membuka:
   `https://gymbabe-api.onrender.com/up` (harus tampil halaman hijau `Application up`).

> **Catatan Free Tier Render:**
> - Server tidur otomatis setelah 15 menit tidak dipakai; request pertama setelah tidur butuh ~25–40 detik (timeout di Flutter sudah dinaikkan menjadi 45 detik).
> - Database PostgreSQL free tier Render berlaku 30 hari; jika dipakai jangka panjang, Anda cukup mengganti `DB_URL` ke database gratis permanen seperti **Neon.tech** atau **Supabase**.

---

## 3. Deploy Web / PWA di GitHub Pages (2 menit)

1. Buka repository GitHub Anda → **Settings** → **Pages**.
2. Pada **Build and deployment → Source**, pilih **GitHub Actions**.
3. (Disarankan) Set URL API default supaya pengguna tidak perlu mengetik manual di halaman login:
   - Buka **Settings** → **Secrets and variables** → **Actions** → tab **Variables**.
   - Klik **New repository variable**.
   - Name: `API_BASE_URL`
   - Value: `https://gymbabe-api.onrender.com/api` *(ganti sesuai URL Render Anda, pastikan diakhiri `/api`)*.
4. Buka tab **Actions** → pilih workflow **Deploy GymBabe Web PWA** → klik **Run workflow**.
5. Setelah selesai (~2 menit), aplikasi Anda live di:
   `https://muhammadrayyan01.github.io/GymBabe/`

---

## 4. Install sebagai Aplikasi di HP (PWA)

- **Android (Chrome):** Buka URL GitHub Pages → tekan menu `⋮` → pilih **Add to Home screen / Install app**.
- **iPhone (Safari):** Buka URL GitHub Pages → tekan tombol **Share** → pilih **Add to Home Screen**.

Buka aplikasi dari layar utama HP, lalu klik **Belum punya akun? Daftar** untuk membuat akun admin + gym pertama Anda.
