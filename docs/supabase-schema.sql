-- ============================================================================
-- GymBabe Cloud Database Schema for Supabase (PostgreSQL)
-- Jalankan seluruh script ini di Supabase Dashboard -> SQL Editor -> New Query
-- ============================================================================

-- 1. Tabel Kategori Keuangan
CREATE TABLE IF NOT EXISTS public.gymbabe_categories (
  id INTEGER PRIMARY KEY,
  direction TEXT NOT NULL CHECK (direction IN ('income', 'expense')),
  name TEXT NOT NULL,
  tracks_margin BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Seed 6 kategori default GymBabe
INSERT INTO public.gymbabe_categories (id, direction, name, tracks_margin)
VALUES
  (1, 'income', 'Membership', FALSE),
  (2, 'income', 'Penjualan Barang', TRUE),
  (3, 'income', 'Pemasukan Lain', FALSE),
  (7, 'expense', 'Peralatan', FALSE),
  (8, 'expense', 'Persediaan', FALSE),
  (10, 'expense', 'Pengeluaran Lain', FALSE)
ON CONFLICT (id) DO UPDATE SET
  direction = EXCLUDED.direction,
  name = EXCLUDED.name,
  tracks_margin = EXCLUDED.tracks_margin;

-- 2. Tabel Transaksi Keuangan & Membership (Multi-Device Sync)
CREATE TABLE IF NOT EXISTS public.gymbabe_entries (
  id TEXT PRIMARY KEY,
  gym_code TEXT NOT NULL DEFAULT 'default',
  direction TEXT NOT NULL CHECK (direction IN ('income', 'expense')),
  category_id INTEGER NOT NULL,
  category_name TEXT NOT NULL DEFAULT 'Lainnya',
  tracks_margin BOOLEAN NOT NULL DEFAULT FALSE,
  amount BIGINT NOT NULL CHECK (amount > 0),
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  voided_at TIMESTAMPTZ,
  payment_method TEXT NOT NULL DEFAULT 'cash'
    CHECK (payment_method IN ('cash', 'transfer', 'card', 'other')),
  member_type TEXT,
  member_ktp TEXT,
  description TEXT NOT NULL,
  reference TEXT,
  status TEXT NOT NULL DEFAULT 'posted' CHECK (status IN ('posted', 'void')),
  items JSONB NOT NULL DEFAULT '[]'::jsonb
);

-- Index untuk performa query cepat (filter periode, status, dan pencarian KTP/member)
CREATE INDEX IF NOT EXISTS idx_gymbabe_entries_gym_occurred
  ON public.gymbabe_entries (gym_code, occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_gymbabe_entries_status
  ON public.gymbabe_entries (gym_code, status);

CREATE INDEX IF NOT EXISTS idx_gymbabe_entries_member_ktp
  ON public.gymbabe_entries (gym_code, member_ktp)
  WHERE member_ktp IS NOT NULL AND member_ktp <> '';

-- Trigger otomatis memperbarui updated_at
CREATE OR REPLACE FUNCTION public.gymbabe_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_gymbabe_entries_updated_at ON public.gymbabe_entries;
CREATE TRIGGER trg_gymbabe_entries_updated_at
  BEFORE UPDATE ON public.gymbabe_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.gymbabe_set_updated_at();

-- 3. Table Grants & Row Level Security (RLS)
-- Mengizinkan akses aplikasi PWA GymBabe menggunakan Publishable / Anon Key.
-- Prinsip least-privilege untuk mode tanpa login saat ini:
--   * gymbabe_categories: read-only (SELECT) untuk anon, karena PWA hanya membaca kategori.
--   * gymbabe_entries   : SELECT, INSERT, UPDATE (tanpa DELETE fisik; pembatalan memakai status='void').
-- CATATAN KEAMANAN: Karena PWA berjalan di publik dengan anon/publishable key tanpa Supabase Auth,
-- siapa pun yang mengekstrak key dari bundle web dapat mengakses gymbabe_entries (termasuk member_ktp).
-- Untuk proteksi produksi yang ketat, aktifkan Supabase Auth dan batasi policy hanya ke role `authenticated`.
GRANT USAGE ON SCHEMA public TO anon, authenticated;

REVOKE ALL ON public.gymbabe_categories FROM anon, authenticated;
GRANT SELECT ON public.gymbabe_categories TO anon, authenticated;

REVOKE ALL ON public.gymbabe_entries FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.gymbabe_entries TO anon, authenticated;

ALTER TABLE public.gymbabe_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gymbabe_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "gymbabe_categories_read" ON public.gymbabe_categories;
DROP POLICY IF EXISTS "gymbabe_categories_write" ON public.gymbabe_categories;
CREATE POLICY "gymbabe_categories_read"
  ON public.gymbabe_categories
  FOR SELECT
  TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "gymbabe_entries_all" ON public.gymbabe_entries;
DROP POLICY IF EXISTS "gymbabe_entries_select" ON public.gymbabe_entries;
DROP POLICY IF EXISTS "gymbabe_entries_insert" ON public.gymbabe_entries;
DROP POLICY IF EXISTS "gymbabe_entries_update" ON public.gymbabe_entries;

CREATE POLICY "gymbabe_entries_select"
  ON public.gymbabe_entries
  FOR SELECT
  TO anon, authenticated
  USING (true);

CREATE POLICY "gymbabe_entries_insert"
  ON public.gymbabe_entries
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (true);

CREATE POLICY "gymbabe_entries_update"
  ON public.gymbabe_entries
  FOR UPDATE
  TO anon, authenticated
  USING (true)
  WITH CHECK (true);
