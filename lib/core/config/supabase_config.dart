/// Konfigurasi Supabase Terpusat untuk Aplikasi PARVE Petugas
/// Terhubung ke Project Supabase yang sama dengan Aplikasi User & Web Admin
class SupabaseConfig {
  SupabaseConfig._();

  /// URL Project Supabase Utama PARVE (Sinkron dengan User & Admin)
  static const String url = 'https://wwjwytezxckcfcooyxlk.supabase.co';

  /// Publishable / Anon Public Key untuk Client Flutter
  static const String anonKey =
      'sb_publishable_-h9HD0lAD-kvUdSAs_NFaA_7ZX82dVu';
}
