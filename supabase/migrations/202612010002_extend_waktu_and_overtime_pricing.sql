-- ============================================================================
-- MIGRATION 0002: EXTEND WAKTU (Rp15.000/jam), OVERTIME AKUMULASI (Rp20.000/jam),
--                 COUNTDOWN PRABAYAR, & AUDIT LEDGER PERPANJANGAN
-- Menyelaraskan User App + Petugas App + Admin Website dalam 1 skema terpadu
-- ============================================================================

-- 1. Perbarui konfigurasi global di public.app_settings
ALTER TABLE public.app_settings
  ADD COLUMN IF NOT EXISTS default_duration_minutes INTEGER NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS warning_threshold_minutes INTEGER NOT NULL DEFAULT 30,
  ADD COLUMN IF NOT EXISTS extension_step_minutes INTEGER NOT NULL DEFAULT 60,
  ADD COLUMN IF NOT EXISTS extension_fee INTEGER NOT NULL DEFAULT 15000,
  ADD COLUMN IF NOT EXISTS overtime_hourly_rate INTEGER NOT NULL DEFAULT 20000,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

ALTER TABLE public.app_settings
  ALTER COLUMN warning_threshold_minutes SET DEFAULT 30,
  ALTER COLUMN extension_step_minutes SET DEFAULT 60,
  ALTER COLUMN extension_fee SET DEFAULT 15000,
  ALTER COLUMN overtime_hourly_rate SET DEFAULT 20000;

INSERT INTO public.app_settings (
  id, valet_fee, hourly_rate, default_duration_minutes,
  warning_threshold_minutes, extension_step_minutes,
  extension_fee, overtime_hourly_rate
)
VALUES (1, 35000, 5000, 120, 30, 60, 15000, 20000)
ON CONFLICT (id) DO UPDATE SET
  valet_fee = EXCLUDED.valet_fee,
  hourly_rate = EXCLUDED.hourly_rate,
  warning_threshold_minutes = EXCLUDED.warning_threshold_minutes,
  extension_step_minutes = EXCLUDED.extension_step_minutes,
  extension_fee = EXCLUDED.extension_fee,
  overtime_hourly_rate = EXCLUDED.overtime_hourly_rate,
  updated_at = NOW();

-- 2. Tambah kolom durasi prabayar, extend waktu, & tarif akumulasi pada public.tickets
ALTER TABLE public.tickets
  ADD COLUMN IF NOT EXISTS is_pickup_requested BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS valet_officer_name TEXT NOT NULL DEFAULT 'Andi Saputra',
  ADD COLUMN IF NOT EXISTS payment_status TEXT NOT NULL DEFAULT 'Lunas',
  ADD COLUMN IF NOT EXISTS booked_duration_minutes INTEGER NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS extended_minutes INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS parking_duration_minutes INTEGER NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS extension_count INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS last_extended_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS parking_expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS extension_history JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS extend_hourly_rate BIGINT NOT NULL DEFAULT 15000,
  ADD COLUMN IF NOT EXISTS overtime_hourly_rate BIGINT NOT NULL DEFAULT 20000,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- Pastikan default tarif terbaru aktif untuk baris baru
ALTER TABLE public.tickets
  ALTER COLUMN extend_hourly_rate SET DEFAULT 15000,
  ALTER COLUMN overtime_hourly_rate SET DEFAULT 20000,
  ALTER COLUMN booked_duration_minutes SET DEFAULT 120,
  ALTER COLUMN parking_duration_minutes SET DEFAULT 120;

-- Backfill data tiket lama agar 100% konsisten dengan kolom baru
UPDATE public.tickets
SET
  booked_duration_minutes = COALESCE(NULLIF(booked_duration_minutes, 0), 120),
  extended_minutes = COALESCE(extended_minutes, 0),
  parking_duration_minutes = COALESCE(NULLIF(booked_duration_minutes, 0), 120) + COALESCE(extended_minutes, 0),
  extend_hourly_rate = COALESCE(NULLIF(extend_hourly_rate, 0), 15000),
  overtime_hourly_rate = COALESCE(NULLIF(overtime_hourly_rate, 0), 20000),
  expires_at = COALESCE(
    expires_at,
    COALESCE(parking_started_at, created_at, NOW())
      + ((COALESCE(NULLIF(booked_duration_minutes, 0), 120) + COALESCE(extended_minutes, 0)) || ' minutes')::INTERVAL
  ),
  parking_expires_at = COALESCE(
    parking_expires_at,
    expires_at,
    COALESCE(parking_started_at, created_at, NOW())
      + ((COALESCE(NULLIF(booked_duration_minutes, 0), 120) + COALESCE(extended_minutes, 0)) || ' minutes')::INTERVAL
  )
WHERE booked_duration_minutes IS NULL
   OR expires_at IS NULL
   OR parking_expires_at IS NULL
   OR parking_duration_minutes IS NULL
   OR extend_hourly_rate IS NULL
   OR overtime_hourly_rate IS NULL;

-- Pastikan kolom ticket_code memiliki unique constraint agar FK ticket_extensions selalu valid
CREATE UNIQUE INDEX IF NOT EXISTS uq_tickets_ticket_code ON public.tickets (ticket_code);

-- 3. Tabel Audit Ledger Perpanjangan Waktu (Normalized — Standar Industri)
--    Menyimpan setiap transaksi extend secara terpisah & teraudit (FK ke tickets)
CREATE TABLE IF NOT EXISTS public.ticket_extensions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_code TEXT NOT NULL REFERENCES public.tickets(ticket_code) ON DELETE CASCADE,
  user_email TEXT NOT NULL,
  added_minutes INTEGER NOT NULL CHECK (added_minutes > 0),
  rate_per_hour BIGINT NOT NULL DEFAULT 15000 CHECK (rate_per_hour >= 0),
  fee_amount BIGINT NOT NULL DEFAULT 0 CHECK (fee_amount >= 0),
  payment_method TEXT NOT NULL DEFAULT 'Dompet PARVE',
  source TEXT NOT NULL DEFAULT 'Aplikasi User',
  previous_expires_at TIMESTAMPTZ,
  new_expires_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
