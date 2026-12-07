-- ============================================================================
-- MIGRATION 0003: TRIGGERS, ATOMIC RPC, CONSTRAINTS, INDEXES, VIEWS, & RLS
-- Standar Industri Backend PostgreSQL / Supabase untuk PARVE
-- ============================================================================

-- 1. TRIGGER OTOMATIS: Sinkronisasi kolom waktu lintas aktor pada public.tickets
--    Setiap INSERT/UPDATE otomatis menjaga konsistensi:
--    - parking_duration_minutes = booked_duration_minutes + extended_minutes (Petugas App)
--    - expires_at & parking_expires_at = parking_started_at + total menit (Admin Web & Petugas)
--    - updated_at = NOW()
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

-- 2. TRIGGER OTOMATIS: Sinkronisasi okupansi slot public.malls secara atomik
--    Menghilangkan drift jumlah slot antara User App, Petugas App, dan Admin Web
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

-- 3. RPC ATOMIK: Perpanjang Waktu Parkir (1 Transaksi Aman dari Race Condition)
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
  v_new_expires TIMESTAMPTZ;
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
  v_new_expires := v_prev_expires + make_interval(mins => p_added_minutes);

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

-- 4. INTEGRITAS DATA: 1 Mobil Maksimal 1 Tiket Aktif per User
--    (Mobil berbeda tetap boleh punya tiket aktif bersamaan di jam yang sama)
--    Arsipkan duplikat lama (jika ada) sebelum membuat partial unique index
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

-- 5. INDEX PERFORMA QUERY (User App, Petugas App, & Admin Web)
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

-- 6. VIEW MONITORING REAL-TIME (Siap pakai untuk Dashboard Admin & Laporan)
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

-- 7. BERSIHKAN DUPLIKAT MALL SEED LAMA (jika pernah dibuat loc-*)
DELETE FROM public.malls
WHERE id IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  AND EXISTS (
    SELECT 1 FROM public.malls orig
    WHERE LOWER(orig.name) = LOWER(public.malls.name)
      AND orig.id NOT IN ('loc-smb', 'loc-gi', 'loc-pim2', 'loc-sency', 'loc-pp')
  );

-- 8. REALTIME PUBLICATION (Sinkronisasi Live lintas User, Petugas, & Admin Web)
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

-- 9. ROW LEVEL SECURITY (RLS)
-- Catatan: Saat ini aplikasi memakai custom auth (tabel profiles) tanpa Supabase Auth JWT.
-- Policy di bawah mengizinkan client anon/publishable agar User App, Petugas App, dan Admin Web
-- dapat berjalan mulus; saat upgrade ke Supabase Auth JWT nanti, ganti USING (true) ke auth.uid().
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

-- Sinkronkan ulang okupansi mall untuk seluruh mall saat migrasi selesai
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
