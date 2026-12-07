-- ============================================================================
-- MIGRATION 0004: PERSISTENSI FOTO KENDARAAN & FOTO PROFIL DI SUPABASE
-- Menyimpan foto kendaraan (`vehicles.photo_base64`) & foto profil (`profiles.profile_photo_base64`)
-- agar foto tetap tersimpan permanen lintas sesi / setelah aplikasi ditutup & dibuka ulang.
-- ============================================================================

ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS photo_base64 TEXT,
  ADD COLUMN IF NOT EXISTS is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS profile_photo_base64 TEXT;
