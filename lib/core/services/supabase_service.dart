import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/ticket_data.dart';

/// Service Backend Terpusat PARVE Petugas
/// Tersinkronisasi langsung dengan tabel `tickets`, `malls`, `profiles`, dan `valet_officers`
/// pada project Supabase yang sama dengan Aplikasi User & Web Admin.
class SupabaseService {
  SupabaseService._internal();
  static final SupabaseService instance = SupabaseService._internal();

  SupabaseClient? _client;
  bool _isConfigured = false;
  bool _isSupabaseInitialized = false;

  String _url = SupabaseConfig.url;
  String _anonKey = SupabaseConfig.anonKey;

  String get url => _url;
  String get anonKey => _anonKey;
  bool get isConfigured => _isConfigured && _client != null;
  SupabaseClient? get client => _client;

  final StreamController<List<ValetVehicle>> _vehiclesController =
      StreamController<List<ValetVehicle>>.broadcast();
  final StreamController<List<OfficerNotification>> _notificationController =
      StreamController<List<OfficerNotification>>.broadcast();

  final List<ValetVehicle> _currentVehicles =
      ValetVehicle.generateSampleVehicles();
  late final List<OfficerNotification> _currentNotifications =
      OfficerNotification.generateInitialNotifications(_currentVehicles);

  StreamSubscription? _ticketsRealtimeSub;
  Timer? _periodicSyncTimer;

  List<ValetVehicle> get currentVehicles =>
      List.unmodifiable(_currentVehicles);
  List<OfficerNotification> get currentNotifications =>
      List.unmodifiable(_currentNotifications);

  /// Inisialisasi koneksi ke Supabase PARVE
  Future<bool> initialize({String? url, String? anonKey}) async {
    final targetUrl = (url ?? _url).trim();
    final targetKey = (anonKey ?? _anonKey).trim();

    if (targetUrl.isEmpty ||
        targetKey.isEmpty ||
        targetUrl.contains('YOUR_PROJECT_REF')) {
      _isConfigured = false;
      _emitAll();
      return false;
    }

    try {
      _url = targetUrl;
      _anonKey = targetKey;

      if (!_isSupabaseInitialized) {
        try {
          await Supabase.initialize(
            url: _url,
            // ignore: deprecated_member_use
            anonKey: _anonKey,
            debug: false,
          );
          _isSupabaseInitialized = true;
          _client = Supabase.instance.client;
        } catch (_) {
          _client = SupabaseClient(_url, _anonKey);
        }
      } else {
        _client = SupabaseClient(_url, _anonKey);
      }

      _isConfigured = true;
      await fetchAndSyncTickets();
      _subscribeToRealtimeTickets();

      _periodicSyncTimer?.cancel();
      _periodicSyncTimer = Timer.periodic(
        const Duration(seconds: 6),
        (_) => fetchAndSyncTickets(),
      );

      return true;
    } catch (e) {
      debugPrint('[SupabaseService] Gagal inisialisasi Supabase: $e');
      _isConfigured = false;
      _emitAll();
      return false;
    }
  }

  Stream<List<ValetVehicle>> streamVehicles() {
    _emitAll();
    return _vehiclesController.stream;
  }

  Stream<List<OfficerNotification>> streamNotifications() {
    _emitAll();
    return _notificationController.stream;
  }

  void _emitAll() {
    if (!_vehiclesController.isClosed) {
      _vehiclesController.add(List.unmodifiable(_currentVehicles));
    }
    if (!_notificationController.isClosed) {
      _notificationController.add(List.unmodifiable(_currentNotifications));
    }
  }

  /// Menarik seluruh tiket dari tabel `tickets` & profil user dari `profiles` di Supabase
  Future<void> fetchAndSyncTickets() async {
    if (!isConfigured || _client == null) return;

    try {
      final profilesMap = <String, Map<String, dynamic>>{};
      try {
        final profileRows = await _client!.from('profiles').select();
        for (final p in profileRows) {
          final email = (p['email'] ?? '').toString().trim().toLowerCase();
          if (email.isNotEmpty) {
            profilesMap[email] = Map<String, dynamic>.from(p);
          }
        }
      } catch (_) {}

      final ticketRows = await _client!
          .from('tickets')
          .select()
          .order('created_at', ascending: false);

      if (ticketRows.isNotEmpty) {
        final mappedVehicles = <ValetVehicle>[];
        for (final row in ticketRows) {
          mappedVehicles.add(
            ValetVehicle.fromSupabaseRow(
              Map<String, dynamic>.from(row),
              profilesByEmail: profilesMap,
            ),
          );
        }

        _currentVehicles
          ..clear()
          ..addAll(mappedVehicles);

        final preservedWarnings =
            _currentNotifications.where((n) => n.isWarning).toList();

        _currentNotifications
          ..clear()
          ..addAll(preservedWarnings)
          ..addAll(
            OfficerNotification.generateInitialNotifications(_currentVehicles),
          );

        _emitAll();
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAndSyncTickets: $e');
    }
  }

  /// Realtime listener pada tabel `tickets` Supabase
  void _subscribeToRealtimeTickets() {
    if (!isConfigured || _client == null) return;

    _ticketsRealtimeSub?.cancel();
    try {
      _ticketsRealtimeSub = _client!
          .from('tickets')
          .stream(primaryKey: ['ticket_code'])
          .listen(
            (_) {
              fetchAndSyncTickets();
            },
            onError: (err) {
              debugPrint('[SupabaseService] Realtime stream notice: $err');
            },
          );
    } catch (e) {
      debugPrint('[SupabaseService] Gagal subscribe stream tickets: $e');
    }
  }

  /// Update status kendaraan dari Petugas ke tabel `tickets` & `malls` di Supabase
  Future<void> updateVehicleInSupabase(
    ValetVehicle updatedVehicle, {
    OfficerNotification? notification,
  }) async {
    final idx = _currentVehicles.indexWhere(
      (v) =>
          v.ticketNumber == updatedVehicle.ticketNumber ||
          v.id == updatedVehicle.id,
    );
    if (idx >= 0) {
      _currentVehicles[idx] = updatedVehicle;
    } else {
      _currentVehicles.insert(0, updatedVehicle);
    }

    if (notification != null) {
      _currentNotifications.insert(0, notification);
    }
    _emitAll();

    if (!isConfigured || _client == null) return;

    try {
      final bool isActive =
          updatedVehicle.status != ValetVehicleStatus.sudahDiambil;
      final bool isPickupReq =
          updatedVehicle.status == ValetVehicleStatus.mauDiambil ||
              updatedVehicle.status == ValetVehicleStatus.sudahDiambil;

      final String dbStatusText = switch (updatedVehicle.status) {
        ValetVehicleStatus.akanDatang => 'Menunggu Parkir',
        ValetVehicleStatus.terparkir => 'Terparkir aman',
        ValetVehicleStatus.mauDiambil => 'Siap di lobi',
        ValetVehicleStatus.sudahDiambil => 'Selesai',
      };

      final String dbParkingArea = updatedVehicle.slot.contains('•')
          ? updatedVehicle.slot
          : 'B1 • Zona Valet ${updatedVehicle.slot}';

      final updatePayload = <String, dynamic>{
        'parking_area': dbParkingArea,
        'status_text': dbStatusText,
        'is_active': isActive,
        'is_pickup_requested': isPickupReq,
        'valet_officer_name': updatedVehicle.officerName,
      };
      if (updatedVehicle.status == ValetVehicleStatus.terparkir) {
        updatePayload['parking_started_at'] =
            (updatedVehicle.parkingStartedAt ?? DateTime.now())
                .toUtc()
                .toIso8601String();
      }

      await _client!
          .from('tickets')
          .update(updatePayload)
          .eq('ticket_code', updatedVehicle.ticketNumber);

      await _recalculateMallOccupiedSlots(updatedVehicle.locationName);
    } catch (e) {
      debugPrint('[SupabaseService] Gagal update tiket ke Supabase: $e');
    }
  }

  /// Menambahkan notifikasi lokal (mis. peringatan waktu parkir mau habis) tanpa duplikasi ID
  void addNotification(OfficerNotification notification) {
    final exists = _currentNotifications.any((n) => n.id == notification.id);
    if (exists) return;
    _currentNotifications.insert(0, notification);
    _emitAll();
  }

  /// Menambahkan tiket kedatangan kendaraan baru (Walk-in / Drop-off Lobi) ke Supabase
  Future<void> insertWalkInVehicleToSupabase(
    ValetVehicle newVehicle, {
    OfficerNotification? notification,
  }) async {
    _currentVehicles.insert(0, newVehicle);
    if (notification != null) {
      _currentNotifications.insert(0, notification);
    }
    _emitAll();

    if (!isConfigured || _client == null) return;

    try {
      await _client!.from('tickets').upsert({
        'ticket_code': newVehicle.ticketNumber,
        'user_email': newVehicle.userEmail.isNotEmpty
            ? newVehicle.userEmail
            : '${newVehicle.driverName.toLowerCase().replaceAll(' ', '.')}@parve.id',
        'location_name': newVehicle.locationName,
        'pickup_lobby': newVehicle.pickupLobby,
        'vehicle_name': newVehicle.vehicleModel.split('·').first.trim(),
        'plate_number': newVehicle.plateNumber,
        'vehicle_specs': '${newVehicle.color} • 2025',
        'vehicle_size': 'large',
        'entry_time': newVehicle.entryTime,
        'parking_area': newVehicle.slot == 'Menunggu Slot'
            ? 'Menunggu Penempatan Slot'
            : 'B1 • Zona Valet ${newVehicle.slot}',
        'valet_fee': newVehicle.valetFee,
        'hourly_rate': newVehicle.hourlyRate,
        'status_text': newVehicle.status == ValetVehicleStatus.akanDatang
            ? 'Menunggu Parkir'
            : 'Terparkir aman',
        'is_active': true,
        'is_pickup_requested': false,
        'valet_officer_name': newVehicle.officerName,
        'payment_status': newVehicle.paymentStatus,
        'parking_started_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'ticket_code');

      await _recalculateMallOccupiedSlots(newVehicle.locationName);
    } catch (e) {
      debugPrint('[SupabaseService] Gagal insert tiket baru ke Supabase: $e');
    }
  }

  /// Hitung ulang jumlah slot terisi di mall terkait dan sinkronkan ke tabel `malls`
  Future<void> _recalculateMallOccupiedSlots(String mallName) async {
    if (!isConfigured || _client == null) return;
    try {
      final activeCount = _currentVehicles
          .where(
            (v) =>
                v.locationName.toLowerCase() == mallName.toLowerCase() &&
                v.status != ValetVehicleStatus.sudahDiambil,
          )
          .length
          .clamp(0, 15);

      await _client!
          .from('malls')
          .update({'occupied_slots': activeCount})
          .eq('name', mallName);
    } catch (_) {}
  }

  Future<void> sendNotification(OfficerNotification notification) async {
    _currentNotifications.insert(0, notification);
    _emitAll();
  }

  static const String sqlSchema = '''
-- ============================================================
-- Skema Database Terpadu PARVE (User, Petugas, dan Web Admin)
-- Project: https://wwjwytezxckcfcooyxlk.supabase.co
-- ============================================================

ALTER TABLE public.tickets 
ADD COLUMN IF NOT EXISTS is_pickup_requested BOOLEAN DEFAULT false,
ADD COLUMN IF NOT EXISTS valet_officer_name TEXT DEFAULT 'Andi Saputra',
ADD COLUMN IF NOT EXISTS payment_status TEXT DEFAULT 'Lunas';

CREATE TABLE IF NOT EXISTS public.valet_officers (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  mall_name TEXT NOT NULL,
  shift TEXT DEFAULT 'Shift 08.00–16.00',
  created_at TIMESTAMPTZ DEFAULT NOW()
);
''';

  void dispose() {
    _ticketsRealtimeSub?.cancel();
    _periodicSyncTimer?.cancel();
    _vehiclesController.close();
    _notificationController.close();
  }
}
