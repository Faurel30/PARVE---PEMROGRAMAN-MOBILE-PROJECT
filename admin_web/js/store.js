const ParveStore = (() => {
  const STORAGE_KEY = "parve_admin_state_v1";
  const THEME_KEY = "parve_admin_theme";
  const SB_URL_KEY = "parve_sb_url";
  const SB_KEY_KEY = "parve_sb_key";

  let supabaseClient = null;
  let pollingTimer = null;
  let connectionStatus = {
    connected: false,
    mode: "connecting",
    message: "Menghubungkan ke Supabase...",
  };
  const statusListeners = [];

  const createDefaultState = () => ({
    settings: { valetFee: 35000, hourlyRate: 5000 },
    malls: [],
    officers: [
      { id: "off-1", name: "Andi Saputra", mallName: "Senayan City" },
      { id: "off-2", name: "Budi Santoso", mallName: "Grand Indonesia" },
      { id: "off-3", name: "Rizky Pratama", mallName: "PIM 2" },
      { id: "off-4", name: "Fajar Nugroho", mallName: "Summarecon Mall Bekasi" },
      { id: "off-5", name: "Hendra Wijaya", mallName: "Pacific Place Jakarta" },
    ],
    tickets: [],
    transactions: [],
    users: [],
  });

  let state = null;
  state = createDefaultState();

  function saveState(nextState) {
    if (nextState) state = nextState;
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
    } catch (_) {}
  }

  function onStatusChange(cb) {
    if (typeof cb === "function") statusListeners.push(cb);
  }

  function notifySync() {
    statusListeners.forEach((cb) => {
      try {
        cb();
      } catch (_) {}
    });
  }

  // Native Fetch PostgREST Client (Ringkas & Tanpa CDN Eksternal)
  function createRestClient(baseUrl, apiKey) {
    const base = String(baseUrl || "").replace(/\/+$/, "");

    class Query {
      constructor(table) {
        this.table = table;
        this.method = "GET";
        this.params = [];
        this.body = null;
        this.prefer = [];
        this.isSingle = false;
      }
      select(cols = "*") {
        if (this.method === "GET") this.params.push(`select=${encodeURIComponent(cols)}`);
        else this.prefer.push("return=representation");
        return this;
      }
      insert(data) {
        this.method = "POST";
        this.body = data;
        this.prefer.push("return=representation");
        return this;
      }
      update(data) {
        this.method = "PATCH";
        this.body = data;
        this.prefer.push("return=representation");
        return this;
      }
      upsert(data) {
        this.method = "POST";
        this.body = data;
        this.prefer.push("resolution=merge-duplicates", "return=representation");
        return this;
      }
      delete() {
        this.method = "DELETE";
        return this;
      }
      eq(col, val) {
        this.params.push(`${encodeURIComponent(col)}=eq.${encodeURIComponent(val)}`);
        return this;
      }
      order(col, { ascending = true } = {}) {
        this.params.push(`order=${encodeURIComponent(col)}.${ascending ? "asc" : "desc"}`);
        return this;
      }
      limit(n) {
        this.params.push(`limit=${Number(n)}`);
        return this;
      }
      single() {
        this.isSingle = true;
        return this;
      }
      async execute() {
        const qs = this.params.length ? `?${this.params.join("&")}` : "";
        const headers = {
          apikey: apiKey,
          Authorization: `Bearer ${apiKey}`,
          "Content-Type": "application/json",
        };
        if (this.prefer.length) headers.Prefer = Array.from(new Set(this.prefer)).join(",");

        try {
          const res = await fetch(`${base}/rest/v1/${encodeURIComponent(this.table)}${qs}`, {
            method: this.method,
            headers,
            body: this.body !== null ? JSON.stringify(this.body) : undefined,
          });
          const text = await res.text();
          let data = null;
          if (text) {
            try {
              data = JSON.parse(text);
            } catch (_) {
              data = text;
            }
          }
          if (!res.ok) {
            return { data: null, error: { message: data?.message || `HTTP ${res.status}` } };
          }
          return { data: this.isSingle && Array.isArray(data) ? data[0] || null : data, error: null };
        } catch (err) {
          return { data: null, error: { message: err.message || String(err) } };
        }
      }
      then(resolve, reject) {
        return this.execute().then(resolve, reject);
      }
    }

    return { from: (table) => new Query(table) };
  }

  function getTables() {
    return (
      window.PARVE_SUPABASE_CONFIG?.TABLES || {
        PROFILES: "profiles",
        MALLS: "malls",
        VEHICLES: "vehicles",
        TICKETS: "tickets",
        TRANSACTIONS: "wallet_transactions",
        SETTINGS: "app_settings",
        OFFICERS: "valet_officers",
      }
    );
  }

  function parseCurrencyNumber(val) {
    return typeof val === "number" ? val : Number(String(val || "").replace(/[^0-9]/g, "") || 0);
  }

  function formatShortDate(iso) {
    if (!iso) return `Hari ini • ${formatTimeDot()}`;
    if (typeof iso === "string" && iso.includes("•")) return iso;
    const d = new Date(iso);
    if (isNaN(d.getTime())) return String(iso);
    const months = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];
    return `${d.getDate()} ${months[d.getMonth()]} ${d.getFullYear()} • ${formatTimeDot(d)}`;
  }

  function emailToName(email, profilesByEmail = {}) {
    if (!email) return "Pelanggan PARVE";
    const key = String(email).toLowerCase().trim();
    if (profilesByEmail[key]) return profilesByEmail[key].full_name;
    return key.split("@")[0].replace(/[._-]+/g, " ").replace(/\b\w/g, (c) => c.toUpperCase());
  }

  function parseTicketStartMs(r) {
    const now = Date.now();
    const rawTime = r.parking_started_at || r.created_at;
    if (typeof rawTime === "number") return rawTime;

    let utcMs = NaN;
    let localMs = NaN;

    if (rawTime) {
      const str = String(rawTime).trim();
      utcMs = new Date(str).getTime();
      // Flutter DateTime.now().toIso8601String() mengirim waktu lokal WIB tanpa offset,
      // namun Supabase timestamptz menandainya sebagai +00:00 (UTC) sehingga selisih +7 jam.
      const localIso = str.replace(/(?:Z|[+-]\d{2}(?::?\d{2})?)$/i, "").replace(" ", "T");
      localMs = new Date(localIso).getTime();
    }

    // Cocokkan jam dengan entry_time (contoh: "27 Nov 2026 • 09.00" -> jam 9)
    const entryMatch = String(r.entry_time || "").match(/(\d{1,2})[.:](\d{2})\s*$/);
    if (entryMatch && !isNaN(localMs)) {
      const entryHour = Number(entryMatch[1]);
      const localHour = new Date(localMs).getHours();
      const utcAsLocalHour = !isNaN(utcMs) ? new Date(utcMs).getHours() : -1;
      if (localHour === entryHour && utcAsLocalHour !== entryHour) {
        return localMs;
      }
    }

    // Jika utcMs berada di masa depan (karena offset +7 jam UTC vs WIB), gunakan localMs
    if (!isNaN(utcMs) && utcMs > now + 5000 && !isNaN(localMs)) {
      return localMs;
    }

    if (!isNaN(utcMs)) return utcMs;
    if (!isNaN(localMs)) return localMs;
    return now;
  }

  const Mappers = {
    mallFromDb: (r) => {
      const totalSlots = Number(r.total_slots ?? 15);
      const occupied = Number(r.occupied_slots ?? 0);
      return {
        id: r.id,
        name: r.name || "Mall PARVE",
        area: r.area || "-",
        dropoffLobby: r.dropoff_lobby || "-",
        valetRate: r.valet_rate || "Rp35.000",
        totalSlots,
        occupiedSlots: Math.max(0, Math.min(totalSlots, occupied)),
      };
    },

    ticketFromDb: (r, profilesByEmail = {}) => {
      const startedMs = parseTicketStartMs(r);

      const isActive = r.is_active !== undefined ? Boolean(r.is_active) : true;
      const entryTime = r.entry_time || formatTimeDot(new Date(startedMs));
      const statusText = !isActive ? "Selesai" : r.status_text || "Terparkir aman";

      const steps = [
        { title: "Diserahkan ke petugas", subtitle: r.pickup_lobby || r.location_name, time: entryTime },
      ];
      if (["Terparkir aman", "Menuju lobi penjemputan", "Selesai"].includes(statusText)) {
        steps.push({ title: "Terparkir aman", subtitle: r.parking_area || "Area Valet", time: entryTime });
      }
      if (statusText === "Menuju lobi penjemputan" || r.is_pickup_requested) {
        steps.push({
          title: "Menuju lobi penjemputan",
          subtitle: `Petugas ${r.valet_officer_name || "Andi Saputra"} membawa kendaraan ke lobi`,
          time: formatTimeDot(),
        });
      }
      if (!isActive) {
        steps.push({
          title: "Selesai",
          subtitle: `Kendaraan diserahkan & ${r.payment_status || "Lunas"}`,
          time: formatTimeDot(),
        });
      }

      return {
        id: r.id,
        ticketCode: r.ticket_code ?? "",
        userEmail: r.user_email ?? "user@parve.id",
        userName: r.user_name || emailToName(r.user_email, profilesByEmail),
        locationName: r.location_name ?? "Senayan City",
        pickupLobby: r.pickup_lobby ?? "Lobi Utama",
        parkingArea: r.parking_area ?? "Zona Valet",
        vehicleName: r.vehicle_name ?? "Kendaraan",
        plateNumber: r.plate_number ?? "-",
        vehicleSpecs: r.vehicle_specs ?? "-",
        valetOfficerName: r.valet_officer_name ?? "Andi Saputra",
        valetPaymentMethod: r.payment_status ?? "Lunas",
        valetFeeAmount: Number(r.valet_fee ?? 35000),
        hourlyRate: Number(r.hourly_rate ?? 5000),
        statusText,
        isActive,
        parkingStartedAt: startedMs,
        frozenElapsedSeconds:
          !isActive && r.frozen_elapsed_seconds != null ? Number(r.frozen_elapsed_seconds) : null,
        journeySteps: steps,
      };
    },

    trxFromDb: (r, profilesByEmail = {}) => {
      const amount = r.amount !== undefined ? Number(r.amount) : parseCurrencyNumber(r.amount_text);
      const rawTitle = String(r.title || "").toLowerCase();
      const type =
        r.is_credit || rawTitle.includes("isi") || rawTitle.includes("top")
          ? "Isi saldo"
          : rawTitle.includes("parkir") || rawTitle.includes("gedung")
          ? "Parkir gedung"
          : "Layanan valet";

      const owner = r.user_email ? emailToName(r.user_email, profilesByEmail) : "";
      const subtitle =
        r.subtitle && owner && !r.subtitle.includes(owner)
          ? `${r.subtitle} • ${owner}`
          : r.subtitle || r.title || "-";

      return {
        id: r.trx_code || "TRX-" + String(r.id || "").slice(0, 8).toUpperCase(),
        date: formatShortDate(r.created_at),
        type,
        subtitle,
        method: r.payment_method || (r.is_credit ? "BCA" : "Dompet PARVE"),
        amount,
      };
    },

    profileFromDb: (p, vehiclesByEmail = {}) => {
      const v = (vehiclesByEmail[String(p.email || "").toLowerCase().trim()] || [])[0];
      return {
        id: p.id,
        fullName: p.full_name ?? "Pelanggan",
        phone: p.phone ?? "-",
        email: p.email ?? "-",
        walletBalance: Number(p.wallet_balance ?? 0),
        vehicle: v
          ? {
              id: v.id,
              name: v.name,
              plateNumber: v.plate_number,
              specs: `${v.color || ""} • ${v.year || ""}${v.size_category ? " (" + v.size_category.toUpperCase() + ")" : ""}`.trim(),
            }
          : { name: "Belum ada kendaraan", plateNumber: "-", specs: "-" },
      };
    },
  };

  function getSupabaseConfig() {
    const cfg = window.PARVE_SUPABASE_CONFIG || {};
    let url = cfg.SUPABASE_URL || "https://wwjwytezxckcfcooyxlk.supabase.co";
    let anonKey = cfg.SUPABASE_ANON_KEY || "sb_publishable_-h9HD0lAD-kvUdSAs_NFaA_7ZX82dVu";
    try {
      url = localStorage.getItem(SB_URL_KEY) || url;
      anonKey = localStorage.getItem(SB_KEY_KEY) || anonKey;
    } catch (_) {}
    return { url: url.trim(), anonKey: anonKey.trim() };
  }

  async function saveSupabaseConfig(url, anonKey) {
    const cleanUrl = (url || "").trim().replace(/\/+$/, "");
    const cleanKey = (anonKey || "").trim();
    try {
      localStorage.setItem(SB_URL_KEY, cleanUrl);
      localStorage.setItem(SB_KEY_KEY, cleanKey);
    } catch (_) {}
    if (window.PARVE_SUPABASE_CONFIG) {
      window.PARVE_SUPABASE_CONFIG.SUPABASE_URL = cleanUrl;
      window.PARVE_SUPABASE_CONFIG.SUPABASE_ANON_KEY = cleanKey;
    }
    return initSupabase(cleanUrl, cleanKey);
  }

  function disconnectSupabase() {
    if (pollingTimer) clearInterval(pollingTimer);
    pollingTimer = null;
    supabaseClient = null;
    connectionStatus = {
      connected: false,
      mode: "local",
      message: "Koneksi diputuskan (Mode Lokal)",
    };
    notifySync();
  }

  async function initSupabase(customUrl, customKey) {
    const { url, anonKey } =
      customUrl !== undefined ? { url: customUrl, anonKey: customKey } : getSupabaseConfig();
    if (!url || !anonKey) {
      connectionStatus = { connected: false, mode: "local", message: "URL / Key belum diisi." };
      notifySync();
      return { ok: false, message: connectionStatus.message };
    }

    connectionStatus = { connected: false, mode: "connecting", message: "Menghubungkan ke Supabase..." };
    notifySync();

    supabaseClient = createRestClient(url, anonKey);
    const res = await pullFromSupabase();

    if (pollingTimer) clearInterval(pollingTimer);
    if (res.ok) pollingTimer = setInterval(pullFromSupabase, 6000);
    return res;
  }

  async function pullFromSupabase() {
    if (!supabaseClient) return { ok: false };
    const T = getTables();

    try {
      const [profilesRes, mallsRes, vehiclesRes, ticketsRes, trxRes, settingsRes, officersRes] =
        await Promise.all([
          supabaseClient.from(T.PROFILES).select("*").order("created_at", { ascending: true }),
          supabaseClient.from(T.MALLS).select("*"),
          supabaseClient.from(T.VEHICLES).select("*").order("created_at", { ascending: false }),
          supabaseClient.from(T.TICKETS).select("*").order("parking_started_at", { ascending: false }),
          supabaseClient.from(T.TRANSACTIONS).select("*").order("created_at", { ascending: false }),
          supabaseClient.from(T.SETTINGS).select("*").limit(1),
          supabaseClient.from(T.OFFICERS).select("*"),
        ]);

      if (mallsRes.error && profilesRes.error) {
        connectionStatus = {
          connected: false,
          mode: "error",
          message: `Gagal terhubung: ${mallsRes.error.message}`,
        };
        notifySync();
        return { ok: false, message: connectionStatus.message };
      }

      const profilesByEmail = {};
      (profilesRes.data || []).forEach((p) => {
        if (p.email) profilesByEmail[p.email.toLowerCase().trim()] = p;
      });

      const vehiclesByEmail = {};
      (vehiclesRes.data || []).forEach((v) => {
        const key = String(v.user_email || "").toLowerCase().trim();
        if (key) (vehiclesByEmail[key] = vehiclesByEmail[key] || []).push(v);
      });

      if (Array.isArray(profilesRes.data)) {
        state.users = profilesRes.data.map((p) => Mappers.profileFromDb(p, vehiclesByEmail));
      }

      if (Array.isArray(mallsRes.data)) {
        const SEED_IDS = new Set(["loc-smb", "loc-gi", "loc-pim2", "loc-sency", "loc-pp"]);
        const byName = new Map();
        const dupIds = [];

        mallsRes.data.forEach((row) => {
          const key = String(row.name || "").toLowerCase().trim();
          if (!key) return;
          if (!byName.has(key)) {
            byName.set(key, row);
          } else {
            const existing = byName.get(key);
            if (SEED_IDS.has(existing.id) && !SEED_IDS.has(row.id)) {
              dupIds.push(existing.id);
              byName.set(key, row);
            } else {
              dupIds.push(row.id);
            }
          }
        });

        dupIds.forEach((id) => supabaseClient.from(T.MALLS).delete().eq("id", id));
        const uniqueMalls = Array.from(byName.values());
        state.malls = uniqueMalls.map(Mappers.mallFromDb);

        const rate = parseCurrencyNumber(uniqueMalls[0]?.valet_rate);
        if (rate > 0) state.settings.valetFee = rate;
      }

      if (Array.isArray(ticketsRes.data)) {
        state.tickets = ticketsRes.data.map((t) => Mappers.ticketFromDb(t, profilesByEmail));
        if (ticketsRes.data[0]?.hourly_rate) {
          state.settings.hourlyRate = Number(ticketsRes.data[0].hourly_rate);
        }
      }

      if (Array.isArray(trxRes.data)) {
        state.transactions = trxRes.data.map((tr) => Mappers.trxFromDb(tr, profilesByEmail));
      }

      if (Array.isArray(settingsRes.data) && settingsRes.data[0]) {
        const s = settingsRes.data[0];
        if (s.valet_fee) state.settings.valetFee = Number(s.valet_fee);
        if (s.hourly_rate) state.settings.hourlyRate = Number(s.hourly_rate);
      }

      if (Array.isArray(officersRes.data) && officersRes.data.length > 0) {
        state.officers = officersRes.data.map((o) => ({
          id: o.id,
          name: o.name,
          mallName: o.mall_name || "Senayan City",
        }));
      }

      saveState(state);
      connectionStatus = {
        connected: true,
        mode: "connected",
        message: `Terhubung ke Supabase (${state.malls.length} mall, ${state.tickets.length} tiket, ${state.users.length} user, ${state.transactions.length} transaksi)`,
      };
      notifySync();
      return { ok: true, message: connectionStatus.message };
    } catch (err) {
      connectionStatus = { connected: false, mode: "error", message: err.message };
      notifySync();
      return { ok: false, message: err.message };
    }
  }

  async function pushAllToSupabase() {
    if (!supabaseClient) return { ok: false, message: "Database belum terhubung." };
    const T = getTables();
    const rateText = formatRupiah(state.settings.valetFee);
    for (const m of state.malls) {
      await supabaseClient.from(T.MALLS).upsert({
        id: m.id,
        name: m.name,
        area: m.area,
        dropoff_lobby: m.dropoffLobby,
        valet_rate: rateText,
        total_slots: Number(m.totalSlots || 15),
        occupied_slots: getOccupiedSlots(m),
      });
    }
    await pullFromSupabase();
    return { ok: true, message: "Data mall & okupansi slot berhasil di-push ke Supabase!" };
  }

  // Operasi Update ke Supabase
  async function updateTicketStatusRemote(ticket) {
    if (!supabaseClient) return;
    await supabaseClient
      .from(getTables().TICKETS)
      .update({
        status_text: ticket.statusText,
        is_pickup_requested: ticket.statusText === "Menuju lobi penjemputan",
      })
      .eq("id", ticket.id);
  }

  async function completeTicketRemote(ticket, parkingFee, newTrx) {
    if (!supabaseClient) return;
    const T = getTables();
    await supabaseClient
      .from(T.TICKETS)
      .update({
        is_active: false,
        is_pickup_requested: true,
        status_text: "Selesai",
        frozen_elapsed_seconds: ticket.frozenElapsedSeconds,
        payment_status: "Lunas",
      })
      .eq("id", ticket.id);

    const mall = state.malls.find((m) => m.name.toLowerCase() === ticket.locationName.toLowerCase());
    if (mall) await updateMallSlotRemote(mall);

    if (newTrx) {
      await supabaseClient.from(T.TRANSACTIONS).insert({
        user_email: ticket.userEmail || "user@parve.id",
        title: "Parkir gedung",
        subtitle: newTrx.subtitle,
        amount_text: `-${formatRupiah(parkingFee)}`,
        is_credit: false,
      });
    }
  }

  async function updateMallSlotRemote(mall) {
    if (!supabaseClient) return;
    await supabaseClient
      .from(getTables().MALLS)
      .update({ occupied_slots: getOccupiedSlots(mall) })
      .eq("id", mall.id);
  }

  async function topUpWalletRemote(user, amount, method) {
    if (!supabaseClient) return;
    const T = getTables();
    await supabaseClient
      .from(T.PROFILES)
      .update({ wallet_balance: Number(user.walletBalance) })
      .eq("id", user.id);

    await supabaseClient.from(T.TRANSACTIONS).insert({
      user_email: user.email,
      title: "Isi saldo",
      subtitle: `Top-Up Dompet PARVE via ${method} • ${user.fullName}`,
      amount_text: `+${formatRupiah(amount)}`,
      is_credit: true,
    });
  }

  async function updateSettingsRemote(settings) {
    if (!supabaseClient) return;
    const T = getTables();
    const rateText = formatRupiah(settings.valetFee);
    for (const m of state.malls) {
      m.valetRate = rateText;
      await supabaseClient.from(T.MALLS).update({ valet_rate: rateText }).eq("id", m.id);
    }
    await supabaseClient.from(T.SETTINGS).upsert({
      id: 1,
      valet_fee: Number(settings.valetFee),
      hourly_rate: Number(settings.hourlyRate),
    });
  }

  async function addOfficerRemote(officer) {
    if (!supabaseClient) return;
    const { data } = await supabaseClient
      .from(getTables().OFFICERS)
      .insert({ name: officer.name, mall_name: officer.mallName, is_active: true })
      .select("*")
      .single();
    if (data?.id) {
      officer.id = data.id;
      saveState(state);
    }
  }

  async function deleteOfficerRemote(id) {
    if (!supabaseClient) return;
    await supabaseClient.from(getTables().OFFICERS).delete().eq("id", id);
  }

  // Helpers Format & Kalkulasi
  function formatRupiah(n) {
    return "Rp" + Number(n || 0).toLocaleString("id-ID");
  }

  function formatTimeDot(d = new Date()) {
    return `${String(d.getHours()).padStart(2, "0")}.${String(d.getMinutes()).padStart(2, "0")}`;
  }

  function formatIndonesianDateTime(d = new Date()) {
    const days = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];
    const months = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember"];
    const pad = (v) => String(v).padStart(2, "0");
    return `${days[d.getDay()]}, ${d.getDate()} ${months[d.getMonth()]} ${d.getFullYear()} • ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())} WIB`;
  }

  function getElapsedSeconds(t) {
    if (!t.isActive && t.frozenElapsedSeconds !== null && t.frozenElapsedSeconds !== undefined) {
      return Math.max(0, Number(t.frozenElapsedSeconds));
    }
    return Math.max(0, Math.floor((Date.now() - t.parkingStartedAt) / 1000));
  }

  function formatStopwatch(secs) {
    const pad = (v) => String(Math.floor(v)).padStart(2, "0");
    return `${pad(secs / 3600)}:${pad((secs % 3600) / 60)}:${pad(secs % 60)}`;
  }

  function getAccumulatedHours(t) {
    const secs = getElapsedSeconds(t);
    return secs <= 0 ? 1 : Math.max(1, Math.ceil(secs / 3600));
  }

  function getParkingFee(t) {
    return getAccumulatedHours(t) * (t.hourlyRate || state.settings.hourlyRate);
  }

  function getOccupiedSlots(mall) {
    const activeCount = state.tickets.filter(
      (t) => t.isActive && t.locationName.toLowerCase() === mall.name.toLowerCase()
    ).length;
    return Math.max(0, Math.min(mall.totalSlots || 15, Math.max(activeCount, Number(mall.occupiedSlots ?? 0))));
  }

  function getAvailableSlots(mall) {
    return Math.max(0, (mall.totalSlots || 15) - getOccupiedSlots(mall));
  }

  function applySavedTheme() {
    let saved = "light";
    try {
      saved = localStorage.getItem(THEME_KEY) || "light";
    } catch (_) {}
    document.documentElement.setAttribute("data-theme", saved);
    return saved;
  }

  function toggleTheme() {
    const next = document.documentElement.getAttribute("data-theme") === "dark" ? "light" : "dark";
    document.documentElement.setAttribute("data-theme", next);
    try {
      localStorage.setItem(THEME_KEY, next);
    } catch (_) {}
    return next;
  }

  function escapeHtml(str) {
    return String(str ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  return {
    getState: () => state,
    saveState,
    formatRupiah,
    formatTimeDot,
    formatIndonesianDateTime,
    getElapsedSeconds,
    formatStopwatch,
    getAccumulatedHours,
    getParkingFee,
    getOccupiedSlots,
    getAvailableSlots,
    applySavedTheme,
    toggleTheme,
    escapeHtml,
    initSupabase,
    pullFromSupabase,
    pushAllToSupabase,
    getSupabaseConfig,
    saveSupabaseConfig,
    disconnectSupabase,
    getConnectionStatus: () => connectionStatus,
    updateTicketStatusRemote,
    completeTicketRemote,
    updateMallSlotRemote,
    topUpWalletRemote,
    updateSettingsRemote,
    addOfficerRemote,
    deleteOfficerRemote,
    onStatusChange,
  };
})();
