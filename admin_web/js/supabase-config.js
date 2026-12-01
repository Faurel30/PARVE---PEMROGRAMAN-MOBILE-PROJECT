/**
 * KONFIGURASI SUPABASE — PARVE ADMIN WEB
 * ======================================================================
 * Disesuaikan 100% dengan 5 tabel utama di Supabase Anda:
 * - public.profiles
 * - public.malls
 * - public.vehicles
 * - public.tickets
 * - public.wallet_transactions
 */
(function () {
  function safeGetStorage(key) {
    try {
      return window.localStorage ? window.localStorage.getItem(key) : null;
    } catch (_) {
      return null;
    }
  }

  window.PARVE_SUPABASE_CONFIG = {
    SUPABASE_URL:
      safeGetStorage("parve_sb_url") ||
      "https://wwjwytezxckcfcooyxlk.supabase.co",

    SUPABASE_ANON_KEY:
      safeGetStorage("parve_sb_key") ||
      "sb_publishable_-h9HD0lAD-kvUdSAs_NFaA_7ZX82dVu",

    TABLES: {
      PROFILES: "profiles",
      MALLS: "malls",
      VEHICLES: "vehicles",
      TICKETS: "tickets",
      TRANSACTIONS: "wallet_transactions",
      SETTINGS: "app_settings",
      OFFICERS: "valet_officers",
    },
  };
})();
