import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';
import '../core/app_colors.dart';
import '../core/supabase_config.dart';
import '../widgets/vehicle_illustration.dart';
import 'booking_models.dart';
import 'ticket_model.dart';
import 'wallet_model.dart';

class UserAccount {
  final String fullName;
  final String phone;
  final String email;
  final String password;
  final String role;

  const UserAccount({
    required this.fullName,
    required this.phone,
    required this.email,
    required this.password,
    this.role = 'user',
  });

  String get firstName => fullName.trim().split(' ').first;

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'DP';
    if (parts.length == 1) {
      final word = parts.first.toUpperCase();
      return word.length >= 2 ? word.substring(0, 2) : word;
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }
}

class SavedVehicle {
  final String id;
  final String name;
  final String plateNumber;
  final String color;
  final String year;
  final Uint8List? photoBytes;
  final bool isPrimary;

  const SavedVehicle({
    required this.id,
    required this.name,
    required this.plateNumber,
    required this.color,
    required this.year,
    this.photoBytes,
    this.isPrimary = false,
  });

  /// Spesifikasi bebas warna/ciri unik & tahun (contoh: "Putih-Hitam Custom • 2024")
  String get specs => '$color • $year';

  SavedVehicle copyWith({
    String? name,
    String? plateNumber,
    String? color,
    String? year,
    Uint8List? photoBytes,
    bool? isPrimary,
  }) {
    return SavedVehicle(
      id: id,
      name: name ?? this.name,
      plateNumber: plateNumber ?? this.plateNumber,
      color: color ?? this.color,
      year: year ?? this.year,
      photoBytes: photoBytes ?? this.photoBytes,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }

  static const SavedVehicle defaultPrimary = SavedVehicle(
    id: 'veh-1',
    name: 'Toyota Veloz',
    plateNumber: 'B 2148 SJD',
    color: 'Putih',
    year: '2024',
    isPrimary: true,
  );
}

/// Snapshot sesi per akun user agar data antar akun 100% terpisah (tidak pernah tercampur)
class _UserSessionSnapshot {
  int walletBalance;
  List<WalletTransaction> walletTransactions;
  List<SavedVehicle> savedVehicles;
  List<ParkingTicket> activeTickets;
  List<ParkingTicket> ticketHistory;
  bool hasBookedOnce;
  Uint8List? profilePhotoBytes;

  _UserSessionSnapshot({
    this.walletBalance = 0,
    List<WalletTransaction>? walletTransactions,
    List<SavedVehicle>? savedVehicles,
    List<ParkingTicket>? activeTickets,
    List<ParkingTicket>? ticketHistory,
    this.hasBookedOnce = false,
    this.profilePhotoBytes,
  }) : walletTransactions = walletTransactions ?? [],
       savedVehicles = savedVehicles ?? [],
       activeTickets = activeTickets ?? [],
       ticketHistory = ticketHistory ?? [];
}

/// Penyimpanan state autentikasi, kendaraan, & saldo Dompet PARVE
/// yang terisolasi per akun user & terhubung langsung ke database Supabase
class AuthStore {
  AuthStore._();

  static const int defaultInitialBalance = 0;
  static const int uniformMallSlots = 15;

  /// Notifier agar layar Beranda, Aktivitas, Dompet, & Profil otomatis me-refresh
  /// begitu data sesi selesai ditarik dari Supabase
  static final ValueNotifier<int> sessionNotifier = ValueNotifier<int>(0);

  static void _notifySessionChanged() {
    sessionNotifier.value++;
  }

  static final List<UserAccount> _registeredUsers = [];
  static final Map<String, _UserSessionSnapshot> _perUserSessions = {};
  static UserAccount? currentUser;

  static final List<SavedVehicle> savedVehicles = [];
  static final List<ParkingTicket> activeTickets = [];
  static final Map<String, ValetOfficerInfo> _officersByMall = {
    for (final o in ValetOfficerInfo.officialRoster)
      o.mallName.toLowerCase(): o,
  };

  /// Mengambil petugas valet yang bertugas tetap untuk mall tertentu (1 petugas per 1 mall)
  static ValetOfficerInfo? officerForMall(String mallName) {
    final key = mallName.trim().toLowerCase();
    return _officersByMall[key] ?? ValetOfficerInfo.findByMall(mallName);
  }

  /// Mencari profil petugas berdasarkan nama (untuk menampilkan ID Petugas & pos mall di UI user)
  static ValetOfficerInfo? officerByName(
    String officerName, {
    String? fallbackMallName,
  }) {
    final target = officerName.trim().toLowerCase();
    for (final o in _officersByMall.values) {
      if (o.name.toLowerCase() == target) return o;
    }
    final fromRoster = ValetOfficerInfo.findByName(officerName);
    if (fromRoster != null) return fromRoster;
    if (fallbackMallName != null) {
      return officerForMall(fallbackMallName);
    }
    return null;
  }
  static ParkingTicket _emptyPlaceholderTicket =
      ParkingTicket.createEmptyInitial();
  static final List<ParkingTicket> ticketHistory = [];
  static bool hasBookedOnce = false;

  static String normalizePlate(String plate) =>
      plate.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  /// Decode string base64 foto dari Supabase menjadi Uint8List secara aman
  static Uint8List? _decodePhotoBase64(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    try {
      final clean = str.contains(',') ? str.split(',').last : str;
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  /// Mencari foto kendaraan tersimpan berdasarkan plat nomor (agar tiket aktif & riwayat selalu menampilkan foto mobil)
  static Uint8List? photoForPlate(String plateNumber) {
    final target = normalizePlate(plateNumber);
    if (target.isEmpty) return null;
    for (final v in savedVehicles) {
      if (normalizePlate(v.plateNumber) == target && v.photoBytes != null) {
        return v.photoBytes;
      }
    }
    return null;
  }

  /// Mencari tiket aktif milik kendaraan dengan plat nomor tertentu (case & spasi insensitive)
  static ParkingTicket? findActiveTicketForPlate(String plateNumber) {
    final target = normalizePlate(plateNumber);
    if (target.isEmpty) return null;
    for (final t in activeTickets) {
      if (t.isActive && normalizePlate(t.plateNumber) == target) {
        return t;
      }
    }
    return null;
  }

  /// True jika kendaraan dengan plat tersebut masih memiliki tiket parkir aktif
  static bool hasActiveTicketForPlate(String plateNumber) =>
      findActiveTicketForPlate(plateNumber) != null;

  /// Mencari tiket aktif berdasarkan `ticketCode`
  static ParkingTicket? findActiveTicketByCode(String ticketCode) {
    for (final t in activeTickets) {
      if (t.ticketCode == ticketCode) return t;
    }
    return null;
  }

  /// Menambah atau memperbarui tiket aktif berdasarkan `ticketCode` tanpa menimpa tiket mobil lain
  static void upsertActiveTicket(ParkingTicket ticket) {
    if (!ticket.isActive) {
      activeTickets.removeWhere((t) => t.ticketCode == ticket.ticketCode);
      _emptyPlaceholderTicket = ticket;
    } else {
      final idx = activeTickets.indexWhere(
        (t) => t.ticketCode == ticket.ticketCode,
      );
      if (idx >= 0) {
        activeTickets[idx] = ticket;
      } else {
        activeTickets.insert(0, ticket);
      }
    }
    _saveCurrentToUserSnapshot();
    _notifySessionChanged();
  }

  /// Tiket aktif utama (terbaru) — tetap kompatibel dengan seluruh layar yang membaca `AuthStore.activeTicket`
  static ParkingTicket get activeTicket {
    if (activeTickets.isNotEmpty) {
      return activeTickets.first;
    }
    return _emptyPlaceholderTicket;
  }

  static set activeTicket(ParkingTicket value) {
    if (!value.isActive) {
      activeTickets.removeWhere((t) => t.ticketCode == value.ticketCode);
      _emptyPlaceholderTicket = value;
      return;
    }
    final idx = activeTickets.indexWhere(
      (t) => t.ticketCode == value.ticketCode,
    );
    if (idx >= 0) {
      activeTickets[idx] = value;
    } else {
      activeTickets.insert(0, value);
    }
  }

  static bool _isLoadingUserSession = false;
  static String? _lastLoadedSessionEmail;

  /// Menyimpan jumlah tiket/kendaraan aktif tambahan di tiap mall (di luar activeTickets)
  static final Map<String, int> _extraActiveBookingsByMall = {};

  /// Menyimpan state user yang sedang aktif ke dalam cache per-email sebelum logout / ganti akun
  static void _saveCurrentToUserSnapshot() {
    final user = currentUser;
    if (user == null) return;
    final emailKey = user.email.trim().toLowerCase();
    _perUserSessions[emailKey] = _UserSessionSnapshot(
      walletBalance: walletBalance,
      walletTransactions: List<WalletTransaction>.from(walletTransactions),
      savedVehicles: List<SavedVehicle>.from(savedVehicles),
      activeTickets: List<ParkingTicket>.from(activeTickets),
      ticketHistory: List<ParkingTicket>.from(ticketHistory),
      hasBookedOnce: hasBookedOnce,
      profilePhotoBytes: profilePhotoBytes,
    );
  }

  /// Mengosongkan seluruh state sesi aktif di memori (dipanggil saat buat akun baru / logout / ganti akun)
  static void _clearActiveSessionState({String userName = 'Pengguna'}) {
    _cancelAllSilentAutoConfirmTimers();
    walletBalance = defaultInitialBalance;
    walletTransactions.clear();
    savedVehicles.clear();
    activeTickets.clear();
    ticketHistory.clear();
    hasBookedOnce = false;
    profilePhotoBytes = null;
    _emptyPlaceholderTicket = ParkingTicket.createEmptyInitial().copyWith(
      userName: userName,
      walletBalance: defaultInitialBalance,
    );
  }

  /// Memulihkan state lokal milik user tertentu (atau kosong dari 0 jika akun baru)
  static void _restoreLocalSnapshotForUser(UserAccount user) {
    final emailKey = user.email.trim().toLowerCase();
    final snap = _perUserSessions[emailKey];
    if (snap == null) {
      _clearActiveSessionState(userName: user.firstName);
      return;
    }
    walletBalance = snap.walletBalance;
    walletTransactions
      ..clear()
      ..addAll(snap.walletTransactions);
    savedVehicles
      ..clear()
      ..addAll(snap.savedVehicles);
    activeTickets
      ..clear()
      ..addAll(
        snap.activeTickets
            .where((t) => t.isActive)
            .map(
              (t) => t.copyWith(
                userName: user.firstName,
                walletBalance: walletBalance,
              ),
            ),
      );
    ticketHistory
      ..clear()
      ..addAll(snap.ticketHistory);
    hasBookedOnce = snap.hasBookedOnce;
    profilePhotoBytes = snap.profilePhotoBytes;
    _emptyPlaceholderTicket = ParkingTicket.createEmptyInitial().copyWith(
      userName: user.firstName,
      walletBalance: walletBalance,
    );
  }

  /// Mengambil atau menginisialisasi instance SupabaseClient secara otomatis
  static Future<SupabaseClient?> _getOrInitDb() async {
    await SupabaseConfig.initialize();
    return SupabaseConfig.client;
  }

  /// Menjalankan operasi database dengan client Supabase
  static Future<T?> _runDbOp<T>(
    Future<T> Function(SupabaseClient db) action,
  ) async {
    final db = await _getOrInitDb();
    if (db == null) return null;
    try {
      return await action(db);
    } catch (e) {
      debugPrint('Supabase operation failed: $e');
      return null;
    }
  }

  /// Parsing nominal rupiah dari teks seperti "+Rp100.000" atau "Rp35.000" menjadi integer (100000)
  static int _parseRupiahAmount(String raw) {
    final digitsOnly = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digitsOnly) ?? 0;
  }

  static VehicleSize _parseVehicleSize(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'small':
        return VehicleSize.small;
      case 'medium':
        return VehicleSize.medium;
      default:
        return VehicleSize.large;
    }
  }

  static ParkingTicket _ticketFromSupabaseRow(
    Map<String, dynamic> row, {
    required String fallbackUserName,
  }) {
    final isActive = row['is_active'] == true;
    final locationName = (row['location_name'] ?? 'Senayan City').toString();
    final pickupLobby =
        (row['pickup_lobby'] ?? 'Main Lobby • Drop-off Valet').toString();
    final parkingArea = (row['parking_area'] ?? 'B1 • Blok A-12').toString();
    final entryTime = (row['entry_time'] ?? 'Hari ini • 13.00').toString();
    final startHour = entryTime.contains('•')
        ? entryTime.split('•').last.trim()
        : '13.00';
    final startedAtRaw = row['parking_started_at']?.toString();
    final startedAt = startedAtRaw != null
        ? (DateTime.tryParse(startedAtRaw)?.toLocal() ?? DateTime.now())
        : DateTime.now();
    final frozenSeconds = row['frozen_elapsed_seconds'] is int
        ? row['frozen_elapsed_seconds'] as int
        : int.tryParse((row['frozen_elapsed_seconds'] ?? '').toString());
    final valetFee = row['valet_fee'] is int
        ? row['valet_fee'] as int
        : (int.tryParse((row['valet_fee'] ?? '35000').toString()) ?? 35000);
    final hourlyRate = row['hourly_rate'] is int
        ? row['hourly_rate'] as int
        : (int.tryParse((row['hourly_rate'] ?? '5000').toString()) ?? 5000);
    final extendHourlyRate = row['extend_hourly_rate'] is int
        ? row['extend_hourly_rate'] as int
        : (int.tryParse((row['extend_hourly_rate'] ?? '15000').toString()) ??
              ParkingTicket.defaultExtendHourlyRate);
    final overtimeHourlyRate = row['overtime_hourly_rate'] is int
        ? row['overtime_hourly_rate'] as int
        : (int.tryParse((row['overtime_hourly_rate'] ?? '20000').toString()) ??
              ParkingTicket.defaultOvertimeHourlyRate);

    final bookedDurationMins = row['booked_duration_minutes'] is int
        ? row['booked_duration_minutes'] as int
        : int.tryParse((row['booked_duration_minutes'] ?? '').toString());
    final extendedMins = row['extended_minutes'] is int
        ? row['extended_minutes'] as int
        : (int.tryParse((row['extended_minutes'] ?? '0').toString()) ?? 0);
    final totalDurationMins = row['parking_duration_minutes'] is int
        ? row['parking_duration_minutes'] as int
        : int.tryParse((row['parking_duration_minutes'] ?? '').toString());

    final extendedHours = extendedMins > 0 ? (extendedMins / 60).ceil() : 0;
    int totalBookedHours;
    if (totalDurationMins != null && totalDurationMins > 0) {
      totalBookedHours = (totalDurationMins / 60).ceil();
    } else if (bookedDurationMins != null && bookedDurationMins > 0) {
      totalBookedHours = ((bookedDurationMins + extendedMins) / 60).ceil();
    } else {
      totalBookedHours = 2 + extendedHours;
    }
    if (totalBookedHours < 1) totalBookedHours = 1;

    final isPickupReq = row['is_pickup_requested'] == true || !isActive;
    final officerName =
        (row['valet_officer_name'] ?? 'Andi Saputra').toString();
    final rawStatusText =
        (row['status_text'] ?? (isActive ? 'Terparkir aman' : 'Selesai'))
            .toString();
    final statusLower = rawStatusText.toLowerCase();
    final isWaiting = isActive &&
        !isPickupReq &&
        (statusLower.contains('menunggu') ||
            statusLower.contains('drop') ||
            statusLower.contains('antrean') ||
            parkingArea.toLowerCase().contains('menunggu'));

    return ParkingTicket.createEmptyInitial().copyWith(
      ticketCode: (row['ticket_code'] ?? 'PV-081026-0248').toString(),
      userName: fallbackUserName,
      fullDate: formatRealTimeFullDate(startedAt),
      locationName: locationName,
      pickupLobby: pickupLobby,
      parkingArea: parkingArea,
      shortSlot: parkingArea.contains('•')
          ? parkingArea.split('•').last.trim()
          : (isWaiting ? 'Menunggu Slot' : parkingArea),
      vehicleName: (row['vehicle_name'] ?? 'Toyota Veloz').toString(),
      plateNumber: (row['plate_number'] ?? 'B 2148 SJD').toString(),
      vehicleSpecs: (row['vehicle_specs'] ?? 'Putih • 2024').toString(),
      vehicleSize: _parseVehicleSize(row['vehicle_size']?.toString()),
      entryTime: entryTime,
      shortEntryTime: '${formatRealTimeShortDate(startedAt)} • $startHour',
      startHour: startHour,
      parkingHours: totalBookedHours,
      bookedHours: totalBookedHours,
      extendedHours: extendedHours,
      hourlyRate: hourlyRate,
      extendHourlyRate: extendHourlyRate,
      overtimeHourlyRate: overtimeHourlyRate,
      valetFeeAmount: valetFee,
      valetOfficerName: officerName,
      parkingStartedAt: isWaiting ? null : startedAt,
      clearParkingStartedAt: isWaiting,
      frozenElapsedSeconds: frozenSeconds,
      walletBalance: walletBalance,
      statusText: rawStatusText,
      isActive: isActive,
      isPickupRequested: isPickupReq,
      journeySteps: [
        VehicleJourneyStep(
          title:
              'Diserahkan ke petugas (Valet ${ParkingTicket.formatRupiah(valetFee)} Lunas)',
          subtitle: pickupLobby,
          time: startHour,
        ),
        VehicleJourneyStep(
          title: !isActive
              ? 'Kendaraan selesai diambil (${ParkingTicket.formatRupiah(hourlyRate)}/jam)'
              : (isWaiting
                    ? 'Masuk antrean Mau Diparkir • Menunggu petugas'
                    : 'Terparkir aman • Kuota $totalBookedHours jam dimulai'),
          subtitle: isWaiting
              ? 'Timer parkir mulai berjalan saat mobil diparkirkan petugas'
              : parkingArea,
          time: startHour,
        ),
      ],
    );
  }

  /// Memuat daftar akun yang sudah terdaftar dari tabel `profiles` Supabase saat aplikasi dibuka
  static Future<void> loadInitialDataFromSupabase() async {
    await _runDbOp((db) async {
      final rows = await db.from('profiles').select();
      for (final row in rows) {
        final email = (row['email'] ?? '').toString().trim().toLowerCase();
        if (email.isEmpty) continue;
        final user = UserAccount(
          fullName: (row['full_name'] ?? '').toString(),
          phone: (row['phone'] ?? '').toString(),
          email: email,
          password: (row['password'] ?? '').toString(),
          role: (row['role'] ?? 'user').toString(),
        );
        _registeredUsers.removeWhere((u) => u.email == user.email);
        _registeredUsers.add(user);
      }

      // Sinkronkan roster 5 petugas valet dari tabel `valet_officers` (1 petugas per 1 mall)
      try {
        final officerRows = await db.from('valet_officers').select();
        if (officerRows.isNotEmpty) {
          for (final r in officerRows) {
            final name = (r['name'] ?? '').toString().trim();
            final mallName = (r['mall_name'] ?? '').toString().trim();
            if (name.isEmpty || mallName.isEmpty) continue;
            final isActive = r['is_active'] != false;
            final base =
                ValetOfficerInfo.findByName(name) ??
                ValetOfficerInfo.findByMall(mallName);
            final parts = name
                .split(RegExp(r'\s+'))
                .where((p) => p.isNotEmpty)
                .toList();
            final initials = parts.length >= 2
                ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
                : (name.length >= 2 ? name.substring(0, 2).toUpperCase() : 'PV');
            _officersByMall[mallName.toLowerCase()] = ValetOfficerInfo(
              officerId: base?.officerId ?? 'PET-0810-05',
              name: name,
              initials: initials,
              mallName: mallName,
              phone: base?.phone ?? '0812-8877-6655',
              shift: (r['shift'] ?? 'Shift 08.00–22.00 WIB').toString(),
              shiftStartHour: 8,
              shiftEndHour: 22,
              isActive: isActive,
            );
          }
        }
      } catch (_) {}
    });
  }

  /// Memuat SELURUH data sesi milik user (Saldo Dompet, Riwayat Transaksi Dompet,
  /// Kendaraan Tersimpan, Tiket Parkir Aktif, dan Riwayat Parkir) khusus untuk `email` tersebut dari Supabase.
  /// Jika akun tersebut baru (belum ada transaksi/tiket/mobil), semua list dipastikan KOSONG (0).
  static Future<void> loadUserSessionFromSupabase(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || _isLoadingUserSession) return;
    _isLoadingUserSession = true;

    try {
      await _runDbOp((db) async {
        final userName = currentUser?.firstName ?? 'Pengguna';

        // 1. Muat Riwayat Transaksi Dompet khusus `cleanEmail` dari `wallet_transactions`
        final trxRows = await db
            .from('wallet_transactions')
            .select()
            .eq('user_email', cleanEmail)
            .order('created_at', ascending: false);

        // Jika di Supabase ada data untuk user ini (atau user ini belum punya transaksi lokal),
        // bersihkan list agar tidak tercampur dengan akun sebelumnya
        walletTransactions.clear();
        int computedNetBalance = 0;
        for (int i = 0; i < trxRows.length; i++) {
          final r = trxRows[i];
          final amount =
              _parseRupiahAmount((r['amount_text'] ?? '0').toString());
          final isCredit = r['is_credit'] == true;
          if (isCredit) {
            computedNetBalance += amount;
          } else {
            computedNetBalance -= amount;
          }
          final createdAtRaw = r['created_at']?.toString();
          final createdAt = createdAtRaw != null
              ? DateTime.tryParse(createdAtRaw)?.toLocal()
              : null;
          walletTransactions.add(
            WalletTransaction(
              id: (r['id'] ?? 'trx-$i').toString(),
              title: (r['title'] ?? 'Transaksi').toString(),
              subtitle: (r['subtitle'] ?? '').toString(),
              dateGroup: formatRealTimeFullDate(createdAt),
              amount: amount,
              isCredit: isCredit,
            ),
          );
        }
        if (computedNetBalance < 0) computedNetBalance = 0;

        // 2. Muat Saldo Dompet khusus `cleanEmail` dari `profiles`
        final profile = await db
            .from('profiles')
            .select()
            .eq('email', cleanEmail)
            .maybeSingle();

        int dbBalance = 0;
        if (profile != null && profile['wallet_balance'] is int) {
          dbBalance = profile['wallet_balance'] as int;
        }
        if (profile != null) {
          final restoredAvatar = _decodePhotoBase64(
            profile['profile_photo_base64'],
          );
          if (restoredAvatar != null) {
            profilePhotoBytes = restoredAvatar;
          }
        }

        if (trxRows.isEmpty && dbBalance > 0) {
          // Jika akun baru sama sekali belum punya riwayat transaksi dompet tapi angkanya sempat terbawa dari bug lama,
          // normalkan kembali ke 0
          walletBalance = 0;
          await db
              .from('profiles')
              .update({'wallet_balance': 0})
              .eq('email', cleanEmail);
        } else if (dbBalance == 0 && computedNetBalance > 0) {
          walletBalance = computedNetBalance;
          await db
              .from('profiles')
              .update({'wallet_balance': walletBalance})
              .eq('email', cleanEmail);
        } else {
          walletBalance = dbBalance;
        }

        // 3. Muat Daftar Kendaraan khusus `cleanEmail` dari `vehicles`
        final vehicleRows = await db
            .from('vehicles')
            .select()
            .eq('user_email', cleanEmail)
            .order('created_at', ascending: true);

        savedVehicles.clear();
        final seenPlates = <String>{};
        for (int i = 0; i < vehicleRows.length; i++) {
          final v = vehicleRows[i];
          final plate = (v['plate_number'] ?? '').toString().trim();
          final plateKey = normalizePlate(plate);
          if (plateKey.isNotEmpty && seenPlates.contains(plateKey)) {
            continue;
          }
          if (plateKey.isNotEmpty) seenPlates.add(plateKey);
          savedVehicles.add(
            SavedVehicle(
              id: (v['id'] ?? 'veh-$i').toString(),
              name: (v['name'] ?? '').toString(),
              plateNumber: plate,
              color: (v['color'] ?? 'Putih').toString(),
              year: (v['year'] ?? '2024').toString(),
              photoBytes: _decodePhotoBase64(v['photo_base64']),
              isPrimary: v['is_primary'] == true,
            ),
          );
        }
        if (savedVehicles.isNotEmpty && !savedVehicles.any((v) => v.isPrimary)) {
          savedVehicles[0] = savedVehicles[0].copyWith(isPrimary: true);
        }

        // 4. Muat Tiket Parkir Aktif & Riwayat Parkir khusus `cleanEmail` dari `tickets`
        final ticketRows = await db
            .from('tickets')
            .select()
            .eq('user_email', cleanEmail)
            .order('created_at', ascending: false);

        activeTickets.clear();
        ticketHistory.clear();
        hasBookedOnce = ticketRows.isNotEmpty;
        final seenActivePlates = <String>{};

        for (final row in ticketRows) {
          final mapped = _ticketFromSupabaseRow(
            row,
            fallbackUserName: userName,
          );
          final plateKey = normalizePlate(mapped.plateNumber);
          final carPhoto = photoForPlate(mapped.plateNumber);
          if (mapped.isActive && !seenActivePlates.contains(plateKey)) {
            seenActivePlates.add(plateKey);
            activeTickets.add(
              mapped.copyWith(
                walletBalance: walletBalance,
                vehiclePhotoBytes: carPhoto,
              ),
            );
          } else {
            ticketHistory.add(
              mapped.copyWith(
                isActive: false,
                isPickupRequested: true,
                statusText: mapped.isActive ? 'Selesai' : mapped.statusText,
                vehiclePhotoBytes: carPhoto,
              ),
            );
          }
        }

        _emptyPlaceholderTicket = ParkingTicket.createEmptyInitial().copyWith(
          userName: userName,
          walletBalance: walletBalance,
        );
        if (activeTickets.isEmpty) {
          syncTicketWithPrimaryVehicle();
        }

        _saveCurrentToUserSnapshot();
        _lastLoadedSessionEmail = cleanEmail;
      });
    } finally {
      _isLoadingUserSession = false;
      _notifySessionChanged();
    }
  }

  /// Sinkronisasi data akun yang sedang login (`currentUser`) ke Supabase
  static Future<void> syncAllCurrentStateToSupabase() async {
    final user = currentUser;
    if (user == null) return;
    final activeEmail = user.email.trim().toLowerCase();

    await _runDbOp((db) async {
      // 1. Pastikan 5 mall resmi sudah terdaftar di tabel `malls`
      await db.from('malls').upsert([
        {
          'id': 'smb',
          'name': 'Summarecon Mall Bekasi',
          'area': 'Bekasi Utara',
          'dropoff_lobby': 'The Downtown Walk • Lobi Utama',
          'valet_rate': 'Rp35.000',
          'total_slots': uniformMallSlots,
          'occupied_slots': occupiedSlotsForMall('Summarecon Mall Bekasi'),
        },
        {
          'id': 'gi',
          'name': 'Grand Indonesia',
          'area': 'Thamrin, Jakarta Pusat',
          'dropoff_lobby': 'East Mall • Lobi Rama',
          'valet_rate': 'Rp35.000',
          'total_slots': uniformMallSlots,
          'occupied_slots': occupiedSlotsForMall('Grand Indonesia'),
        },
        {
          'id': 'pim2',
          'name': 'PIM 2',
          'area': 'Pondok Indah, Jakarta Selatan',
          'dropoff_lobby': 'North Skywalk • Lobi Utama PIM 2',
          'valet_rate': 'Rp35.000',
          'total_slots': uniformMallSlots,
          'occupied_slots': occupiedSlotsForMall('PIM 2'),
        },
        {
          'id': 'sency',
          'name': 'Senayan City',
          'area': 'Senayan, Jakarta Pusat',
          'dropoff_lobby': 'Main Lobby • Crystal Lagoon Drop-off',
          'valet_rate': 'Rp35.000',
          'total_slots': uniformMallSlots,
          'occupied_slots': occupiedSlotsForMall('Senayan City'),
        },
        {
          'id': 'pp',
          'name': 'Pacific Place Jakarta',
          'area': 'SCBD, Jakarta Selatan',
          'dropoff_lobby': 'North Lobby • Galeries Lafayette Drop-off',
          'valet_rate': 'Rp35.000',
          'total_slots': uniformMallSlots,
          'occupied_slots': occupiedSlotsForMall('Pacific Place Jakarta'),
        },
      ], onConflict: 'id');

      // 2. Sinkronkan profil currentUser saja
      await db.from('profiles').upsert({
        'full_name': user.fullName,
        'phone': user.phone,
        'email': activeEmail,
        'password': user.password,
        'role': user.role,
        'wallet_balance': walletBalance,
      }, onConflict: 'email');
    });
  }

  static bool _isRefreshingTickets = false;
  static const Duration silentAutoConfirmDelay = Duration(minutes: 15);
  static final Map<String, Timer> _silentAutoConfirmTimers = {};
  static final Set<String> _userConfirmedCodes = {};

  /// Menjadwalkan konfirmasi otomatis secara diam-diam (tanpa notifikasi ke user)
  /// apabila 15 menit setelah petugas menyelesaikan serah terima, user belum menekan konfirmasi.
  static void _scheduleSilentAutoConfirm(ParkingTicket ticket) {
    final code = ticket.ticketCode;
    if (_userConfirmedCodes.contains(code) ||
        _silentAutoConfirmTimers.containsKey(code)) {
      return;
    }
    _silentAutoConfirmTimers[code] = Timer(silentAutoConfirmDelay, () {
      _silentAutoConfirmTimers.remove(code);
      if (_userConfirmedCodes.contains(code)) return;
      final current = findActiveTicketByCode(code);
      if (current == null) return;
      final now = DateTime.now();
      final finishHour =
          '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';
      completeActiveTicket(
        current.copyWith(
          statusText: 'Selesai',
          isActive: false,
          isOfficerCompleted: true,
          journeySteps: [
            ...current.journeySteps,
            VehicleJourneyStep(
              title: 'Serah terima selesai',
              subtitle: '${current.pickupLobby} • Dikonfirmasi oleh sistem',
              time: finishHour,
            ),
          ],
        ),
      );
    });
  }

  /// Mengecek langsung ke Supabase apakah petugas sudah menyelesaikan serah terima (Mau Diambil -> Selesai)
  static Future<ParkingTicket?> checkOfficerHandoverStatus(
    String ticketCode,
  ) async {
    final row = await _runDbOp((db) async {
      return await db
          .from('tickets')
          .select()
          .eq('ticket_code', ticketCode)
          .maybeSingle();
    });

    if (row == null) return findActiveTicketByCode(ticketCode);

    final isActiveInDb = row['is_active'] == true;
    final statusInDb = (row['status_text'] ?? '').toString().toLowerCase();
    final officerDone = !isActiveInDb || statusInDb.contains('selesai');
    final officerName = (row['valet_officer_name'] ?? '').toString().trim();

    final current = findActiveTicketByCode(ticketCode);
    if (current == null) return null;

    if (officerDone && !current.isOfficerCompleted) {
      final updated = current.copyWith(
        isOfficerCompleted: true,
        statusText: 'Siap di lobi',
        valetOfficerName:
            officerName.isNotEmpty ? officerName : current.valetOfficerName,
      );
      upsertActiveTicket(updated);
      _scheduleSilentAutoConfirm(updated);
      return updated;
    }

    if (officerName.isNotEmpty && officerName != current.valetOfficerName) {
      final updated = current.copyWith(valetOfficerName: officerName);
      upsertActiveTicket(updated);
      return updated;
    }

    return current;
  }

  static void _cancelAllSilentAutoConfirmTimers() {
    for (final timer in _silentAutoConfirmTimers.values) {
      timer.cancel();
    }
    _silentAutoConfirmTimers.clear();
    _userConfirmedCodes.clear();
  }

  /// Menarik status terbaru tiket milik user dari Supabase secara real-time
  /// (mis. ketika Petugas memindahkan mobil dari "Mau Diparkir" -> "Terparkir aman")
  static Future<void> refreshActiveTicketsFromSupabase() async {
    final user = currentUser;
    if (user == null || _isLoadingUserSession || _isRefreshingTickets) return;
    _isRefreshingTickets = true;

    try {
      final cleanEmail = user.email.trim().toLowerCase();
      final userName = user.firstName;

      await _runDbOp((db) async {
        final ticketRows = await db
            .from('tickets')
            .select()
            .eq('user_email', cleanEmail)
            .order('created_at', ascending: false);

        if (ticketRows.isEmpty) return;

        final prevByCode = <String, ParkingTicket>{
          for (final t in activeTickets) t.ticketCode: t,
        };
        final nextActive = <ParkingTicket>[];
        final seenPlates = <String>{};
        bool changed = false;

        for (final row in ticketRows) {
          final rawMap = Map<String, dynamic>.from(row);
          final mapped = _ticketFromSupabaseRow(
            rawMap,
            fallbackUserName: userName,
          );
          final prev = prevByCode[mapped.ticketCode];

          if (mapped.isActive) {
            final plateKey = normalizePlate(mapped.plateNumber);
            if (seenPlates.contains(plateKey)) continue;
            seenPlates.add(plateKey);

            // Pertahankan foto lokal & kuota jam jika kolom baru belum dimigrasi di DB
            final hasDbDuration =
                rawMap['booked_duration_minutes'] != null ||
                rawMap['parking_duration_minutes'] != null;
            final mergedBookedHours = hasDbDuration
                ? mapped.bookedHours
                : (prev?.bookedHours ?? mapped.bookedHours);
            final mergedExtendedHours = rawMap['extended_minutes'] != null
                ? mapped.extendedHours
                : (prev?.extendedHours ?? mapped.extendedHours);

            DateTime? resolvedStartedAt = mapped.parkingStartedAt;
            bool clearStart = mapped.isWaitingForParking;
            bool shouldSyncStartBack = false;

            if (prev != null &&
                prev.isWaitingForParking &&
                !mapped.isWaitingForParking) {
              // Baru saja diparkirkan oleh petugas! Mulai countdown dari detik ini
              // jika petugas masih menyimpan timestamp booking lama.
              final now = DateTime.now();
              if (resolvedStartedAt == null ||
                  now.difference(resolvedStartedAt).abs().inSeconds > 20) {
                resolvedStartedAt = now;
                shouldSyncStartBack = true;
              }
              clearStart = false;
            } else if (prev != null &&
                !prev.isWaitingForParking &&
                !mapped.isWaitingForParking &&
                prev.parkingStartedAt != null) {
              // Pertahankan simulasi lokal / timestamp berjalan yang sudah ada
              // kecuali server mengirim timestamp lebih baru (mis. reset dari petugas)
              final remoteStart = mapped.parkingStartedAt;
              if (remoteStart != null &&
                  remoteStart.difference(prev.parkingStartedAt!).inSeconds.abs() <=
                      2) {
                resolvedStartedAt = prev.parkingStartedAt;
              }
            }

            final merged = mapped.copyWith(
              bookedHours: mergedBookedHours,
              extendedHours: mergedExtendedHours,
              parkingHours: mergedBookedHours,
              vehiclePhotoBytes:
                  prev?.vehiclePhotoBytes ?? photoForPlate(mapped.plateNumber),
              parkingStartedAt: resolvedStartedAt,
              clearParkingStartedAt: clearStart,
              walletBalance: walletBalance,
            );

            if (prev == null ||
                prev.statusText != merged.statusText ||
                prev.parkingArea != merged.parkingArea ||
                prev.isWaitingForParking != merged.isWaitingForParking ||
                prev.isPickupRequested != merged.isPickupRequested ||
                prev.bookedHours != merged.bookedHours ||
                prev.valetOfficerName != merged.valetOfficerName) {
              changed = true;
            }

            nextActive.add(merged);

            if (shouldSyncStartBack) {
              syncActiveTicketToSupabase(merged);
            }
          } else if (prev != null) {
            // Petugas sudah menyelesaikan serah terima di terminal petugas (is_active = false, status = Selesai)
            if (prev.isPickupRequested &&
                !_userConfirmedCodes.contains(mapped.ticketCode)) {
              // Tahan di daftar aktif user dengan isOfficerCompleted = true agar user bisa klik Konfirmasi,
              // sekaligus jalankan timer konfirmasi otomatis diam-diam 15 menit jika user lupa konfirmasi.
              final readyForConfirm = prev.copyWith(
                isOfficerCompleted: true,
                statusText: 'Siap di lobi',
                valetOfficerName: mapped.valetOfficerName,
                walletBalance: walletBalance,
              );
              if (!prev.isOfficerCompleted) {
                changed = true;
              }
              nextActive.add(readyForConfirm);
              _scheduleSilentAutoConfirm(readyForConfirm);
            } else {
              changed = true;
              if (!ticketHistory.any((h) => h.ticketCode == mapped.ticketCode)) {
                ticketHistory.insert(0, mapped);
              }
            }
          }
        }

        if (changed || nextActive.length != activeTickets.length) {
          activeTickets
            ..clear()
            ..addAll(nextActive);
          _saveCurrentToUserSnapshot();
          _notifySessionChanged();
        }
      });
    } finally {
      _isRefreshingTickets = false;
    }
  }

  /// Memastikan jika user sudah login tapi data lokal belum dimuat dari Supabase,
  /// otomatis menarik data khusus milik user tersebut dari Supabase
  static void ensureSessionLoaded() {
    final user = currentUser;
    if (user == null) return;
    final cleanEmail = user.email.trim().toLowerCase();
    if (_lastLoadedSessionEmail != cleanEmail && !_isLoadingUserSession) {
      unawaited(loadUserSessionFromSupabase(cleanEmail));
    }
  }

  /// Menyimpan tiket valet aktif yang baru dipesan / diperpanjang ke tabel `tickets` & mengupdate slot `malls` di Supabase
  static void syncActiveTicketToSupabase([ParkingTicket? specificTicket]) {
    final ticket = specificTicket ?? activeTicket;
    final user = currentUser;
    if (!ticket.isActive || user == null) return;

    final userEmail = user.email.trim().toLowerCase();
    final mallOccupied = occupiedSlotsForMall(ticket.locationName);
    final startedAt = (ticket.parkingStartedAt ?? DateTime.now()).toUtc();
    final bookedDurationMins = ticket.initialBookedHours * 60;
    final extendedMins = ticket.extendedHours * 60;
    final totalDurationMins = bookedDurationMins + extendedMins;
    final expiresAt = startedAt.add(Duration(minutes: totalDurationMins));

    _saveCurrentToUserSnapshot();

    final basePayload = <String, dynamic>{
      'ticket_code': ticket.ticketCode,
      'user_email': userEmail,
      'location_name': ticket.locationName,
      'pickup_lobby': ticket.pickupLobby,
      'vehicle_name': ticket.vehicleName,
      'plate_number': ticket.plateNumber,
      'vehicle_specs': ticket.vehicleSpecs,
      'vehicle_size': ticket.vehicleSize.name,
      'entry_time': ticket.entryTime,
      'parking_area': ticket.parkingArea,
      'valet_fee': ticket.valetFeeAmount,
      'hourly_rate': ticket.hourlyRate,
      'status_text': ticket.statusText,
      'is_active': ticket.isActive,
      'is_pickup_requested': ticket.isPickupRequested,
      'valet_officer_name': ticket.valetOfficerName,
      'payment_status': 'Lunas',
      'parking_started_at': startedAt.toIso8601String(),
      'frozen_elapsed_seconds': ticket.frozenElapsedSeconds,
    };

    final fullPayload = <String, dynamic>{
      ...basePayload,
      'booked_duration_minutes': bookedDurationMins,
      'extended_minutes': extendedMins,
      'parking_duration_minutes': totalDurationMins,
      'expires_at': ticket.isWaitingForParking
          ? null
          : expiresAt.toIso8601String(),
      'parking_expires_at': ticket.isWaitingForParking
          ? null
          : expiresAt.toIso8601String(),
      'extend_hourly_rate': ticket.extendHourlyRate,
      'overtime_hourly_rate': ticket.overtimeHourlyRate,
    };

    unawaited(() async {
      await _runDbOp((db) async {
        try {
          await db.from('tickets').upsert(
                fullPayload,
                onConflict: 'ticket_code',
              );
        } catch (e) {
          debugPrint(
            'Full ticket payload upsert fallback (migrasi SQL belum dijalankan): $e',
          );
          await db.from('tickets').upsert(
                basePayload,
                onConflict: 'ticket_code',
              );
        }

        await db
            .from('malls')
            .update({'occupied_slots': mallOccupied})
            .eq('name', ticket.locationName);
      });
    }());
  }

  /// Mencatat perpanjangan waktu secara atomik via RPC `extend_parking_ticket`
  /// (mengisi ledger `ticket_extensions` + memperbarui `tickets.extension_history` untuk Admin & Petugas)
  static void syncTicketExtensionToSupabase({
    required ParkingTicket ticket,
    required int addedHours,
    required int feeAmount,
    required String paymentMethod,
  }) {
    final user = currentUser;
    if (!ticket.isActive || user == null || addedHours <= 0) return;

    _saveCurrentToUserSnapshot();
    final addedMinutes = addedHours * 60;

    unawaited(() async {
      await _runDbOp((db) async {
        try {
          await db.rpc(
            'extend_parking_ticket',
            params: {
              'p_ticket_code': ticket.ticketCode,
              'p_added_minutes': addedMinutes,
              'p_payment_method': paymentMethod,
              'p_source': 'Aplikasi User',
            },
          );
        } catch (e) {
          debugPrint(
            'RPC extend_parking_ticket fallback (migrasi SQL belum dijalankan): $e',
          );
          syncActiveTicketToSupabase(ticket);
        }
      });
    }());
  }

  /// Menghitung berapa slot parkir valet (dari 15 slot) yang sedang terisi di mall tertentu secara real-time
  static int occupiedSlotsForMall(
    String mallName, {
    int maxSlots = uniformMallSlots,
  }) {
    ensureSessionLoaded();
    final key = mallName.trim().toLowerCase();
    int count = _extraActiveBookingsByMall[key] ?? 0;

    for (final t in activeTickets) {
      if (t.isActive &&
          !t.isPickupRequested &&
          t.locationName.trim().toLowerCase() == key) {
        count += 1;
      }
    }
    return count.clamp(0, maxSlots);
  }

  /// Menghitung sisa slot parkir valet yang tersedia dari 15 slot di mall tertentu secara real-time
  static int availableSlotsForMall(
    String mallName, {
    int maxSlots = uniformMallSlots,
  }) {
    final occupied = occupiedSlotsForMall(mallName, maxSlots: maxSlots);
    return (maxSlots - occupied).clamp(0, maxSlots);
  }

  /// Dipanggil saat user memesan valet baru agar status booking tercatat
  static void recordNewValetBooking(String newMallName) {
    hasBookedOnce = true;
    final newKey = newMallName.trim().toLowerCase();
    final currentNewExtra = _extraActiveBookingsByMall[newKey] ?? 0;
    if (currentNewExtra >= uniformMallSlots) {
      _extraActiveBookingsByMall[newKey] = uniformMallSlots - 1;
    }
    _saveCurrentToUserSnapshot();
  }

  /// Dipanggil saat user meminta kendaraan diantar ke lobi (setelah bayar parkir)
  static void syncPickupRequestToSupabase(ParkingTicket ticket) {
    upsertActiveTicket(ticket);
    unawaited(
      _runDbOp((db) async {
        await db.from('tickets').update({
          'status_text': ticket.statusText,
          'is_pickup_requested': true,
          'pickup_lobby': ticket.pickupLobby,
          'frozen_elapsed_seconds': ticket.frozenElapsedSeconds,
        }).eq('ticket_code', ticket.ticketCode);
      }),
    );
  }

  /// Dipanggil saat kendaraan diambil & dibayar (hanya menyelesaikan tiket mobil ini tanpa mengganggu tiket mobil lain)
  static ParkingTicket completeActiveTicket(ParkingTicket completed) {
    _silentAutoConfirmTimers.remove(completed.ticketCode)?.cancel();
    _userConfirmedCodes.add(completed.ticketCode);
    releaseValetSlot(completed.locationName);
    final finished = completed.copyWith(
      isActive: false,
      isPickupRequested: true,
      isOfficerCompleted: true,
      statusText: 'Selesai',
    );
    activeTickets.removeWhere((t) => t.ticketCode == finished.ticketCode);
    ticketHistory.removeWhere((t) => t.ticketCode == finished.ticketCode);
    ticketHistory.insert(0, finished);
    _saveCurrentToUserSnapshot();

    final mallOccupied = occupiedSlotsForMall(finished.locationName);
    unawaited(
      _runDbOp((db) async {
        await db
            .from('tickets')
            .update({
              'is_active': false,
              'status_text': 'Selesai',
              'is_pickup_requested': true,
              'frozen_elapsed_seconds': finished.frozenElapsedSeconds,
            })
            .eq('ticket_code', finished.ticketCode);

        await db
            .from('malls')
            .update({'occupied_slots': mallOccupied})
            .eq('name', finished.locationName);
      }),
    );

    _notifySessionChanged();
    return finished;
  }

  /// Dipanggil saat kendaraan diambil / selesai parkir sehingga slot parkir bertambah kembali
  static void releaseValetSlot(String mallName) {
    final key = mallName.trim().toLowerCase();
    final currentExtra = _extraActiveBookingsByMall[key] ?? 0;
    if (currentExtra > 0) {
      _extraActiveBookingsByMall[key] = currentExtra - 1;
    }
  }

  /// Untuk simulasi tambah/kurang mobil aktif secara langsung di mall tertentu
  static void adjustMallOccupiedSlots(String mallName, int delta) {
    final key = mallName.trim().toLowerCase();
    final activeAtMall = activeTickets
        .where(
          (t) =>
              t.isActive &&
              !t.isPickupRequested &&
              t.locationName.trim().toLowerCase() == key,
        )
        .length;
    final currentTotal = occupiedSlotsForMall(mallName);
    final targetTotal = (currentTotal + delta).clamp(0, uniformMallSlots);

    if (targetTotal == 0 && activeAtMall > 0) {
      for (int i = 0; i < activeTickets.length; i++) {
        final t = activeTickets[i];
        if (t.isActive &&
            !t.isPickupRequested &&
            t.locationName.trim().toLowerCase() == key) {
          activeTickets[i] = t.copyWith(isPickupRequested: true);
        }
      }
      _extraActiveBookingsByMall[key] = 0;
    } else {
      _extraActiveBookingsByMall[key] =
          (targetTotal - activeAtMall).clamp(0, uniformMallSlots);
    }

    final mallOccupied = occupiedSlotsForMall(mallName);
    unawaited(
      _runDbOp((db) async {
        await db
            .from('malls')
            .update({'occupied_slots': mallOccupied})
            .eq('name', mallName);
      }),
    );
  }

  static void resetMallSlots(String mallName) {
    final key = mallName.trim().toLowerCase();
    _extraActiveBookingsByMall.remove(key);
  }

  /// Format tanggal Bahasa Indonesia real-time mengikuti waktu dunia (contoh: "Senin, 2 November 2026")
  static String formatRealTimeFullDate([DateTime? dt]) {
    final now = dt ?? DateTime.now();
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    final dayName = days[(now.weekday - 1).clamp(0, 6)];
    final monthName = months[(now.month - 1).clamp(0, 11)];
    return '$dayName, ${now.day} $monthName ${now.year}';
  }

  /// Format tanggal singkat real-time (contoh: "2 Nov 2026")
  static String formatRealTimeShortDate([DateTime? dt]) {
    final now = dt ?? DateTime.now();
    const shortMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final m = shortMonths[(now.month - 1).clamp(0, 11)];
    return '${now.day} $m ${now.year}';
  }

  /// Sapaan otomatis mengikuti jam dunia saat ini
  static String realTimeGreeting([DateTime? dt]) {
    final hour = (dt ?? DateTime.now()).hour;
    if (hour >= 4 && hour < 11) return 'Selamat pagi';
    if (hour >= 11 && hour < 15) return 'Selamat siang';
    if (hour >= 15 && hour < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  // State Dompet PARVE & visibilitas ala m-banking
  static int walletBalance = defaultInitialBalance;
  static bool isBalanceVisible = true;
  static final List<WalletTransaction> walletTransactions = [];

  // State Profil & Pengaturan Layanan
  static Uint8List? profilePhotoBytes;
  static bool serviceNotificationsEnabled = true;

  /// Menyimpan / menghapus foto profil user ke kolom `profiles.profile_photo_base64` di Supabase
  static void updateProfilePhoto(Uint8List? bytes) {
    profilePhotoBytes = bytes;
    _saveCurrentToUserSnapshot();
    final user = currentUser;
    if (user != null) {
      final userEmail = user.email.trim().toLowerCase();
      final photoB64 = bytes != null ? base64Encode(bytes) : null;
      unawaited(() async {
        await _runDbOp((db) async {
          try {
            await db
                .from('profiles')
                .update({'profile_photo_base64': photoB64})
                .eq('email', userEmail);
          } catch (_) {}
        });
      }());
    }
    _notifySessionChanged();
  }

  static void updateProfile({
    required String fullName,
    required String phone,
    required String email,
  }) {
    final prev = currentUser;
    final updated = UserAccount(
      fullName: fullName.trim(),
      phone: phone.trim(),
      email: email.trim().toLowerCase(),
      password: prev?.password ?? 'parve1234',
      role: prev?.role ?? 'user',
    );
    if (prev != null) {
      final idx = _registeredUsers.indexWhere(
        (u) =>
            u.email == prev.email ||
            _normalizePhone(u.phone) == _normalizePhone(prev.phone),
      );
      if (idx >= 0) {
        _registeredUsers[idx] = updated;
      } else {
        _registeredUsers.add(updated);
      }
    }
    currentUser = updated;
    for (int i = 0; i < activeTickets.length; i++) {
      activeTickets[i] = activeTickets[i].copyWith(userName: updated.firstName);
    }
    _emptyPlaceholderTicket = _emptyPlaceholderTicket.copyWith(
      userName: updated.firstName,
    );
    _saveCurrentToUserSnapshot();

    unawaited(() async {
      await _runDbOp((db) async {
        await db.from('profiles').upsert({
          'full_name': updated.fullName,
          'phone': updated.phone,
          'email': updated.email,
          'password': updated.password,
          'role': updated.role,
          'wallet_balance': walletBalance,
        }, onConflict: 'email');
      });
      await syncAllCurrentStateToSupabase();
    }());
  }

  /// Saat logout, simpan snapshot akun lama lalu kosongkan state aktif
  /// agar akun berikutnya tidak pernah melihat data akun sebelumnya
  static void logout() {
    _saveCurrentToUserSnapshot();
    currentUser = null;
    _lastLoadedSessionEmail = null;
    _clearActiveSessionState();
    _notifySessionChanged();
  }

  static String get formattedWalletBalance {
    ensureSessionLoaded();
    return ParkingTicket.formatRupiah(walletBalance);
  }

  static String get displayWalletBalance =>
      isBalanceVisible ? formattedWalletBalance : 'Rp •••••••';

  static void toggleBalanceVisibility() {
    isBalanceVisible = !isBalanceVisible;
  }

  static String _currentTimeDot() {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    return '$hh.$mm';
  }

  static void topUpWallet({
    required int amount,
    required String methodShortName,
  }) {
    if (amount <= 0) return;
    walletBalance += amount;
    for (int i = 0; i < activeTickets.length; i++) {
      activeTickets[i] = activeTickets[i].copyWith(
        walletBalance: walletBalance,
      );
    }
    _emptyPlaceholderTicket = _emptyPlaceholderTicket.copyWith(
      walletBalance: walletBalance,
    );
    final trx = WalletTransaction(
      id: 'trx-${DateTime.now().millisecondsSinceEpoch}',
      title: 'Isi saldo',
      subtitle: '$methodShortName • ${_currentTimeDot()}',
      dateGroup: formatRealTimeFullDate(),
      amount: amount,
      isCredit: true,
    );
    walletTransactions.insert(0, trx);
    _saveCurrentToUserSnapshot();
    _syncWalletToSupabase(trx);
    _notifySessionChanged();
  }

  static bool deductWallet({
    required int amount,
    required String title,
    required String subtitle,
  }) {
    if (amount <= 0 || walletBalance < amount) return false;
    walletBalance -= amount;
    for (int i = 0; i < activeTickets.length; i++) {
      activeTickets[i] = activeTickets[i].copyWith(
        walletBalance: walletBalance,
      );
    }
    _emptyPlaceholderTicket = _emptyPlaceholderTicket.copyWith(
      walletBalance: walletBalance,
    );
    final trx = WalletTransaction(
      id: 'trx-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      subtitle: subtitle,
      dateGroup: formatRealTimeFullDate(),
      amount: amount,
      isCredit: false,
    );
    walletTransactions.insert(0, trx);
    _saveCurrentToUserSnapshot();
    _syncWalletToSupabase(trx);
    _notifySessionChanged();
    return true;
  }

  /// Mencatat pembayaran eksternal (QRIS / E-Wallet / Virtual Account via Midtrans Sandbox)
  /// ke tabel `wallet_transactions` di Supabase agar langsung masuk ke laporan Transaksi Admin Web
  /// tanpa mengurangi saldo Dompet PARVE user.
  static void recordExternalPaymentTransaction({
    required int amount,
    required String title,
    required String subtitle,
    required String paymentMethod,
  }) {
    if (amount <= 0) return;
    final trx = WalletTransaction(
      id: 'trx-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      subtitle: '$subtitle • $paymentMethod',
      dateGroup: formatRealTimeFullDate(),
      amount: amount,
      isCredit: false,
    );
    walletTransactions.insert(0, trx);
    _saveCurrentToUserSnapshot();

    final user = currentUser;
    if (user != null) {
      final userEmail = user.email.trim().toLowerCase();
      final basePayload = <String, dynamic>{
        'user_email': userEmail,
        'title': trx.title,
        'subtitle': trx.subtitle,
        'amount_text': trx.formattedSignedAmount,
        'is_credit': false,
      };
      final fullPayload = <String, dynamic>{
        ...basePayload,
        'amount': trx.amount,
        'payment_method': paymentMethod,
      };
      unawaited(() async {
        await _runDbOp((db) async {
          try {
            await db.from('wallet_transactions').insert(fullPayload);
          } catch (_) {
            await db.from('wallet_transactions').insert(basePayload);
          }
        });
      }());
    }
    _notifySessionChanged();
  }

  static void _syncWalletToSupabase(WalletTransaction trx) {
    final user = currentUser;
    if (user == null) return;
    final userEmail = user.email.trim().toLowerCase();
    final basePayload = <String, dynamic>{
      'user_email': userEmail,
      'title': trx.title,
      'subtitle': trx.subtitle,
      'amount_text': trx.formattedSignedAmount,
      'is_credit': trx.isCredit,
    };
    final fullPayload = <String, dynamic>{
      ...basePayload,
      'amount': trx.amount,
      'payment_method': trx.isCredit ? 'Top-Up' : 'Dompet PARVE',
    };
    unawaited(() async {
      await _runDbOp((db) async {
        try {
          await db.from('wallet_transactions').insert(fullPayload);
        } catch (_) {
          await db.from('wallet_transactions').insert(basePayload);
        }
        await db
            .from('profiles')
            .update({'wallet_balance': walletBalance})
            .eq('email', userEmail);
      });
    }());
  }

  static bool get hasRegisteredAccount => _registeredUsers.isNotEmpty;

  static List<UserAccount> get registeredUsers =>
      List.unmodifiable(_registeredUsers);

  static SavedVehicle? get primaryVehicleOrNull {
    ensureSessionLoaded();
    if (savedVehicles.isEmpty) return null;
    return savedVehicles.firstWhere(
      (v) => v.isPrimary,
      orElse: () => savedVehicles.first,
    );
  }

  static SavedVehicle get primaryVehicle =>
      primaryVehicleOrNull ?? SavedVehicle.defaultPrimary;

  static void syncTicketWithPrimaryVehicle() {
    if (savedVehicles.isEmpty) return;
    final primary = primaryVehicle;
    _emptyPlaceholderTicket = _emptyPlaceholderTicket.copyWith(
      vehicleName: primary.name,
      plateNumber: primary.plateNumber,
      vehicleSpecs: primary.specs,
      vehiclePhotoBytes: primary.photoBytes,
    );
  }

  static void addOrUpdateVehicle(SavedVehicle vehicle) {
    final idx = savedVehicles.indexWhere((v) => v.id == vehicle.id);
    final oldPlate = idx >= 0 ? savedVehicles[idx].plateNumber : null;
    if (vehicle.isPrimary) {
      for (int i = 0; i < savedVehicles.length; i++) {
        savedVehicles[i] = savedVehicles[i].copyWith(isPrimary: false);
      }
    }
    if (idx >= 0) {
      savedVehicles[idx] = vehicle;
    } else {
      savedVehicles.add(vehicle);
    }
    if (!savedVehicles.any((v) => v.isPrimary) && savedVehicles.isNotEmpty) {
      savedVehicles[0] = savedVehicles[0].copyWith(isPrimary: true);
    }

    // Ikut perbarui foto pada tiket aktif dengan plat nomor yang sama
    final targetPlateKey = normalizePlate(vehicle.plateNumber);
    for (int i = 0; i < activeTickets.length; i++) {
      if (normalizePlate(activeTickets[i].plateNumber) == targetPlateKey) {
        activeTickets[i] = activeTickets[i].copyWith(
          vehiclePhotoBytes: vehicle.photoBytes,
        );
      }
    }

    syncTicketWithPrimaryVehicle();
    _saveCurrentToUserSnapshot();

    final user = currentUser;
    if (user != null) {
      final userEmail = user.email.trim().toLowerCase();
      final photoB64 = vehicle.photoBytes != null
          ? base64Encode(vehicle.photoBytes!)
          : null;
      final basePayload = <String, dynamic>{
        'user_email': userEmail,
        'name': vehicle.name,
        'plate_number': vehicle.plateNumber,
        'color': vehicle.color,
        'year': vehicle.year,
      };
      final fullPayload = <String, dynamic>{
        ...basePayload,
        'is_primary': vehicle.isPrimary,
        'photo_base64': ?photoB64,
      };

      unawaited(() async {
        await _runDbOp((db) async {
          // Cek apakah kendaraan ini sudah ada di tabel `vehicles` (berdasarkan plat lama / baru)
          final existingRows = await db
              .from('vehicles')
              .select('id, plate_number')
              .eq('user_email', userEmail);

          String? existingDbId;
          for (final r in existingRows) {
            final rowPlate = normalizePlate((r['plate_number'] ?? '').toString());
            final rowId = (r['id'] ?? '').toString();
            if (rowId == vehicle.id ||
                rowPlate == targetPlateKey ||
                (oldPlate != null && rowPlate == normalizePlate(oldPlate))) {
              existingDbId = rowId;
              break;
            }
          }

          Future<void> writePayload(Map<String, dynamic> payload) async {
            if (existingDbId != null && existingDbId.isNotEmpty) {
              await db.from('vehicles').update(payload).eq('id', existingDbId);
            } else {
              await db.from('vehicles').insert(payload);
            }
          }

          try {
            await writePayload(fullPayload);
          } catch (e) {
            debugPrint(
              'Vehicles photo_base64 fallback (jalankan SQL migration 0004): $e',
            );
            await writePayload(basePayload);
          }
        });
      }());
    }
    _notifySessionChanged();
  }

  static void setPrimaryVehicle(String id) {
    for (int i = 0; i < savedVehicles.length; i++) {
      savedVehicles[i] = savedVehicles[i].copyWith(
        isPrimary: savedVehicles[i].id == id,
      );
    }
    syncTicketWithPrimaryVehicle();
    _saveCurrentToUserSnapshot();
    _notifySessionChanged();
  }

  static void removeVehicle(String id) {
    final removed = savedVehicles.where((v) => v.id == id).toList();
    savedVehicles.removeWhere((v) => v.id == id);
    if (!savedVehicles.any((v) => v.isPrimary) && savedVehicles.isNotEmpty) {
      savedVehicles[0] = savedVehicles[0].copyWith(isPrimary: true);
    }
    syncTicketWithPrimaryVehicle();
    _saveCurrentToUserSnapshot();

    final user = currentUser;
    if (removed.isNotEmpty && user != null) {
      final plate = removed.first.plateNumber;
      final userEmail = user.email.trim().toLowerCase();
      unawaited(
        _runDbOp((db) async {
          await db
              .from('vehicles')
              .delete()
              .eq('user_email', userEmail)
              .eq('plate_number', plate);
        }),
      );
    }
    _notifySessionChanged();
  }

  static String _normalizePhone(String input) =>
      input.replaceAll(RegExp(r'[\s\-]'), '');

  /// Membuat akun baru dengan kondisi awal 100% bersih (saldo 0, 0 kendaraan, 0 tiket)
  static UserAccount register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
    String role = 'user',
  }) {
    // Simpan snapshot user sebelumnya jika masih ada yang login
    _saveCurrentToUserSnapshot();

    final newUser = UserAccount(
      fullName: fullName.trim(),
      phone: phone.trim(),
      email: email.trim().toLowerCase(),
      password: password,
      role: role,
    );
    _registeredUsers.removeWhere(
      (u) =>
          u.email == newUser.email ||
          _normalizePhone(u.phone) == _normalizePhone(newUser.phone),
    );
    _registeredUsers.add(newUser);

    // Pastikan sesi untuk akun baru ini benar-benar bersih dari 0
    _perUserSessions[newUser.email] = _UserSessionSnapshot(
      walletBalance: defaultInitialBalance,
      activeTickets: [],
    );
    currentUser = null;
    _lastLoadedSessionEmail = null;
    _clearActiveSessionState(userName: newUser.firstName);

    unawaited(
      _runDbOp((db) async {
        await db.from('profiles').upsert({
          'full_name': newUser.fullName,
          'phone': newUser.phone,
          'email': newUser.email,
          'password': newUser.password,
          'role': newUser.role,
          'wallet_balance': defaultInitialBalance,
        }, onConflict: 'email');
      }),
    );

    _notifySessionChanged();
    return newUser;
  }

  /// Login ke akun tertentu: mengosongkan state akun sebelumnya lalu memuat
  /// khusus data milik akun yang login ini saja dari Supabase
  static UserAccount? login({
    required String identifier,
    required String password,
    required bool isEmailMode,
  }) {
    final cleanId = identifier.trim();
    for (final user in _registeredUsers) {
      final matchId = isEmailMode
          ? user.email.toLowerCase() == cleanId.toLowerCase()
          : _normalizePhone(user.phone) == _normalizePhone(cleanId);
      if (matchId && user.password == password) {
        if (currentUser != null && currentUser!.email != user.email) {
          _saveCurrentToUserSnapshot();
        }
        currentUser = user;
        _lastLoadedSessionEmail = null;
        _restoreLocalSnapshotForUser(user);
        unawaited(loadUserSessionFromSupabase(user.email));
        _notifySessionChanged();
        return user;
      }
    }
    return null;
  }

  static void reset() {
    _cancelAllSilentAutoConfirmTimers();
    _registeredUsers.clear();
    _perUserSessions.clear();
    currentUser = null;
    profilePhotoBytes = null;
    serviceNotificationsEnabled = true;
    AppColors.setDarkMode(false);
    walletBalance = defaultInitialBalance;
    isBalanceVisible = true;
    walletTransactions.clear();
    savedVehicles.clear();
    activeTickets.clear();
    _extraActiveBookingsByMall.clear();
    ticketHistory.clear();
    hasBookedOnce = false;
    _lastLoadedSessionEmail = null;
    _emptyPlaceholderTicket = ParkingTicket.createEmptyInitial();
  }
}
