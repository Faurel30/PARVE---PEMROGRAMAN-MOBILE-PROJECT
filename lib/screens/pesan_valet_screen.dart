import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_colors.dart';
import '../models/auth_store.dart';
import '../models/booking_models.dart';
import '../models/ticket_model.dart';
import '../widgets/booking_step_header.dart';
import '../widgets/ticket_card.dart';
import '../widgets/vehicle_illustration.dart';
import 'ambil_kendaraan_screen.dart';
import 'kendaraan_saya_screen.dart';
import 'konfirmasi_bayar_screen.dart';

class PesanValetScreen extends StatefulWidget {
  final ValetLocation? initialLocation;

  const PesanValetScreen({super.key, this.initialLocation});

  @override
  State<PesanValetScreen> createState() => _PesanValetScreenState();
}

class _PesanValetScreenState extends State<PesanValetScreen> {
  static const List<int> _durationPresets = [1, 2, 3, 4, 6];

  late ValetLocation _selectedLocation =
      widget.initialLocation ?? ValetLocation.presets.first;
  late String _selectedVehicleId = AuthStore.primaryVehicle.id;
  TimeOfDay _arrivalTimeOfDay = TimeOfDay.now();
  int _bookedHours = 2;

  String get _arrivalHour {
    final hh = _arrivalTimeOfDay.hour.toString().padLeft(2, '0');
    final mm = _arrivalTimeOfDay.minute.toString().padLeft(2, '0');
    return '$hh.$mm';
  }

  String get _estimatedFinishHour {
    final totalMin =
        _arrivalTimeOfDay.hour * 60 + _arrivalTimeOfDay.minute + _bookedHours * 60;
    final endH = (totalMin ~/ 60) % 24;
    final endM = totalMin % 60;
    return '${endH.toString().padLeft(2, '0')}.${endM.toString().padLeft(2, '0')} WIB';
  }

  int get _prepaidParkingFee => _bookedHours * ParkingTicket.defaultHourlyRate;
  int get _totalUpfrontFee =>
      ParkingTicket.defaultValetFee + _prepaidParkingFee;

  SavedVehicle get _selectedVehicle {
    return AuthStore.savedVehicles.firstWhere(
      (v) => v.id == _selectedVehicleId,
      orElse: () => AuthStore.primaryVehicle,
    );
  }

  /// Tiket aktif yang sedang berjalan untuk mobil yang saat ini dipilih (jika ada)
  ParkingTicket? get _conflictingActiveTicket {
    if (AuthStore.savedVehicles.isEmpty) return null;
    return AuthStore.findActiveTicketForPlate(_selectedVehicle.plateNumber);
  }

  /// Memilih kendaraan yang belum memiliki tiket aktif setelah kembali dari KendaraanSayaScreen
  void _selectBestAvailableVehicle({String? preferId}) {
    if (AuthStore.savedVehicles.isEmpty) return;
    if (preferId != null &&
        AuthStore.savedVehicles.any((v) => v.id == preferId)) {
      _selectedVehicleId = preferId;
      return;
    }
    for (final v in AuthStore.savedVehicles.reversed) {
      if (!AuthStore.hasActiveTicketForPlate(v.plateNumber)) {
        _selectedVehicleId = v.id;
        return;
      }
    }
    _selectedVehicleId = AuthStore.primaryVehicle.id;
  }

  void _pickLocation() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Pilih Lokasi Valet',
                  style: TextStyle(
                    color: AppColors.darkPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final loc in ValetLocation.presets)
                ListTile(
                  enabled: loc.canBookValet,
                  leading: Icon(
                    Icons.location_on_outlined,
                    color: loc.canBookValet
                        ? AppColors.navActive
                        : AppColors.textMuted,
                  ),
                  title: Text(
                    loc.name,
                    style: TextStyle(
                      color: loc.canBookValet
                          ? AppColors.darkPrimary
                          : AppColors.textMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    loc.canBookValet
                        ? '${loc.lobbySubtitle} • ${loc.availableSlots}/${loc.totalSlots} slot • Petugas ${loc.assignedOfficer?.name ?? "-"}'
                        : '${loc.lobbySubtitle} • ${loc.parkingStatusLabel}',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12.0),
                  ),
                  trailing: loc.id == _selectedLocation.id
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.navActive,
                        )
                      : (!loc.canBookValet
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                loc.parkingStatusLabel,
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          : null),
                  onTap: loc.canBookValet
                      ? () {
                          setState(() => _selectedLocation = loc);
                          Navigator.pop(ctx);
                        }
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickOrManageVehicle() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pilih Kendaraan',
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              for (final veh in AuthStore.savedVehicles) ...[
                Builder(
                  builder: (_) {
                    final activeForCar = AuthStore.findActiveTicketForPlate(
                      veh.plateNumber,
                    );
                    final isCarActive = activeForCar != null;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.directions_car_outlined,
                        color: isCarActive
                            ? const Color(0xFFD93838)
                            : AppColors.navActive,
                      ),
                      title: Text(
                        '${veh.name} (${veh.plateNumber})',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        isCarActive
                            ? 'Tiket aktif • ${activeForCar.locationName} (${activeForCar.ticketCode})'
                            : veh.specs,
                        style: TextStyle(
                          color: isCarActive
                              ? const Color(0xFFD93838)
                              : AppColors.textMuted,
                          fontSize: 12.0,
                        ),
                      ),
                      trailing: isCarActive
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDECEC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'Aktif',
                                style: TextStyle(
                                  color: Color(0xFFD93838),
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : (veh.id == _selectedVehicle.id
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.navActive,
                                  )
                                : null),
                      onTap: () {
                        setState(() => _selectedVehicleId = veh.id);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ],
              Divider(height: 18, color: AppColors.divider),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.darkPrimary,
                  side: BorderSide(color: AppColors.cardBorder),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const KendaraanSayaScreen(),
                    ),
                  );
                  if (mounted) {
                    setState(() {
                      _selectBestAvailableVehicle();
                    });
                  }
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                label: const Text('Tambah / Kelola Kendaraan'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickArrivalTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _arrivalTimeOfDay,
      helpText: 'Pilih jam kedatangan Anda',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                    primary: AppColors.goldButton,
                    onPrimary: AppColors.onGold,
                    surface: AppColors.surface,
                    onSurface: AppColors.darkPrimary,
                  ),
            ),
            child: child!,
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _arrivalTimeOfDay = picked);
    }
  }

  void _openExistingActiveTicket(ParkingTicket ticket) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AmbilKendaraanScreen(
          ticket: ticket,
          onTicketUpdated: (_) {
            if (mounted) setState(() {});
          },
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  void _goToPayment() {
    if (!_selectedLocation.canBookValet) {
      final isNoOfficer = !_selectedLocation.isOfficerOnDuty ||
          !_selectedLocation.isMallOpen;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            isNoOfficer
                ? 'Belum ada petugas valet bertugas'
                : 'Slot valet sedang penuh',
            style: TextStyle(
              color: AppColors.darkPrimary,
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            isNoOfficer
                ? 'Layanan parkir valet di ${_selectedLocation.name} belum tersedia karena belum ada petugas yang bertugas.\n\n'
                    'Petugas valet bertugas setiap hari mulai pukul 08.00 – 22.00 WIB mengikuti waktu real-time.'
                : 'Seluruh 15 slot parkir valet di ${_selectedLocation.name} sedang terisi penuh.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13.0,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      return;
    }

    if (AuthStore.savedVehicles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Silakan tambahkan kendaraan Anda terlebih dahulu sebelum memesan valet.',
          ),
          action: SnackBarAction(
            label: 'Tambah',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const KendaraanSayaScreen(),
                ),
              );
              if (mounted && AuthStore.savedVehicles.isNotEmpty) {
                setState(() {
                  _selectBestAvailableVehicle();
                });
              }
            },
          ),
        ),
      );
      return;
    }

    final conflict = _conflictingActiveTicket;
    if (conflict != null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Mobil ini sedang memiliki tiket aktif',
            style: TextStyle(
              color: AppColors.darkPrimary,
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            '${_selectedVehicle.name} (${_selectedVehicle.plateNumber}) masih aktif di '
            '${conflict.locationName} (${conflict.ticketCode}).\n\n'
            'Anda tidak dapat membuat tiket baru untuk mobil yang sama sampai tiket aktif selesai. '
            'Silakan pilih atau tambahkan mobil lain jika ingin memesan valet di waktu yang sama.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13.0,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _openExistingActiveTicket(conflict);
              },
              child: Text(
                'Lihat tiket aktif',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.goldButton,
                foregroundColor: AppColors.onGold,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _pickOrManageVehicle();
              },
              child: const Text('Ganti / tambah mobil'),
            ),
          ],
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KonfirmasiBayarScreen(
          location: _selectedLocation,
          vehicle: _selectedVehicle,
          arrivalDateLabel: AuthStore.formatRealTimeShortDate(),
          arrivalHour: _arrivalHour,
          bookedHours: _bookedHours,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = _selectedVehicle;
    final conflictTicket = _conflictingActiveTicket;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppColors.pageOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.bgPage,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(21, 12, 21, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const BookingTopBar(title: 'Pesan valet'),
                      const SizedBox(height: 18),
                      const BookingStepIndicator(currentStep: 1),
                      const SizedBox(height: 14),
                      _buildLocationCard(),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Kendaraan Anda',
                            style: TextStyle(
                              color: AppColors.darkPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          GestureDetector(
                            onTap: _pickOrManageVehicle,
                            child: Text(
                              'Ganti',
                              style: TextStyle(
                                color: AppColors.navActive,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildVehicleCard(vehicle),
                      if (conflictTicket != null) ...[
                        const SizedBox(height: 10),
                        _buildActiveVehicleWarningBanner(conflictTicket),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        'Waktu kedatangan',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildArrivalTimeField(),
                      const SizedBox(height: 18),
                      Text(
                        'Ingin parkir berapa lama?',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildDurationPickerCard(),
                      const SizedBox(height: 16),
                      _buildTariffSummaryCard(),
                    ],
                  ),
                ),
              ),
              BookingStickyBottomBar(
                icon: !_selectedLocation.canBookValet
                    ? Icons.schedule_rounded
                    : (conflictTicket != null
                          ? Icons.swap_horiz_rounded
                          : Icons.arrow_forward_rounded),
                label: !_selectedLocation.canBookValet
                    ? (!_selectedLocation.isOfficerOnDuty ||
                              !_selectedLocation.isMallOpen
                          ? 'Petugas belum bertugas · Buka 08.00 WIB'
                          : 'Slot valet penuh di lokasi ini')
                    : (conflictTicket != null
                          ? 'Mobil ini sedang aktif · Pilih mobil lain'
                          : 'Lanjut ke pembayaran · ${ParkingTicket.formatRupiah(_totalUpfrontFee)}'),
                onTap: _goToPayment,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveVehicleWarningBanner(ParkingTicket conflict) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.isDark
            ? const Color(0xFF331D1D)
            : const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFE05252).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFFD93838),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Mobil ${conflict.plateNumber} sudah memiliki tiket aktif (${conflict.ticketCode} di ${conflict.locationName}). Gunakan mobil lain untuk memesan tiket baru di waktu yang sama.',
                  style: const TextStyle(
                    color: Color(0xFFD93838),
                    fontSize: 11.8,
                    height: 1.38,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              GestureDetector(
                onTap: _pickOrManageVehicle,
                child: const Text(
                  'Ganti / tambah mobil',
                  style: TextStyle(
                    color: Color(0xFFD93838),
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: Color(0xFFD93838),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              GestureDetector(
                onTap: () => _openExistingActiveTicket(conflict),
                child: Text(
                  'Buka tiket aktif',
                  style: TextStyle(
                    color: AppColors.darkPrimary,
                    fontSize: 11.8,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard() {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset(
              _selectedLocation.imageAsset,
              height: 136,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.navPillBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.location_on_outlined,
                  color: AppColors.navActive,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedLocation.name,
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 15.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedLocation.lobbySubtitle,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Builder(
            builder: (_) {
              final officer = _selectedLocation.assignedOfficer;
              final onDuty = _selectedLocation.isOfficerOnDuty &&
                  _selectedLocation.isMallOpen;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: onDuty
                      ? AppColors.surfaceSubtle
                      : (AppColors.isDark
                            ? const Color(0xFF331D1D)
                            : const Color(0xFFFDECEC)),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: onDuty
                        ? AppColors.cardBorder
                        : const Color(0xFFE05252).withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      onDuty
                          ? Icons.badge_outlined
                          : Icons.person_off_outlined,
                      size: 16,
                      color: onDuty
                          ? AppColors.navActive
                          : const Color(0xFFD93838),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        onDuty && officer != null
                            ? 'Petugas bertugas: ${officer.name} (${officer.officerId}) • 08.00–22.00 WIB'
                            : 'Tidak ada petugas bertugas saat ini • Valet buka 08.00 WIB (real-time)',
                        style: TextStyle(
                          color: onDuty
                              ? AppColors.darkPrimary
                              : const Color(0xFFD93838),
                          fontSize: 11.4,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 11),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StatusBadge(
                text: _selectedLocation.canBookValet
                    ? 'Valet tersedia • ${_selectedLocation.availableSlots} slot'
                    : _selectedLocation.parkingStatusLabel,
                isActive: _selectedLocation.canBookValet,
              ),
              GestureDetector(
                onTap: _pickLocation,
                child: Text(
                  'Ganti lokasi',
                  style: TextStyle(
                    color: AppColors.navActive,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleCard(SavedVehicle vehicle) {
    if (AuthStore.savedVehicles.isEmpty) {
      return GestureDetector(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const KendaraanSayaScreen(),
            ),
          );
          if (mounted && AuthStore.savedVehicles.isNotEmpty) {
            setState(() {
              _selectedVehicleId = AuthStore.primaryVehicle.id;
            });
          }
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.cardBorder, width: 1.2),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.navPillBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.add_circle_outline_rounded,
                  color: AppColors.navActive,
                  size: 22,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Belum ada kendaraan tersimpan',
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Ketuk di sini untuk menambahkan kendaraan Anda terlebih dahulu.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.0,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.navActive,
                size: 22,
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _pickOrManageVehicle,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.cardBorder, width: 1.2),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 88,
              height: 48,
              child: Center(
                child: AnimatedVehicleIllustration(
                  photoBytes: vehicle.photoBytes,
                  width: 84,
                  height: 48,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vehicle.name,
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 15.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    vehicle.plateNumber,
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 13.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    vehicle.specs,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArrivalTimeField() {
    return GestureDetector(
      onTap: _pickArrivalTime,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder, width: 1.2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Hari ini, ${AuthStore.formatRealTimeShortDate()} • $_arrivalHour WIB',
              style: TextStyle(
                color: AppColors.darkPrimary,
                fontSize: 13.8,
                fontWeight: FontWeight.w500,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Ubah jam',
                  style: TextStyle(
                    color: AppColors.navActive,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.access_time_rounded,
                  color: AppColors.navActive,
                  size: 18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDurationPickerCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$_bookedHours jam parkir',
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Estimasi selesai pukul $_estimatedFinishHour',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 11.6,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildDurationStepBtn(
                    icon: Icons.remove_rounded,
                    enabled: _bookedHours > 1,
                    onTap: () => setState(() => _bookedHours--),
                  ),
                  const SizedBox(width: 8),
                  _buildDurationStepBtn(
                    icon: Icons.add_rounded,
                    enabled: _bookedHours < 12,
                    onTap: () => setState(() => _bookedHours++),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _durationPresets.map((hrs) {
              final isSelected = _bookedHours == hrs;
              return GestureDetector(
                onTap: () => setState(() => _bookedHours = hrs),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.heroDark
                        : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.heroDark
                          : AppColors.cardBorder,
                    ),
                  ),
                  child: Text(
                    '$hrs jam',
                    style: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : AppColors.darkPrimary,
                      fontSize: 12.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildDurationStepBtn({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: enabled ? AppColors.navPillBg : AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 19,
            color: enabled ? AppColors.navActive : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildTariffSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TicketDetailRow(
            label: 'Layanan valet',
            value: ParkingTicket.formatRupiah(ParkingTicket.defaultValetFee),
          ),
          const SizedBox(height: 11),
          TicketDetailRow(
            label: 'Parkir gedung ($_bookedHours jam × Rp5.000)',
            value: ParkingTicket.formatRupiah(_prepaidParkingFee),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          TicketDetailRow(
            label: 'Total dibayar di awal',
            value: ParkingTicket.formatRupiah(_totalUpfrontFee),
            isHighlight: true,
          ),
          const SizedBox(height: 10),
          Text(
            'Anda dapat memperpanjang (extend) waktu parkir sebesar Rp15.000/jam sebelum habis. Jika melewati batas tanpa extend, berlaku biaya akumulasi Rp20.000/jam.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11.4, height: 1.38),
          ),
        ],
      ),
    );
  }
}
