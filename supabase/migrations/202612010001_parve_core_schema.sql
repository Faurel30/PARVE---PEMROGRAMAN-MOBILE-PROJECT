-- ============================================================================
-- MIGRATION 0001: PARVE CORE SCHEMA (Baseline Terpadu User, Petugas, Admin Web)
-- Standar: Idempotent (aman dijalankan berulang tanpa menghapus data existing)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. PROFILES (Akun User, Petugas, & Admin + Saldo Dompet PARVE)
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name TEXT NOT NULL DEFAULT 'Pengguna PARVE',
  email TEXT NOT NULL UNIQUE,
  phone TEXT DEFAULT '',
  password TEXT NOT NULL DEFAULT '',
  role TEXT NOT NULL DEFAULT 'user',
  wallet_balance BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS full_name TEXT,
  ADD COLUMN IF NOT EXISTS password TEXT DEFAULT '',
  ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'user',
  ADD COLUMN IF NOT EXISTS wallet_balance BIGINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- 2. MALLS (5 Lokasi Resmi Valet PARVE + Okupansi Slot Real-Time)
CREATE TABLE IF NOT EXISTS public.malls (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  area TEXT NOT NULL DEFAULT '-',
  dropoff_lobby TEXT NOT NULL DEFAULT 'Lobi Utama',
  valet_rate TEXT NOT NULL DEFAULT 'Rp35.000',
  total_slots INTEGER NOT NULL DEFAULT 15 CHECK (total_slots > 0),
  occupied_slots INTEGER NOT NULL DEFAULT 0 CHECK (occupied_slots >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.malls
  ADD COLUMN IF NOT EXISTS area TEXT NOT NULL DEFAULT '-',
  ADD COLUMN IF NOT EXISTS dropoff_lobby TEXT NOT NULL DEFAULT 'Lobi Utama',
  ADD COLUMN IF NOT EXISTS valet_rate TEXT NOT NULL DEFAULT 'Rp35.000',
  ADD COLUMN IF NOT EXISTS total_slots INTEGER NOT NULL DEFAULT 15,
  ADD COLUMN IF NOT EXISTS occupied_slots INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

INSERT INTO public.malls (id, name, area, dropoff_lobby, valet_rate, total_slots, occupied_slots)
VALUES
  ('smb',   'Summarecon Mall Bekasi', 'Bekasi Utara',             'The Downtown Walk • Lobi Utama',          'Rp35.000', 15, 0),
  ('gi',    'Grand Indonesia',        'Thamrin, Jakarta Pusat',   'East Mall • Lobi Rama',                   'Rp35.000', 15, 0),
  ('pim2',  'PIM 2',                  'Pondok Indah, Jakarta Selatan', 'North Skywalk • Lobi Utama PIM 2',   'Rp35.000', 15, 0),
  ('sency', 'Senayan City',           'Senayan, Jakarta Pusat',   'Main Lobby • Crystal Lagoon Drop-off',    'Rp35.000', 15, 0),
  ('pp',    'Pacific Place Jakarta',  'SCBD, Jakarta Selatan',    'North Lobby • Galeries Lafayette Drop-off','Rp35.000', 15, 0)
ON CONFLICT (name) DO NOTHING;

-- 3. VEHICLES (Kendaraan Tersimpan Milik Pengguna)
CREATE TABLE IF NOT EXISTS public.vehicles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_email TEXT NOT NULL,
  name TEXT NOT NULL,
  plate_number TEXT NOT NULL,
  color TEXT DEFAULT 'Putih',
  year TEXT DEFAULT '2024',
  size_category TEXT DEFAULT 'large',
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS size_category TEXT DEFAULT 'large',
  ADD COLUMN IF NOT EXISTS is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

-- 4. TICKETS (Tiket Valet Digital — Sumber Kebenaran Lintas Aktor)
CREATE TABLE IF NOT EXISTS public.tickets (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_code TEXT NOT NULL UNIQUE,
  user_email TEXT NOT NULL,
  location_name TEXT NOT NULL,
  pickup_lobby TEXT NOT NULL DEFAULT 'Lobi Utama',
  vehicle_name TEXT NOT NULL,
  plate_number TEXT NOT NULL,
  vehicle_specs TEXT DEFAULT '',
  vehicle_size TEXT DEFAULT 'large',
  entry_time TEXT DEFAULT '',
  parking_area TEXT DEFAULT 'B1 • Zona Valet A-01',
  valet_fee BIGINT NOT NULL DEFAULT 35000 CHECK (valet_fee >= 0),
  hourly_rate BIGINT NOT NULL DEFAULT 5000 CHECK (hourly_rate >= 0),
  status_text TEXT NOT NULL DEFAULT 'Terparkir aman',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  is_pickup_requested BOOLEAN NOT NULL DEFAULT FALSE,
  valet_officer_name TEXT NOT NULL DEFAULT 'Andi Saputra',
  payment_status TEXT NOT NULL DEFAULT 'Lunas',
  parking_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  frozen_elapsed_seconds INTEGER,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. WALLET_TRANSACTIONS (Ledger Mutasi Dompet PARVE)
CREATE TABLE IF NOT EXISTS public.wallet_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_email TEXT NOT NULL,
  title TEXT NOT NULL,
  subtitle TEXT DEFAULT '',
  amount_text TEXT NOT NULL DEFAULT 'Rp0',
  amount BIGINT NOT NULL DEFAULT 0,
  is_credit BOOLEAN NOT NULL DEFAULT FALSE,
  payment_method TEXT DEFAULT 'Dompet PARVE',
  ticket_code TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.wallet_transactions
  ADD COLUMN IF NOT EXISTS amount_text TEXT DEFAULT 'Rp0',
  ADD COLUMN IF NOT EXISTS amount BIGINT DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_credit BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS payment_method TEXT DEFAULT 'Dompet PARVE',
  ADD COLUMN IF NOT EXISTS ticket_code TEXT;

-- 6. APP_SETTINGS (Konfigurasi Tarif & Aturan Waktu Global — Singleton Row)
CREATE TABLE IF NOT EXISTS public.app_settings (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  valet_fee INTEGER NOT NULL DEFAULT 35000 CHECK (valet_fee >= 0),
  hourly_rate INTEGER NOT NULL DEFAULT 5000 CHECK (hourly_rate >= 0),
  default_duration_minutes INTEGER NOT NULL DEFAULT 120 CHECK (default_duration_minutes > 0),
  warning_threshold_minutes INTEGER NOT NULL DEFAULT 30 CHECK (warning_threshold_minutes > 0),
  extension_step_minutes INTEGER NOT NULL DEFAULT 60 CHECK (extension_step_minutes > 0),
  extension_fee INTEGER NOT NULL DEFAULT 15000 CHECK (extension_fee >= 0),
  overtime_hourly_rate INTEGER NOT NULL DEFAULT 20000 CHECK (overtime_hourly_rate >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. VALET_OFFICERS (Daftar Petugas Valet per Mall)
CREATE TABLE IF NOT EXISTS public.valet_officers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  mall_name TEXT NOT NULL DEFAULT 'Senayan City',
  shift TEXT NOT NULL DEFAULT 'Shift 08.00–16.00',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.valet_officers
  ADD COLUMN IF NOT EXISTS mall_name TEXT NOT NULL DEFAULT 'Senayan City',
  ADD COLUMN IF NOT EXISTS shift TEXT NOT NULL DEFAULT 'Shift 08.00–16.00',
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

INSERT INTO public.valet_officers (name, mall_name, shift)
SELECT v.name, v.mall_name, v.shift
FROM (VALUES
  ('Andi Saputra',  'Summarecon Mall Bekasi', 'Shift 08.00–22.00 WIB'),
  ('Budi Santoso',  'Grand Indonesia',        'Shift 08.00–22.00 WIB'),
  ('Dimas Pratama', 'PIM 2',                  'Shift 08.00–22.00 WIB'),
  ('Fajar Hidayat', 'Senayan City',           'Shift 08.00–22.00 WIB'),
  ('Rizky Saputra', 'Pacific Place Jakarta',  'Shift 08.00–22.00 WIB')
) AS v(name, mall_name, shift)
WHERE NOT EXISTS (
  SELECT 1 FROM public.valet_officers o WHERE LOWER(o.name) = LOWER(v.name)
);
