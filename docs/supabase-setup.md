# Panduan Setup Supabase Cloud untuk GymBabe PWA

GymBabe sekarang mendukung **sinkronisasi multi-perangkat (PC Resepsionis + HP Owner/Trainer)** langsung ke **Supabase Cloud** (gratis permanen di Free Tier, tanpa perlu Railway/Laravel lagi), lengkap dengan **IndexedDB Offline Cache + Antrean Sinkronisasi Otomatis**.

---

## Langkah 1: Buat Project Supabase (Gratis)
1. Buka [supabase.com](https://supabase.com) → Login (bisa dengan GitHub).
2. Klik **New Project** → beri nama `GymBabe`, pilih Region **Singapore (ap-southeast-1)**, buat password database, lalu klik **Create new project**.

## Langkah 2: Buat Tabel Database (1x Copy-Paste)
1. Di dashboard Supabase, buka menu **SQL Editor** → **New query**.
2. Buka file [docs/supabase-schema.sql](./supabase-schema.sql), salin seluruh isinya, tempel ke SQL Editor, lalu klik **Run**.
3. Pastikan muncul pesan **Success** (tabel `gymbabe_categories` dan `gymbabe_entries` siap dipakai).

## Langkah 3: Ambil URL & Anon / Publishable Key
1. Buka **Project Settings → API** (atau **API Keys**).
2. Salin dua nilai ini:
   - **Project URL**: contoh `https://abcdefghijklm.supabase.co`
   - **anon public / publishable key**: contoh `eyJhbGciOi...` atau `sb_publishable_...`

## Langkah 4: Hubungkan ke GymBabe PWA (Pilih Salah Satu atau Keduanya)

### Cara A — Otomatis untuk Semua Perangkat via GitHub Actions (Disarankan)
Agar setiap PC kasir dan HP owner yang membuka `https://muhammadrayyan01.github.io/GymBabe/` langsung terhubung ke Supabase tanpa input manual:
1. Buka repo GitHub `MuhammadRayyan01/GymBabe` → **Settings → Secrets and variables → Actions → Variables**.
2. Tambahkan 2 Repository Variables:
   - `SUPABASE_URL` = Project URL Supabase kamu
   - `SUPABASE_ANON_KEY` = Anon / Publishable Key Supabase kamu
   - *(Opsional)* `SUPABASE_GYM_CODE` = kode cabang/toko (default: `default`)
3. Buka tab **Actions → Deploy GymBabe Web PWA → Run workflow** (atau push commit baru).

### Cara B — Langsung dari Aplikasi (Tanpa Redeploy)
1. Buka `https://muhammadrayyan01.github.io/GymBabe/`.
2. Masuk ke menu **Cloud & Backup** → kartu **Supabase Cloud Sync** → klik **Konfigurasi Supabase**.
3. Tempel **Project URL** dan **Anon Key**, klik **Uji & Simpan**.
4. Aplikasi langsung menyinkronkan data lokal ke Supabase dan menarik data cloud ke IndexedDB!

---

## Cara Kerja Mode Offline & Multi-Perangkat
- **Online:** Setiap transaksi baru/pembatalan langsung muncul instan di layar (*Optimistic UI*), tersimpan di **IndexedDB**, dan dikirim ke Supabase di latar belakang.
- **Offline (Internet Mati):** Badge di header otomatis berubah menjadi kuning/merah **"Mode Offline - Menampilkan data terakhir"**. Semua data tetap bisa dibaca dari IndexedDB tanpa error. Transaksi baru yang dicatat saat offline disimpan di antrean lokal dan otomatis dikirim ke Supabase begitu internet kembali menyala.
