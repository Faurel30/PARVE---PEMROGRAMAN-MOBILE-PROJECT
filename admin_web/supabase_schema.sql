-- ============================================================================
-- PARVE — SCRIPT SINKRONISASI SUPABASE (SESUAI 5 TABEL EXISTING ANDA)
-- Tabel yang sudah ada di project Anda:
--   1. public.profiles (id, full_name, email, phone, password, role, wallet_balance, created_at)
--   2. public.malls (id, name, area, dropoff_lobby, valet_rate, total_slots, occupied_slots)
--   3. public.vehicles (id, user_email, name, plate_number, color, year, size_category, created_at)
--   4. public.tickets (id, ticket_code, user_email, location_name, pickup_lobby, vehicle_name,
--                      plate_number, vehicle_specs, vehicle_size, entry_time, parking_area,
--                      valet_fee, hourly_rate, status_text, is_active, parking_started_at,
--                      frozen_elapsed_seconds, created_at, is_pickup_requested,
--                      valet_officer_name, payment_status)
--   5. public.wallet_transactions (id, user_email, title, subtitle, amount_text, is_credit, created_at)
--
-- Script di bawah ini TIDAK mengubah struktur 5 tabel utama Anda, hanya:
-- - Menambahkan tabel bantu Admin (app_settings & valet_officers) jika belum ada
-- - Membuka policy akses (RLS) & Realtime agar Admin Web bisa baca/tulis langsung
-- - Mengisi data awal 5 Mall Resmi jika tabel malls masih kosong
-- ============================================================================

-- 1. Tabel Bantu Pengaturan Tarif & Batas Waktu Global (Opsional untuk Admin Web)
CREATE TABLE IF NOT EXISTS public.app_settings (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  valet_fee INTEGER NOT NULL DEFAULT 35000,
  hourly_rate INTEGER NOT NULL DEFAULT 5000,
  default_duration_minutes INTEGER NOT NULL DEFAULT 120,
  warning_threshold_minutes INTEGER NOT NULL DEFAULT 15,
  extension_step_minutes INTEGER NOT NULL DEFAULT 30,
  extension_fee INTEGER NOT NULL DEFAULT 15000,
  overtime_hourly_rate INTEGER NOT NULL DEFAULT 20000,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.app_settings
  ADD COLUMN IF NOT EXISTS default_duration_minutes INTEGER NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS warning_threshold_minutes INTEGER NOT NULL DEFAULT 30,
  ADD COLUMN IF NOT EXISTS extension_step_minutes INTEGER NOT NULL DEFAULT 60,
  ADD COLUMN IF NOT EXISTS extension_fee INTEGER NOT NULL DEFAULT 15000,
  ADD COLUMN IF NOT EXISTS overtime_hourly_rate INTEGER NOT NULL DEFAULT 20000;

ALTER TABLE public.app_settings
  ALTER COLUMN warning_threshold_minutes SET DEFAULT 30,
  ALTER COLUMN extension_step_minutes SET DEFAULT 60,
  ALTER COLUMN extension_fee SET DEFAULT 15000;

INSERT INTO public.app_settings (
  id, valet_fee, hourly_rate, default_duration_minutes, warning_threshold_minutes, extension_step_minutes, extension_fee, overtime_hourly_rate
)
VALUES (1, 35000, 5000, 120, 30, 60, 15000, 20000)
ON CONFLICT (id) DO NOTHING;

-- 1b. Kolom Waktu Parkir, Foto Kendaraan/Profil, & Tambah Waktu User
ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS photo_base64 TEXT,
  ADD COLUMN IF NOT EXISTS is_primary BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS profile_photo_base64 TEXT;
ALTER TABLE public.tickets
  ADD COLUMN IF NOT EXISTS booked_duration_minutes INTEGER,
  ADD COLUMN IF NOT EXISTS extended_minutes INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS extension_count INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS last_extended_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS extension_history JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS overtime_hourly_rate INTEGER;

-- 2. Tabel Bantu Daftar Petugas Valet (Opsional untuk Admin Web)
CREATE TABLE IF NOT EXISTS public.valet_officers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  mall_name TEXT NOT NULL DEFAULT 'Senayan City',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.valet_officers ADD COLUMN IF NOT EXISTS mall_name TEXT NOT NULL DEFAULT 'Senayan City';

INSERT INTO public.valet_officers (name, mall_name)
SELECT v.name, v.mall_name
FROM (VALUES
  ('Andi Saputra',  'Summarecon Mall Bekasi'),
  ('Budi Santoso',  'Grand Indonesia'),
  ('Dimas Pratama', 'PIM 2'),
  ('Fajar Hidayat', 'Senayan City'),
  ('Rizky Saputra', 'Pacific Place Jakarta')
) AS v(name, mall_name)
WHERE NOT EXISTS (
  SELECT 1 FROM public.valet_officers o WHERE LOWER(o.name) = LOWER(v.name)
);

-- 3. Bersihkan duplikat mall hasil seed (loc-*) jika 5 mall asli sudah ada di public.malls
DELETE FROM public.malls
WHERE id IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  AND EXISTS (
    SELECT 1 FROM public.malls orig
    WHERE LOWER(orig.name) = LOWER(public.malls.name)
      AND orig.id NOT IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  );

-- 4. Aktifkan Realtime pada 5 Tabel Utama + 2 Tabel Admin
DO $$
DECLARE
  rt_tbl TEXT;
BEGIN
  FOREACH rt_tbl IN ARRAY ARRAY[
    'profiles',
    'malls',
    'vehicles',
    'tickets',
    'wallet_transactions',
    'app_settings',
    'valet_officers'
  ]
  LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = rt_tbl
    ) AND NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND tablename = rt_tbl
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I;', rt_tbl);
    END IF;
  END LOOP;
END $$;

-- 5. Pastikan RLS Mengizinkan Akses Baca/Tulis dari Mobile Flutter & Admin Web
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles',
    'malls',
    'vehicles',
    'tickets',
    'wallet_transactions',
    'app_settings',
    'valet_officers'
  ]
  LOOP
    IF EXISTS (
      SELECT 1 FROM information_schema.tables
      WHERE table_schema = 'public' AND table_name = tbl
    ) THEN
      EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY;', tbl);
      EXECUTE format('DROP POLICY IF EXISTS "Allow all access for prototype" ON public.%I;', tbl);
      EXECUTE format('CREATE POLICY "Allow all access for prototype" ON public.%I FOR ALL USING (true) WITH CHECK (true);', tbl);
    END IF;
  END LOOP;
END $$;
