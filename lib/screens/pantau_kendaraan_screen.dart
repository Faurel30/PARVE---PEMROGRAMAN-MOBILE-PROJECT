import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_colors.dart';
import '../models/auth_store.dart';
import '../models/ticket_model.dart';
import '../widgets/booking_step_header.dart';
import '../widgets/ticket_card.dart';
import '../widgets/vehicle_illustration.dart';
import 'ambil_kendaraan_screen.dart';
import 'extend_waktu_screen.dart';
import 'konfirmasi_terima_mobil_screen.dart';

class PantauKendaraanScreen extends StatefulWidget {
  final ParkingTicket ticket;
  final ValueChanged<ParkingTicket>? onTicketUpdated;

  const PantauKendaraanScreen({
    super.key,
    required this.ticket,
    this.onTicketUpdated,
  });

  @override
  State<PantauKendaraanScreen> createState() => _PantauKendaraanScreenState();
}

class _PantauKendaraanScreenState extends State<PantauKendaraanScreen> {
  late ParkingTicket _ticket = widget.ticket;
  Timer? _liveTimer;
  Timer? _syncTimer;

  void _onSessionChanged() {
    if (!mounted) return;
    final latest = AuthStore.findActiveTicketByCode(_ticket.ticketCode);
    if (latest != null) {
      setState(() => _ticket = latest);
      widget.onTicketUpdated?.call(latest);
    }
  }

  @override
  void initState() {
    super.initState();
    _ensureLiveTimerStarted();
    AuthStore.sessionNotifier.addListener(_onSessionChanged);
    AuthStore.refreshActiveTicketsFromSupabase();
    _liveTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          !_ticket.isWaitingForParking &&
          _ticket.frozenElapsedSeconds == null) {
        setState(() {});
      }
    });
    _syncTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && _ticket.isActive) {
        AuthStore.refreshActiveTicketsFromSupabase();
      }
    });
  }

  void _ensureLiveTimerStarted() {
    if (_ticket.isWaitingForParking) return;
    if (_ticket.parkingStartedAt == null &&
        _ticket.frozenElapsedSeconds == null) {
      _updateTicket(
        _ticket.copyWith(
          parkingStartedAt: DateTime.now(),
        ),
      );
    }
  }

  @override
  void dispose() {
    AuthStore.sessionNotifier.removeListener(_onSessionChanged);
    _liveTimer?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _updateTicket(ParkingTicket updated) {
    setState(() => _ticket = updated);
    AuthStore.upsertActiveTicket(updated);
    widget.onTicketUpdated?.call(updated);
  }

  void _simulateRemaining(Duration? targetRemaining, {Duration? overtime}) {
    if (_ticket.frozenElapsedSeconds != null) return;
    final totalAllowed = Duration(hours: _ticket.bookedHours);
    DateTime newStart;
    if (overtime != null) {
      newStart = DateTime.now().subtract(totalAllowed + overtime);
    } else if (targetRemaining != null) {
      final elapsed = totalAllowed - targetRemaining;
      newStart = DateTime.now().subtract(
        elapsed.isNegative ? Duration.zero : elapsed,
      );
    } else {
      newStart = DateTime.now();
    }
    _updateTicket(_ticket.copyWith(parkingStartedAt: newStart));
    if (_ticket.isExpiringSoon) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Peringatan: Sisa waktu parkir kurang dari 30 menit (${_ticket.remainingShortText}).',
            ),
            action: SnackBarAction(
              label: 'Extend',
              textColor: AppColors.goldButton,
              onPressed: _openExtendWaktu,
            ),
          ),
        );
    }
  }

  void _cycleVehicleCategory() {
    final nextSize = switch (_ticket.vehicleSize) {
      VehicleSize.large => VehicleSize.small,
      VehicleSize.small => VehicleSize.medium,
      VehicleSize.medium => VehicleSize.large,
    };
    final preset = ParkingTicket.vehiclePresets[nextSize]!;
    _updateTicket(
      _ticket.copyWith(
        vehicleSize: nextSize,
        vehicleName: preset.name,
        vehicleSpecs: preset.specs,
      ),
    );
  }

  void _showContactOfficerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hubungi ${_ticket.valetOfficerName}',
              style: TextStyle(
                color: AppColors.darkPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Petugas valet terverifikasi untuk tiket ${_ticket.ticketCode} '
              '(${_ticket.vehicleName} • ${_ticket.plateNumber}).',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.goldButton,
                  foregroundColor: AppColors.onGold,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.call_outlined, size: 18),
                label: const Text('Panggilan Suara Dalam Aplikasi'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openExtendWaktu() async {
    final updated = await Navigator.push<ParkingTicket>(
      context,
      MaterialPageRoute(
        builder: (context) => ExtendWaktuScreen(
          ticket: _ticket,
          onTicketUpdated: _updateTicket,
        ),
      ),
    );
    if (updated != null && mounted) {
      _updateTicket(updated);
    }
  }

  Future<void> _openAmbilKendaraan() async {
    final updated = await Navigator.push<ParkingTicket>(
      context,
      MaterialPageRoute(
        builder: (context) => AmbilKendaraanScreen(
          ticket: _ticket,
          onTicketUpdated: _updateTicket,
        ),
      ),
    );
    if (updated != null && mounted) {
      _updateTicket(updated);
    }
  }

  Future<void> _openKonfirmasiTerimaMobil() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => KonfirmasiTerimaMobilScreen(
          ticket: _ticket,
          remainingBalanceAfterPay: AuthStore.walletBalance,
          onTicketUpdated: _updateTicket,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  padding: const EdgeInsets.fromLTRB(21, 12, 21, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      BookingTopBar(
                        title: 'Pantau kendaraan',
                        onBack: () => Navigator.pop(context, _ticket),
                      ),
                      const SizedBox(height: 16),
                      _buildStatusHeaderRow(),
                      const SizedBox(height: 12),
                      _buildParkingMapCard(),
                      const SizedBox(height: 14),
                      _buildVehicleLocationCard(),
                      const SizedBox(height: 18),
                      Text(
                        'Perjalanan kendaraan',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildJourneyCard(),
                      const SizedBox(height: 12),
                      _buildOfficerCard(),
                    ],
                  ),
                ),
              ),
              BookingStickyBottomBar(
                icon: _ticket.isPickupRequested
                    ? Icons.check_circle_outline_rounded
                    : Icons.directions_car_outlined,
                label: _ticket.isPickupRequested
                    ? 'Konfirmasi Penerimaan Mobil'
                    : (_ticket.dueAtPickupFee > 0
                          ? 'Ambil kendaraan · ${_ticket.formattedDueAtPickupFee}'
                          : 'Ambil kendaraan · Lunas'),
                onTap: _ticket.isPickupRequested
                    ? _openKonfirmasiTerimaMobil
                    : _openAmbilKendaraan,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusHeaderRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        StatusBadge(text: _ticket.statusText, isActive: true),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 13.5,
              color: AppColors.navActive,
            ),
            const SizedBox(width: 4),
            Text(
              _ticket.isOvertime
                  ? 'Lewat batas • +${_ticket.overtimeStopwatchText}'
                  : 'Sisa waktu • ${_ticket.countdownText}',
              style: TextStyle(
                color: _ticket.isOvertime
                    ? const Color(0xFFD93838)
                    : AppColors.navActive,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildParkingMapCard() {
    final mapBg = AppColors.isDark
        ? const Color(0xFF232722)
        : const Color(0xFFEAECE6);
    final roadColor = AppColors.isDark
        ? const Color(0xFF333831)
        : Colors.white.withValues(alpha: 0.85);
    final buildingBg = AppColors.isDark
        ? const Color(0xFF2E332D)
        : const Color(0xFFDCDFD7);

    return Container(
      height: 168,
      decoration: BoxDecoration(
        color: mapBg,
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: 38,
            left: 0,
            right: 0,
            height: 16,
            child: Container(color: roadColor),
          ),
          Positioned(
            bottom: 22,
            left: 0,
            right: 0,
            height: 14,
            child: Container(color: roadColor),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: 84,
            width: 18,
            child: Container(color: roadColor),
          ),
          Positioned(
            top: 66,
            left: 22,
            width: 148,
            height: 54,
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: buildingBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                _ticket.locationName.toUpperCase(),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Denah area parkir',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          Positioned(
            top: 60,
            right: 98,
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Color(0xFF20231F),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.directions_car_outlined,
                    color: AppColors.goldText,
                    size: 21,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _ticket.shortSlot.replaceAll(' ', ' • '),
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleLocationCard() {
    final accHours = _ticket.accumulatedHours;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VehicleSummaryRow(
            ticket: _ticket,
            onVehicleTap: _cycleVehicleCategory,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          TicketDetailRow(
            label: 'Lokasi',
            value: '${_ticket.locationName} • ${_ticket.shortSlot}',
          ),
          const SizedBox(height: 11),
          TicketDetailRow(
            label: 'Durasi saat ini',
            value: _ticket.liveDurationText,
            isHighlight: true,
          ),
          const SizedBox(height: 14),
          _buildLiveTimerAccumulationBanner(accHours),
        ],
      ),
    );
  }

  Widget _buildLiveTimerAccumulationBanner(int accHours) {
    final isLocked = _ticket.frozenElapsedSeconds != null;
    final isWaiting = _ticket.isWaitingForParking;
    final isOvertime = _ticket.isOvertime;
    final isWarning = _ticket.isExpiringSoon;
    final dotColor = isLocked || isWaiting
        ? AppColors.goldText
        : (isOvertime
              ? const Color(0xFFFF7B7B)
              : (isWarning
                    ? const Color(0xFFF5BE44)
                    : const Color(0xFF67D49B)));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.heroDark,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isLocked
                        ? 'TIMER SELESAI DIHITUNG'
                        : (isWaiting
                              ? 'MENUNGGU PETUGAS MEMARKIRKAN'
                              : (isOvertime
                                    ? 'WAKTU HABIS • AKUMULASI'
                                    : (isWarning
                                          ? 'SISA KURANG DARI 30 MENIT'
                                          : 'COUNTDOWN PARKIR AKTIF'))),
                    style: TextStyle(
                      color: isWaiting || isOvertime || isWarning
                          ? dotColor
                          : const Color(0xFFB5B8B2),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              Text(
                'Kuota ${_ticket.bookedHours} jam',
                style: const TextStyle(
                  color: AppColors.goldText,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isOvertime
                        ? '+${_ticket.overtimeStopwatchText}'
                        : _ticket.countdownText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isWaiting
                        ? 'Timer mulai saat petugas memarkirkan'
                        : (isOvertime
                              ? 'Overtime +${_ticket.overtimeHours} jam × ${_ticket.formattedOvertimeHourlyRate}'
                              : 'Berakhir pukul ${_ticket.expiresAtText}'),
                    style: const TextStyle(
                      color: Color(0xFFA0A39E),
                      fontSize: 11.4,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isWaiting
                        ? 'Antrean'
                        : (isOvertime ? 'Biaya akumulasi' : 'Status'),
                    style: const TextStyle(
                      color: Color(0xFFA0A39E),
                      fontSize: 11.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isWaiting
                        ? 'Mau Diparkir'
                        : (isOvertime ? _ticket.formattedOvertimeFee : 'Lunas'),
                    style: TextStyle(
                      color: isOvertime
                          ? const Color(0xFFFF7B7B)
                          : AppColors.goldText,
                      fontSize: isWaiting ? 13.5 : 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: _ticket.countdownProgress,
              minHeight: 4.5,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(dotColor),
            ),
          ),
          if (!isLocked && isWaiting) ...[
            const SizedBox(height: 11),
            GestureDetector(
              onTap: () async {
                await AuthStore.refreshActiveTicketsFromSupabase();
                if (mounted) setState(() {});
              },
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.goldButton.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: AppColors.goldText.withValues(alpha: 0.45),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.sync_rounded,
                      size: 15,
                      color: AppColors.goldText,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Segarkan status dari petugas',
                      style: TextStyle(
                        color: AppColors.goldText,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (!isLocked) ...[
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _openExtendWaktu,
                    child: Container(
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.goldButton.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: AppColors.goldText.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.more_time_rounded,
                            size: 15,
                            color: AppColors.goldText,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Extend waktu parkir',
                            style: TextStyle(
                              color: AppColors.goldText,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, thickness: 1, color: Color(0xFF343832)),
            ),
            Row(
              children: [
                const Text(
                  'Uji waktu:',
                  style: TextStyle(
                    color: Color(0xFF989C95),
                    fontSize: 11.0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                _buildSimButton(
                  label: 'Reset',
                  onTap: () => _simulateRemaining(null),
                ),
                const SizedBox(width: 6),
                _buildSimButton(
                  label: 'Sisa 25 mnt',
                  onTap: () => _simulateRemaining(const Duration(minutes: 25)),
                ),
                const SizedBox(width: 6),
                _buildSimButton(
                  label: '+1 jam lewat',
                  onTap: () => _simulateRemaining(
                    null,
                    overtime: const Duration(minutes: 15),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSimButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF2D312C),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF434841)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xFFE2E5DF),
            fontSize: 10.8,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildJourneyCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: List.generate(_ticket.journeySteps.length, (index) {
          final step = _ticket.journeySteps[index];
          return Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: AppColors.badgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: AppColors.badgeGreen,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step.title,
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        step.subtitle,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.8,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  step.time,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.2,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildOfficerCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.how_to_reg_outlined,
              color: AppColors.darkPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _ticket.valetOfficerName,
                  style: TextStyle(
                    color: AppColors.darkPrimary,
                    fontSize: 13.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Petugas valet Anda • Identitas terverifikasi',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11.2,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _showContactOfficerSheet,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                'Hubungi',
                style: TextStyle(
                  color: AppColors.navActive,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
