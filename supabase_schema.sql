-- ============================================================================
-- PARVE UNIFIED SUPABASE SCHEMA & MIGRATION (ALL-IN-ONE IDEMPOTENT SCRIPT)
-- Menyatukan seluruh kebutuhan backend:
--   1. User App       (branch: user)
--   2. Petugas App    (branch: petugas)
--   3. Admin Website  (branch: admin-website)
--
-- Standar Industri PostgreSQL / Supabase:
--   - Idempotent (aman dijalankan ulang di SQL Editor tanpa menghapus data lama)
--   - Trigger otomatis sinkronisasi waktu lintas aktor (booked + extend -> expires_at)
--   - Trigger otomatis sinkronisasi okupansi slot mall (anti drift/race condition)
--   - Audit ledger terpisah untuk tiap perpanjangan waktu (ticket_extensions)
--   - Partial Unique Index: 1 mobil maks 1 tiket aktif (mobil beda tetap bisa bareng)
--   - Atomic RPC `extend_parking_ticket` + Monitoring View `v_active_tickets_monitor`
--   - Index performa + Realtime Publication + RLS aktif di semua tabel
--
-- Versi modular per-migrasi juga tersedia di folder: supabase/migrations/
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- BAGIAN 1: CORE TABLES (Baseline 7 Tabel Utama PARVE)
-- ============================================================================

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
  ADD COLUMN IF NOT EXISTS profile_photo_base64 TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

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
  ('smb',   'Summarecon Mall Bekasi', 'Bekasi Utara',                  'The Downtown Walk • Lobi Utama',          'Rp35.000', 15, 0),
  ('gi',    'Grand Indonesia',        'Thamrin, Jakarta Pusat',        'East Mall • Lobi Rama',                   'Rp35.000', 15, 0),
  ('pim2',  'PIM 2',                  'Pondok Indah, Jakarta Selatan', 'North Skywalk • Lobi Utama PIM 2',        'Rp35.000', 15, 0),
  ('sency', 'Senayan City',           'Senayan, Jakarta Pusat',        'Main Lobby • Crystal Lagoon Drop-off',    'Rp35.000', 15, 0),
  ('pp',    'Pacific Place Jakarta',  'SCBD, Jakarta Selatan',         'North Lobby • Galeries Lafayette Drop-off','Rp35.000', 15, 0)
ON CONFLICT (name) DO NOTHING;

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
  ADD COLUMN IF NOT EXISTS photo_base64 TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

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

-- ============================================================================
-- BAGIAN 2: EXTEND WAKTU (Rp15.000/jam), OVERTIME (Rp20.000/jam), & AUDIT LEDGER
-- ============================================================================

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

ALTER TABLE public.tickets
  ALTER COLUMN extend_hourly_rate SET DEFAULT 15000,
  ALTER COLUMN overtime_hourly_rate SET DEFAULT 20000,
  ALTER COLUMN booked_duration_minutes SET DEFAULT 120,
  ALTER COLUMN parking_duration_minutes SET DEFAULT 120;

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

CREATE UNIQUE INDEX IF NOT EXISTS uq_tickets_ticket_code ON public.tickets (ticket_code);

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

-- ============================================================================
-- BAGIAN 3: TRIGGERS, ATOMIC RPC, CONSTRAINTS, INDEXES, VIEW, REALTIME, & RLS
-- ============================================================================

CREATE OR REPLACE FUNCTION public.fn_sync_ticket_time_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_start TIMESTAMPTZ;
  v_booked INTEGER;
  v_extended INTEGER;
  v_total_minutes INTEGER;
  v_expires TIMESTAMPTZ;
  v_new_waiting BOOLEAN;
  v_old_waiting BOOLEAN;
BEGIN
  v_booked := GREATEST(COALESCE(NEW.booked_duration_minutes, 120), 1);
  v_extended := GREATEST(COALESCE(NEW.extended_minutes, 0), 0);
  v_total_minutes := v_booked + v_extended;

  v_new_waiting :=
    LOWER(COALESCE(NEW.status_text, '')) LIKE '%menunggu%'
    OR LOWER(COALESCE(NEW.parking_area, '')) LIKE '%menunggu%';

  v_old_waiting := TG_OP = 'UPDATE' AND (
    LOWER(COALESCE(OLD.status_text, '')) LIKE '%menunggu%'
    OR LOWER(COALESCE(OLD.parking_area, '')) LIKE '%menunggu%'
  );

  NEW.booked_duration_minutes := v_booked;
  NEW.extended_minutes := v_extended;
  NEW.parking_duration_minutes := v_total_minutes;
  NEW.extend_hourly_rate := COALESCE(NULLIF(NEW.extend_hourly_rate, 0), 15000);
  NEW.overtime_hourly_rate := COALESCE(NULLIF(NEW.overtime_hourly_rate, 0), 20000);
  NEW.updated_at := NOW();

  IF v_new_waiting THEN
    -- Masih antrean "Mau Diparkir": timer belum berjalan
    NEW.parking_started_at := COALESCE(NEW.parking_started_at, NOW());
    NEW.expires_at := NULL;
    NEW.parking_expires_at := NULL;
  ELSE
    -- Jika baru berpindah dari "Menunggu Parkir" -> "Terparkir aman", mulai timer tepat saat diparkirkan
    IF v_old_waiting THEN
      v_start := NOW();
    ELSE
      v_start := COALESCE(NEW.parking_started_at, NOW());
    END IF;
    v_expires := v_start + make_interval(mins => v_total_minutes);
    NEW.parking_started_at := v_start;
    NEW.expires_at := v_expires;
    NEW.parking_expires_at := v_expires;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tickets_sync_time_fields ON public.tickets;
CREATE TRIGGER trg_tickets_sync_time_fields
BEFORE INSERT OR UPDATE ON public.tickets
FOR EACH ROW
EXECUTE FUNCTION public.fn_sync_ticket_time_fields();

CREATE OR REPLACE FUNCTION public.fn_sync_mall_occupied_slots()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_mall TEXT;
  v_count INTEGER;
BEGIN
  FOR v_mall IN
    SELECT DISTINCT m FROM (
      VALUES (COALESCE(NEW.location_name, '')), (COALESCE(OLD.location_name, ''))
    ) AS t(m)
    WHERE m <> ''
  LOOP
    SELECT COUNT(*)::INTEGER
    INTO v_count
    FROM public.tickets
    WHERE LOWER(TRIM(location_name)) = LOWER(TRIM(v_mall))
      AND is_active = TRUE
      AND COALESCE(is_pickup_requested, FALSE) = FALSE;

    UPDATE public.malls
    SET
      occupied_slots = LEAST(GREATEST(v_count, 0), GREATEST(total_slots, 1)),
      updated_at = NOW()
    WHERE LOWER(TRIM(name)) = LOWER(TRIM(v_mall));
  END LOOP;

  RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS trg_tickets_sync_mall_occupancy ON public.tickets;
CREATE TRIGGER trg_tickets_sync_mall_occupancy
AFTER INSERT OR UPDATE OR DELETE ON public.tickets
FOR EACH ROW
EXECUTE FUNCTION public.fn_sync_mall_occupied_slots();

CREATE OR REPLACE FUNCTION public.extend_parking_ticket(
  p_ticket_code TEXT,
  p_added_minutes INTEGER,
  p_payment_method TEXT DEFAULT 'Dompet PARVE',
  p_source TEXT DEFAULT 'Aplikasi User'
)
RETURNS public.tickets
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_ticket public.tickets;
  v_rate BIGINT;
  v_fee BIGINT;
  v_prev_expires TIMESTAMPTZ;
  v_entry JSONB;
BEGIN
  IF p_added_minutes IS NULL OR p_added_minutes <= 0 THEN
    RAISE EXCEPTION 'Durasi perpanjangan harus lebih dari 0 menit';
  END IF;

  SELECT * INTO v_ticket
  FROM public.tickets
  WHERE ticket_code = p_ticket_code
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tiket % tidak ditemukan', p_ticket_code;
  END IF;

  IF NOT v_ticket.is_active THEN
    RAISE EXCEPTION 'Tiket % sudah selesai dan tidak dapat diperpanjang', p_ticket_code;
  END IF;

  v_rate := COALESCE(NULLIF(v_ticket.extend_hourly_rate, 0), 15000);
  v_fee := CEIL(p_added_minutes::NUMERIC / 60.0)::BIGINT * v_rate;
  v_prev_expires := COALESCE(
    v_ticket.expires_at,
    v_ticket.parking_started_at + make_interval(mins => COALESCE(v_ticket.parking_duration_minutes, 120))
  );

  v_entry := jsonb_build_object(
    'addedMinutes', p_added_minutes,
    'fee', v_fee,
    'at', NOW(),
    'source', p_source,
    'paymentMethod', p_payment_method
  );

  UPDATE public.tickets
  SET
    extended_minutes = COALESCE(extended_minutes, 0) + p_added_minutes,
    extension_count = COALESCE(extension_count, 0) + 1,
    last_extended_at = NOW(),
    extension_history = COALESCE(extension_history, '[]'::jsonb) || jsonb_build_array(v_entry)
  WHERE ticket_code = p_ticket_code
  RETURNING * INTO v_ticket;

  INSERT INTO public.ticket_extensions (
    ticket_code, user_email, added_minutes, rate_per_hour,
    fee_amount, payment_method, source, previous_expires_at, new_expires_at
  )
  VALUES (
    v_ticket.ticket_code,
    COALESCE(v_ticket.user_email, ''),
    p_added_minutes,
    v_rate,
    v_fee,
    p_payment_method,
    p_source,
    v_prev_expires,
    v_ticket.expires_at
  );

  RETURN v_ticket;
END;
$$;

-- Arsipkan duplikat aktif lama per plat (jika ada) sebelum menerapkan partial unique index
WITH ranked_active AS (
  SELECT
    ctid,
    ROW_NUMBER() OVER (
      PARTITION BY LOWER(TRIM(COALESCE(user_email, ''))), UPPER(REGEXP_REPLACE(COALESCE(plate_number, ''), '\s+', '', 'g'))
      ORDER BY COALESCE(parking_started_at, created_at) DESC, created_at DESC
    ) AS rn
  FROM public.tickets
  WHERE is_active = TRUE
)
UPDATE public.tickets t
SET
  is_active = FALSE,
  status_text = 'Selesai'
FROM ranked_active r
WHERE t.ctid = r.ctid
  AND r.rn > 1;

CREATE UNIQUE INDEX IF NOT EXISTS uq_tickets_active_plate_per_user
  ON public.tickets (
    LOWER(TRIM(COALESCE(user_email, ''))),
    UPPER(REGEXP_REPLACE(COALESCE(plate_number, ''), '\s+', '', 'g'))
  )
  WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_tickets_user_active
  ON public.tickets (LOWER(TRIM(user_email)), is_active, parking_started_at DESC);

CREATE INDEX IF NOT EXISTS idx_tickets_location_active
  ON public.tickets (LOWER(TRIM(location_name)), is_active);

CREATE INDEX IF NOT EXISTS idx_tickets_active_expires
  ON public.tickets (expires_at)
  WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_vehicles_user_email
  ON public.vehicles (LOWER(TRIM(user_email)), created_at ASC);

CREATE INDEX IF NOT EXISTS idx_wallet_trx_user_created
  ON public.wallet_transactions (LOWER(TRIM(user_email)), created_at DESC);

CREATE INDEX IF NOT EXISTS idx_ticket_extensions_code
  ON public.ticket_extensions (ticket_code, created_at DESC);

CREATE OR REPLACE VIEW public.v_active_tickets_monitor AS
SELECT
  t.ticket_code,
  t.user_email,
  p.full_name AS user_name,
  t.location_name,
  t.pickup_lobby,
  t.parking_area,
  t.vehicle_name,
  t.plate_number,
  t.valet_officer_name,
  t.status_text,
  t.is_pickup_requested,
  t.parking_started_at,
  t.booked_duration_minutes,
  t.extended_minutes,
  t.parking_duration_minutes,
  t.extension_count,
  t.expires_at,
  GREATEST(0, EXTRACT(EPOCH FROM (t.expires_at - NOW()))::INTEGER) AS remaining_seconds,
  GREATEST(0, EXTRACT(EPOCH FROM (NOW() - t.expires_at))::INTEGER) AS overtime_seconds,
  CASE
    WHEN NOW() > t.expires_at THEN CEIL(EXTRACT(EPOCH FROM (NOW() - t.expires_at)) / 3600.0)::INTEGER
    ELSE 0
  END AS overtime_hours,
  CASE
    WHEN NOW() > t.expires_at THEN
      CEIL(EXTRACT(EPOCH FROM (NOW() - t.expires_at)) / 3600.0)::BIGINT * COALESCE(t.overtime_hourly_rate, 20000)
    ELSE 0
  END AS current_overtime_fee,
  CASE
    WHEN NOW() > t.expires_at THEN 'overtime'
    WHEN EXTRACT(EPOCH FROM (t.expires_at - NOW())) <= (COALESCE(s.warning_threshold_minutes, 30) * 60) THEN 'expiring_soon'
    ELSE 'safe'
  END AS time_status
FROM public.tickets t
LEFT JOIN public.profiles p ON LOWER(TRIM(p.email)) = LOWER(TRIM(t.user_email))
LEFT JOIN public.app_settings s ON s.id = 1
WHERE t.is_active = TRUE;

DELETE FROM public.malls
WHERE id IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  AND EXISTS (
    SELECT 1 FROM public.malls orig
    WHERE LOWER(orig.name) = LOWER(public.malls.name)
      AND orig.id NOT IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  );

DO $$
DECLARE
  rt_tbl TEXT;
BEGIN
  FOREACH rt_tbl IN ARRAY ARRAY[
    'profiles',
    'malls',
    'vehicles',
    'tickets',
    'ticket_extensions',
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

DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles',
    'malls',
    'vehicles',
    'tickets',
    'ticket_extensions',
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
      EXECUTE format('DROP POLICY IF EXISTS "parve_app_access" ON public.%I;', tbl);
      EXECUTE format(
        'CREATE POLICY "parve_app_access" ON public.%I FOR ALL USING (true) WITH CHECK (true);',
        tbl
      );
    END IF;
  END LOOP;
END $$;

UPDATE public.malls m
SET occupied_slots = LEAST(
  COALESCE((
    SELECT COUNT(*)::INTEGER
    FROM public.tickets t
    WHERE LOWER(TRIM(t.location_name)) = LOWER(TRIM(m.name))
      AND t.is_active = TRUE
      AND COALESCE(t.is_pickup_requested, FALSE) = FALSE
  ), 0),
  GREATEST(m.total_slots, 1)
),
updated_at = NOW();
