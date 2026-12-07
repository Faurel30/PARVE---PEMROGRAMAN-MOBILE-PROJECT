import '../models/ticket_data.dart';
import 'supabase_service.dart';

class OfficerAccount {
  final Officer officer;
  final String password;
  final String uniqueCode;

  const OfficerAccount({
    required this.officer,
    required this.password,
    required this.uniqueCode,
  });
}

class AuthService {
  AuthService._internal() {
    _initDefaultAccounts();
  }

  static final AuthService instance = AuthService._internal();

  final List<OfficerAccount> _registeredOfficers = [];
  Officer? _currentOfficer;

  Officer? get currentOfficer => _currentOfficer;
  bool get isLoggedIn => _currentOfficer != null;
  List<OfficerAccount> get registeredOfficers =>
      List.unmodifiable(_registeredOfficers);

  void _initDefaultAccounts() {
    _registeredOfficers.clear();
    _registeredOfficers.addAll([
      const OfficerAccount(
        officer: Officer.andi,
        password: 'password123',
        uniqueCode: 'PV-1122',
      ),
      const OfficerAccount(
        officer: Officer.budi,
        password: 'password123',
        uniqueCode: 'PV-3344',
      ),
      const OfficerAccount(
        officer: Officer.dimas,
        password: 'password123',
        uniqueCode: 'PV-5566',
      ),
      const OfficerAccount(
        officer: Officer.fajar,
        password: 'password123',
        uniqueCode: 'PV-9900',
      ),
      const OfficerAccount(
        officer: Officer.rizky,
        password: 'password123',
        uniqueCode: 'PV-7788',
      ),
    ]);
  }

  /// Sinkronisasi daftar petugas dari tabel `profiles` (role='petugas') dan `valet_officers` di Supabase
  Future<void> syncOfficersFromSupabase() async {
    final client = SupabaseService.instance.client;
    if (client == null) return;

    // 1. Prioritaskan akun petugas lengkap yang dibuat Admin di tabel `profiles` (role = 'petugas')
    try {
      final profileRows = await client
          .from('profiles')
          .select()
          .eq('role', 'petugas');
      for (final row in profileRows) {
        final name = (row['full_name'] ?? '').toString().trim();
        final email = (row['email'] ?? '').toString().trim().toLowerCase();
        if (name.isEmpty || email.isEmpty) continue;

        final rawMeta = (row['phone'] ?? '').toString().trim();
        String officerId = 'PET-${email.hashCode.abs() % 9000 + 1000}';
        String uniqueCode = 'PV-7788';
        String mallName = 'Summarecon Mall Bekasi';
        String phoneDisplay = rawMeta.isNotEmpty ? rawMeta : '081234567890';

        if (rawMeta.contains('|')) {
          final parts = rawMeta.split('|');
          if (parts.isNotEmpty && parts[0].trim().isNotEmpty) {
            officerId = parts[0].trim().toUpperCase();
          }
          if (parts.length > 1 && parts[1].trim().isNotEmpty) {
            uniqueCode = parts[1].trim().toUpperCase();
          }
          if (parts.length > 2 && parts[2].trim().isNotEmpty) {
            mallName = parts[2].trim();
          }
          phoneDisplay = '0812-3456-7890';
        }

        final password = (row['password'] ?? '').toString().trim();
        final resolvedPassword = password.isNotEmpty ? password : 'password123';

        final officer = Officer(
          initials: _generateInitials(name),
          name: name,
          shift: 'Shift 08.00–22.00',
          isDuty: true,
          location: mallName,
          email: email,
          officerId: officerId,
          phone: phoneDisplay,
          uniqueCode: uniqueCode,
        );

        final account = OfficerAccount(
          officer: officer,
          password: resolvedPassword,
          uniqueCode: uniqueCode,
        );

        final existingIdx = _registeredOfficers.indexWhere(
          (acc) =>
              acc.officer.email.toLowerCase() == email ||
              acc.officer.officerId.toLowerCase() == officerId.toLowerCase(),
        );
        if (existingIdx >= 0) {
          _registeredOfficers[existingIdx] = account;
        } else {
          _registeredOfficers.add(account);
        }
      }
    } catch (_) {}

    // 2. Fallback untuk baris di tabel `valet_officers` yang belum ada di `profiles`
    try {
      final rows = await client.from('valet_officers').select();
      for (final row in rows) {
        final name = (row['name'] ?? row['full_name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final mallName =
            (row['mall_name'] ?? row['location'] ?? 'Summarecon Mall Bekasi')
                .toString();
        final rawOfficerId = (row['officer_id'] ?? row['id'] ?? 'PET-2600')
            .toString()
            .trim();
        final rawEmail = (row['email'] ?? '').toString().trim().toLowerCase();
        final email = rawEmail.isNotEmpty
            ? rawEmail
            : '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '.')}@parve.id';
        final rawCode = (row['unique_code'] ?? 'PV-7788')
            .toString()
            .trim()
            .toUpperCase();
        final rawPassword = (row['password'] ?? 'password123').toString().trim();
        final shift = (row['shift'] ?? 'Shift 08.00–22.00').toString();

        final exists = _registeredOfficers.any(
          (acc) =>
              acc.officer.name.toLowerCase() == name.toLowerCase() ||
              acc.officer.email.toLowerCase() == email,
        );
        if (!exists) {
          final officer = Officer(
            initials: _generateInitials(name),
            name: name,
            shift: shift,
            isDuty: row['is_active'] != false,
            location: mallName,
            email: email,
            officerId: rawOfficerId.toUpperCase(),
            phone: '0812-3456-7890',
            uniqueCode: rawCode,
          );
          _registeredOfficers.add(
            OfficerAccount(
              officer: officer,
              password: rawPassword.isNotEmpty ? rawPassword : 'password123',
              uniqueCode: rawCode,
            ),
          );
        }
      }
    } catch (_) {}
  }

  /// Autentikasi petugas berdasarkan ID/Email, Kata Sandi, dan Kode Otorisasi
  Future<AuthResult> login({
    required String identifier,
    required String password,
    String uniqueCode = '',
    Duration delay = const Duration(milliseconds: 250),
  }) async {
    if (delay > Duration.zero) {
      await Future.delayed(delay);
    }

    await syncOfficersFromSupabase();

    final cleanId = identifier.trim().toLowerCase();
    final cleanPass = password.trim();
    final cleanCode = uniqueCode.trim().toUpperCase();

    if (cleanId.isEmpty || cleanPass.isEmpty) {
      return AuthResult.failure('ID/Email dan kata sandi wajib diisi');
    }

    if (cleanCode.isEmpty) {
      return AuthResult.failure('Kode otorisasi petugas wajib diisi');
    }

    for (final account in _registeredOfficers) {
      final officer = account.officer;
      final matchEmail = officer.email.toLowerCase() == cleanId;
      final matchId = officer.officerId.toLowerCase() == cleanId;
      final matchInitials = officer.initials.toLowerCase() == cleanId;
      final matchName = officer.name.toLowerCase() == cleanId;

      if (matchEmail || matchId || matchInitials || matchName) {
        final validCodes = [
          account.uniqueCode.toUpperCase(),
          officer.uniqueCode.toUpperCase(),
          account.uniqueCode.replaceAll('PV-', '').toUpperCase(),
          officer.uniqueCode.replaceAll('PV-', '').toUpperCase(),
        ];

        if (!validCodes.contains(cleanCode)) {
          return AuthResult.failure(
            'Kode otorisasi tidak valid untuk akun ini. Gunakan kode shift resmi yang diberikan Admin (${account.uniqueCode}).',
          );
        }

        if (account.password == cleanPass) {
          _currentOfficer = officer;
          await SupabaseService.instance.fetchAndSyncTickets();
          return AuthResult.success(officer);
        } else {
          return AuthResult.failure('Kata sandi yang Anda masukkan salah');
        }
      }
    }

    return AuthResult.failure(
      'Akun petugas tidak ditemukan. Pastikan ID atau email sudah terdaftar.',
    );
  }

  /// Pendaftaran akun petugas baru & sinkronisasi ke tabel `profiles` dan `valet_officers` di Supabase
  Future<AuthResult> register({
    required String fullName,
    required String officerId,
    required String email,
    required String phone,
    required String location,
    required String shift,
    required String password,
    String? uniqueCode,
    Duration delay = const Duration(milliseconds: 250),
  }) async {
    if (delay > Duration.zero) {
      await Future.delayed(delay);
    }

    final trimmedName = fullName.trim();
    final trimmedId = officerId.trim().toUpperCase();
    final trimmedEmail = email.trim().toLowerCase();

    if (trimmedName.isEmpty || trimmedId.isEmpty || trimmedEmail.isEmpty) {
      return AuthResult.failure('Semua data wajib diisi secara lengkap');
    }

    final isDuplicate = _registeredOfficers.any(
      (acc) =>
          acc.officer.email.toLowerCase() == trimmedEmail ||
          acc.officer.officerId.toLowerCase() == trimmedId.toLowerCase(),
    );

    if (isDuplicate) {
      return AuthResult.failure(
        'ID Petugas atau Email sudah terdaftar dalam sistem',
      );
    }

    final initials = _generateInitials(trimmedName);
    final generatedCode =
        'PV-${(DateTime.now().millisecondsSinceEpoch % 9000 + 1000)}';
    final codeToUse = uniqueCode != null && uniqueCode.trim().isNotEmpty
        ? uniqueCode.trim().toUpperCase()
        : generatedCode;

    final newOfficer = Officer(
      initials: initials,
      name: trimmedName,
      shift: shift,
      isDuty: true,
      location: location,
      email: trimmedEmail,
      officerId: trimmedId,
      phone: phone.trim(),
      uniqueCode: codeToUse,
    );

    final newAccount = OfficerAccount(
      officer: newOfficer,
      password: password,
      uniqueCode: codeToUse,
    );

    _registeredOfficers.add(newAccount);
    _currentOfficer = newOfficer;

    // Sinkronkan akun petugas baru ke Supabase (`profiles` dan `valet_officers`)
    final client = SupabaseService.instance.client;
    if (client != null) {
      try {
        await client.from('profiles').upsert({
          'full_name': trimmedName,
          'phone': phone.trim(),
          'email': trimmedEmail,
          'password': password,
          'role': 'petugas',
          'wallet_balance': 0,
        }, onConflict: 'email');
      } catch (_) {}

      try {
        await client.from('valet_officers').upsert({
          'id': trimmedId,
          'name': trimmedName,
          'mall_name': location,
        });
      } catch (_) {}
    }

    return AuthResult.success(newOfficer);
  }

  void logout() {
    _currentOfficer = null;
  }

  void setCurrentOfficer(Officer officer) {
    _currentOfficer = officer;
  }

  String _generateInitials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return 'PT';
    if (words.length == 1) {
      return words.first
          .substring(0, words.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }
}

class AuthResult {
  final bool isSuccess;
  final Officer? officer;
  final String? errorMessage;

  const AuthResult._({
    required this.isSuccess,
    this.officer,
    this.errorMessage,
  });

  factory AuthResult.success(Officer officer) {
    return AuthResult._(isSuccess: true, officer: officer);
  }

  factory AuthResult.failure(String message) {
    return AuthResult._(isSuccess: false, errorMessage: message);
  }
}
