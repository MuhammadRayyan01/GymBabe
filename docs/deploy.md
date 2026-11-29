# Panduan Deploy GymBabe (Gratis Tanpa Kartu Kredit)

- **Frontend Mobile Web / PWA:** **GitHub Pages** via `.github/workflows/deploy-web.yml`
- **Backend Laravel (Docker) + Database PostgreSQL:** **Railway** (atau **Neon + Hugging Face Spaces** jika Railway meminta kartu untuk akun GitHub baru)

---

## Opsi 1: Railway (Backend + PostgreSQL) — Paling Cepat

1. Buka [railway.com](https://railway.com) → **Login with GitHub** (Free Trial $5 + Free Plan $1/bln, tanpa kartu kredit).
2. Klik **New Project** → **Deploy from GitHub Repo** → pilih `MuhammadRayyan01/GymBabe`.
3. Di service backend:
   - **Settings → Root Directory**: isi `backend` (otomatis mendeteksi `backend/Dockerfile`).
   - **Settings → Networking → Generate Domain** (salin domain HTTPS-nya).
4. Tambahkan PostgreSQL di proyek yang sama: klik **+ Create → Database → Add PostgreSQL**.
5. Kembali ke service backend → tab **Variables**, tambahkan:
   - `APP_NAME` = `GymBabe`
   - `APP_ENV` = `production`
   - `APP_DEBUG` = `false`
   - `APP_KEY` = `gymbabe-secret-key-2026-random` *(otomatis dinormalisasi oleh `entrypoint.sh`)*
   - `DB_CONNECTION` = `pgsql`
   - `DB_URL` = `${{Postgres.DATABASE_URL}}`
   - `SESSION_DRIVER` = `database`
   - `CACHE_STORE` = `database`
   - `QUEUE_CONNECTION` = `sync`
   - `LOG_CHANNEL` = `stderr`
   - `CORS_ALLOWED_ORIGINS` = `*`
6. Setelah status **Active**, buka `https://<domain-railway-anda>/up` untuk memastikan backend menyala.

---

## Opsi 2: Neon (PostgreSQL) + Hugging Face Spaces (Docker Backend)

Tidak pernah meminta kartu kredit:
1. Buat PostgreSQL gratis permanen di [neon.tech](https://neon.tech) → salin **Connection String** (`postgresql://...`).
2. Buat Space baru di [huggingface.co](https://huggingface.co) → SDK **Docker (Blank)** → push isi folder `backend/` dan set Secrets/Variables:
   - `PORT=7860`, `APP_ENV=production`, `APP_DEBUG=false`, `APP_KEY=gymbabe-secret-key-2026-random`, `DB_CONNECTION=pgsql`, `DB_URL=<url-neon>`, `SESSION_DRIVER=database`, `CACHE_STORE=database`, `QUEUE_CONNECTION=sync`, `LOG_CHANNEL=stderr`, `CORS_ALLOWED_ORIGINS=*`.

---

## Deploy Web / PWA di GitHub Pages (Gratis, Tanpa Kartu Kredit)

1. Buka repository GitHub → **Settings → Pages**.
2. Pada **Source**, pilih **GitHub Actions**.
3. Buka **Settings → Secrets and variables → Actions → Variables** → klik **New repository variable**:
   - Name: `API_BASE_URL`
   - Value: `https://<domain-backend-anda>/api`
4. Buka tab **Actions** → pilih **Deploy GymBabe Web PWA** → klik **Run workflow**.
5. Setelah selesai, buka di HP: `https://muhammadrayyan01.github.io/GymBabe/`
   - **Android (Chrome):** menu `⋮` → **Install app / Add to Home screen**
   - **iPhone (Safari):** tombol **Share** → **Add to Home Screen**
