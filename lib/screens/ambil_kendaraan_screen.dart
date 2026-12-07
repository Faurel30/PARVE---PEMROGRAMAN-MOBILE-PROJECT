import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/app_colors.dart';
import '../models/auth_store.dart';
import '../models/booking_models.dart';
import '../models/ticket_model.dart';
import '../widgets/booking_step_header.dart';
import '../widgets/midtrans_sandbox_sheet.dart';
import '../widgets/payment_method_dropdown.dart';
import '../widgets/ticket_card.dart';
import '../widgets/vehicle_illustration.dart';
import 'extend_waktu_screen.dart';
import 'isi_saldo_screen.dart';
import 'konfirmasi_terima_mobil_screen.dart';

class AmbilKendaraanScreen extends StatefulWidget {
  final ParkingTicket ticket;
  final ValueChanged<ParkingTicket>? onTicketUpdated;

  const AmbilKendaraanScreen({
    super.key,
    required this.ticket,
    this.onTicketUpdated,
  });

  @override
  State<AmbilKendaraanScreen> createState() => _AmbilKendaraanScreenState();
}

class _AmbilKendaraanScreenState extends State<AmbilKendaraanScreen> {
  late ParkingTicket _ticket = widget.ticket;
  late PaymentMethodOption _selectedMethod =
      PaymentMethodOption.parveWalletOption(AuthStore.formattedWalletBalance);
  Timer? _liveTimer;
  Timer? _syncTimer;
  bool _hasShown30MinNotif = false;
  bool _hasShownOvertimeNotif = false;

  void _onSessionChanged() {
    if (!mounted) return;
    final latest = AuthStore.findActiveTicketByCode(_ticket.ticketCode);
    if (latest != null) {
      final justParked = _ticket.isWaitingForParking && !latest.isWaitingForParking;
      setState(() {
        _ticket = latest;
        if (!_ticket.isExpiringSoon) _hasShown30MinNotif = false;
        if (!_ticket.isOvertime) _hasShownOvertimeNotif = false;
      });
      widget.onTicketUpdated?.call(latest);
      if (justParked) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Kendaraan Anda telah diparkirkan di ${latest.parkingArea}. Countdown waktu parkir kini mulai berjalan!',
              ),
            ),
          );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _ensureTimerStarted();
    AuthStore.sessionNotifier.addListener(_onSessionChanged);
    AuthStore.refreshActiveTicketsFromSupabase();
    _liveTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          !_ticket.isWaitingForParking &&
          _ticket.frozenElapsedSeconds == null) {
        setState(() {});
        _checkTimeAlerts();
      }
    });
    _syncTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && _ticket.isActive) {
        AuthStore.refreshActiveTicketsFromSupabase();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkTimeAlerts();
    });
  }

  void _ensureTimerStarted() {
    // Timer TIDAK boleh mulai berjalan sebelum petugas memarkirkan kendaraan
    if (_ticket.isWaitingForParking) return;
    if (_ticket.parkingStartedAt == null &&
        _ticket.frozenElapsedSeconds == null) {
      _ticket = _ticket.copyWith(parkingStartedAt: DateTime.now());
      AuthStore.upsertActiveTicket(_ticket);
    }
  }

  void _checkTimeAlerts() {
    if (!_ticket.isActive ||
        _ticket.isWaitingForParking ||
        _ticket.isPickupRequested) {
      return;
    }

    if (_ticket.isExpiringSoon && !_hasShown30MinNotif) {
      _hasShown30MinNotif = true;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            content: Text(
              'Peringatan: Waktu parkir tersisa ${_ticket.remainingShortText} (kurang dari 30 menit). Segera ambil mobil atau perpanjang waktu.',
            ),
            action: SnackBarAction(
              label: 'Extend',
              textColor: AppColors.goldButton,
              onPressed: _openExtendWaktu,
            ),
          ),
        );
    } else if (_ticket.isOvertime && !_hasShownOvertimeNotif) {
      _hasShownOvertimeNotif = true;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            content: Text(
              'Waktu parkir prabayar telah habis. Biaya akumulasi tambahan ${_ticket.formattedOvertimeFee} sedang berjalan.',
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

  @override
  void dispose() {
    AuthStore.sessionNotifier.removeListener(_onSessionChanged);
    _liveTimer?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _updateTicket(ParkingTicket updated) {
    setState(() {
      _ticket = updated;
      if (!_ticket.isExpiringSoon) _hasShown30MinNotif = false;
      if (!_ticket.isOvertime) _hasShownOvertimeNotif = false;
    });
    AuthStore.upsertActiveTicket(updated);
    widget.onTicketUpdated?.call(updated);
  }

  /// Simulasi uji cepat agar mudah mengetes notif sisa 30 menit & akumulasi overtime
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
    _hasShown30MinNotif = false;
    _hasShownOvertimeNotif = false;
    _updateTicket(_ticket.copyWith(parkingStartedAt: newStart));
    _checkTimeAlerts();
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

  Future<void> _finalizePickup({
    required int finalHours,
    required String paidFee,
    required String pickupHour,
  }) async {
    final remainingBalance = AuthStore.walletBalance;
    final frozenSecs = _ticket.liveElapsedSeconds;

    final stepTitle = _ticket.dueAtPickupFee > 0
        ? 'Bayar akumulasi ($paidFee via ${_selectedMethod.shortName}) & minta mobil'
        : 'Permintaan ambil mobil (Parkir sudah lunas)';

    final updated = _ticket.copyWith(
      walletBalance: remainingBalance,
      parkingHours: finalHours,
      currentDuration: _ticket.liveDurationText,
      pickupTime: '$pickupHour WIB',
      frozenElapsedSeconds: frozenSecs,
      valetPaymentMethod: _ticket.dueAtPickupFee > 0
          ? _selectedMethod.title
          : _ticket.valetPaymentMethod,
      statusText: 'Menuju lobi penjemputan',
      isActive: true,
      isPickupRequested: true,
      isOfficerCompleted: false,
      journeySteps: [
        ..._ticket.journeySteps,
        VehicleJourneyStep(
          title: stepTitle,
          subtitle: _ticket.pickupLobby,
          time: pickupHour,
        ),
        VehicleJourneyStep(
          title: 'Mobil diantar ke ${_ticket.pickupLobby}',
          subtitle: 'Petugas ${_ticket.valetOfficerName}',
          time: pickupHour,
        ),
      ],
    );
    AuthStore.syncPickupRequestToSupabase(updated);
    setState(() => _ticket = updated);
    widget.onTicketUpdated?.call(updated);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => KonfirmasiTerimaMobilScreen(
          ticket: updated,
          remainingBalanceAfterPay: remainingBalance,
          onTicketUpdated: widget.onTicketUpdated,
        ),
      ),
    );
  }

  Future<void> _processPaymentAndRequestCar() async {
    final finalHours = _ticket.accumulatedHours;
    final dueFee = _ticket.dueAtPickupFee;
    final paidFee = _ticket.formattedDueAtPickupFee;
    final now = DateTime.now();
    final pickupHour =
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';

    // Jika masih dalam kuota waktu prabayar (tidak overtime), langsung minta mobil tanpa bayar ulang
    if (dueFee <= 0) {
      await _finalizePickup(
        finalHours: finalHours,
        paidFee: 'Rp0',
        pickupHour: pickupHour,
      );
      return;
    }

    // Jika sudah lewat waktu & tidak extend -> bayar biaya akumulasi overtime
    if (_selectedMethod.category == PaymentCategory.parveWallet) {
      final success = AuthStore.deductWallet(
        amount: dueFee,
        title: 'Akumulasi parkir (+${_ticket.overtimeHours} jam)',
        subtitle: '${_ticket.locationName} • $pickupHour',
      );
      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Saldo Dompet PARVE tidak cukup. Silakan isi saldo atau pilih metode pembayaran lain.',
            ),
            action: SnackBarAction(
              label: 'Isi saldo',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const IsiSaldoScreen()),
                );
                if (mounted) {
                  setState(() {
                    _selectedMethod = PaymentMethodOption.parveWalletOption(
                      AuthStore.formattedWalletBalance,
                    );
                  });
                  _updateTicket(
                    _ticket.copyWith(walletBalance: AuthStore.walletBalance),
                  );
                }
              },
            ),
          ),
        );
        return;
      }

      await _finalizePickup(
        finalHours: finalHours,
        paidFee: paidFee,
        pickupHour: pickupHour,
      );
      return;
    }

    await showMidtransSandboxSheet(
      context: context,
      method: _selectedMethod,
      amount: dueFee,
      description:
          'Biaya akumulasi kelebihan waktu (${_ticket.overtimeHours} jam)',
      onConfirmed: () {
        AuthStore.recordExternalPaymentTransaction(
          amount: dueFee,
          title: 'Layanan valet (Akumulasi +${_ticket.overtimeHours} jam)',
          subtitle: '${_ticket.locationName} • $pickupHour',
          paymentMethod: _selectedMethod.shortName,
        );
        _finalizePickup(
          finalHours: finalHours,
          paidFee: paidFee,
          pickupHour: pickupHour,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasOvertimeFee = _ticket.dueAtPickupFee > 0;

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
                        title: 'Tiket aktif & ambil mobil',
                        onBack: () => Navigator.pop(context, _ticket),
                      ),
                      const SizedBox(height: 16),
                      _buildCountdownHeroCard(),
                      if (_ticket.isWaitingForParking) ...[
                        const SizedBox(height: 12),
                        _buildWaitingForOfficerBanner(),
                      ] else if (_ticket.isExpiringSoon ||
                          _ticket.isOvertime) ...[
                        const SizedBox(height: 12),
                        _buildTimeWarningBanner(),
                      ],
                      const SizedBox(height: 14),
                      _buildActiveTicketCard(),
                      const SizedBox(height: 14),
                      if (_ticket.isActive &&
                          !_ticket.isWaitingForParking &&
                          !_ticket.isPickupRequested) ...[
                        _buildExtendActionButton(),
                        const SizedBox(height: 18),
                      ],
                      Text(
                        hasOvertimeFee
                            ? 'Rincian biaya akumulasi parkir'
                            : 'Ringkasan pembayaran',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildPaymentSummaryCard(),
                      if (hasOvertimeFee) ...[
                        const SizedBox(height: 18),
                        Text(
                          'Metode pembayaran akumulasi',
                          style: TextStyle(
                            color: AppColors.darkPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PaymentMethodDropdown(
                          selected: _selectedMethod,
                          includeParveWallet: true,
                          onChanged: (val) =>
                              setState(() => _selectedMethod = val),
                        ),
                      ],
                      const SizedBox(height: 14),
                      _buildInfoNoticeCard(hasOvertimeFee),
                    ],
                  ),
                ),
              ),
              _buildBottomPayBar(hasOvertimeFee),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownHeroCard() {
    final isLocked = _ticket.frozenElapsedSeconds != null;
    final isWaiting = _ticket.isWaitingForParking;
    final isOvertime = _ticket.isOvertime;
    final isWarning = _ticket.isExpiringSoon;
    final statusColor = isWaiting
        ? AppColors.goldText
        : (isOvertime
              ? const Color(0xFFFF7B7B)
              : (isWarning
                    ? const Color(0xFFF5BE44)
                    : const Color(0xFF67D49B)));

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.heroDark,
        borderRadius: BorderRadius.circular(20),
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
                      color: statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isWaiting
                        ? 'MENUNGGU PETUGAS MEMARKIRKAN'
                        : (isOvertime
                              ? 'WAKTU HABIS • AKUMULASI AKTIF'
                              : (isWarning
                                    ? 'SISA KURANG DARI 30 MENIT'
                                    : 'COUNTDOWN WAKTU PARKIR')),
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10.6,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
              Text(
                'Kuota ${_ticket.bookedHours} jam',
                style: const TextStyle(
                  color: AppColors.goldText,
                  fontSize: 11.6,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOvertime
                          ? '+${_ticket.overtimeStopwatchText}'
                          : _ticket.countdownText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isWaiting
                          ? 'Timer belum berjalan • Menunggu diparkirkan petugas'
                          : (isOvertime
                                ? 'Melewati batas ${_ticket.expiresAtText} • +${_ticket.overtimeHours} jam'
                                : 'Berakhir pukul ${_ticket.expiresAtText} • Sisa ${_ticket.remainingShortText}'),
                      style: const TextStyle(
                        color: Color(0xFFA5A8A2),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isWaiting
                        ? 'Antrean'
                        : (isOvertime ? 'Biaya akumulasi' : 'Status parkir'),
                    style: const TextStyle(
                      color: Color(0xFFA5A8A2),
                      fontSize: 10.8,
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
                      fontSize: isWaiting ? 13.5 : 17.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _ticket.countdownProgress,
              minHeight: 5.5,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            ),
          ),
          if (!isLocked) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 11),
              child: Divider(height: 1, thickness: 1, color: Color(0xFF343832)),
            ),
            if (isWaiting)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Sinkron otomatis setiap 4 detik dengan petugas',
                      style: TextStyle(
                        color: Color(0xFF989C95),
                        fontSize: 10.8,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildSimButton(
                    label: 'Segarkan status',
                    onTap: () async {
                      await AuthStore.refreshActiveTicketsFromSupabase();
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              )
            else
              Row(
                children: [
                  const Text(
                    'Uji waktu:',
                    style: TextStyle(
                      color: Color(0xFF989C95),
                      fontSize: 10.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 7),
                  _buildSimButton(
                    label: 'Reset',
                    onTap: () => _simulateRemaining(null),
                  ),
                  const SizedBox(width: 6),
                  _buildSimButton(
                    label: 'Sisa 25 mnt',
                    onTap: () => _simulateRemaining(
                      const Duration(minutes: 25),
                    ),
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

  Widget _buildWaitingForOfficerBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.softGoldBanner,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: AppColors.goldButton.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.hourglass_top_rounded,
            color: AppColors.navActive,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Masuk antrean Mau Diparkir',
                  style: TextStyle(
                    color: AppColors.navActive,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Serahkan kunci kendaraan Anda kepada petugas valet di ${_ticket.pickupLobby}. '
                  'Countdown ${_ticket.bookedHours} jam baru mulai berjalan setelah petugas memarkirkan mobil Anda.',
                  style: TextStyle(
                    color: AppColors.navActive.withValues(alpha: 0.9),
                    fontSize: 11.6,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF2D312C),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: const Color(0xFF434841)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xFFE2E5DF),
            fontSize: 10.4,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildTimeWarningBanner() {
    final isOvertime = _ticket.isOvertime;
    final bgColor = isOvertime
        ? (AppColors.isDark ? const Color(0xFF331D1D) : const Color(0xFFFDECEC))
        : AppColors.softGoldBanner;
    final borderColor = isOvertime
        ? const Color(0xFFE05252).withValues(alpha: 0.45)
        : AppColors.goldButton.withValues(alpha: 0.55);
    final accentColor =
        isOvertime ? const Color(0xFFD93838) : AppColors.navActive;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isOvertime
                ? Icons.warning_amber_rounded
                : Icons.notifications_active_outlined,
            color: accentColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOvertime
                      ? 'Waktu parkir Anda telah habis'
                      : 'Waktu parkir hampir habis (sisa ${_ticket.remainingMinutes} menit)',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isOvertime
                      ? 'Biaya akumulasi ${_ticket.formattedOvertimeFee} (${_ticket.overtimeHours} jam × ${_ticket.formattedOvertimeHourlyRate}) kini berlaku. Anda tetap dapat memperpanjang waktu atau langsung ambil mobil.'
                      : 'Segera ambil kendaraan Anda atau tekan Extend Waktu (${_ticket.formattedExtendHourlyRate}/jam) agar tidak masuk ke biaya akumulasi ${_ticket.formattedOvertimeHourlyRate}/jam.',
                  style: TextStyle(
                    color: accentColor.withValues(alpha: 0.9),
                    fontSize: 11.6,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTicketCard() {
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TIKET AKTIF',
                    style: TextStyle(
                      color: AppColors.navActive,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _ticket.ticketCode,
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              StatusBadge(text: _ticket.statusText, isActive: _ticket.isActive),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          VehicleSummaryRow(
            ticket: _ticket,
            onVehicleTap: _cycleVehicleCategory,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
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
                      _ticket.locationName,
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 14.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_ticket.pickupLobby} • ${_ticket.parkingArea}',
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          Builder(
            builder: (_) {
              final officer = AuthStore.officerByName(
                _ticket.valetOfficerName,
                fallbackMallName: _ticket.locationName,
              );
              final officerId = officer?.officerId ?? 'PET-0810-00';
              return Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      Icons.badge_outlined,
                      color: AppColors.darkPrimary,
                      size: 19,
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
                            fontSize: 13.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Petugas valet bertugas • ID $officerId',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.badgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Terverifikasi',
                      style: TextStyle(
                        color: AppColors.badgeGreen,
                        fontSize: 10.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildExtendActionButton() {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: _openExtendWaktu,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: AppColors.goldButton,
              width: 1.3,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.more_time_rounded,
                color: AppColors.navActive,
                size: 19,
              ),
              const SizedBox(width: 8),
              Text(
                'Extend waktu parkir (+${_ticket.formattedExtendHourlyRate}/jam)',
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 13.6,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentSummaryCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: [
          TicketDetailRow(label: 'Waktu masuk', value: _ticket.shortEntryTime),
          const SizedBox(height: 11),
          TicketDetailRow(
            label: 'Valet • Lunas di awal',
            value: _ticket.valetFee,
          ),
          const SizedBox(height: 11),
          TicketDetailRow(
            label:
                'Parkir awal (${_ticket.initialBookedHours} jam × ${_ticket.formattedHourlyRate}) • Lunas',
            value: _ticket.formattedInitialParkingFee,
          ),
          if (_ticket.extendedHours > 0) ...[
            const SizedBox(height: 11),
            TicketDetailRow(
              label:
                  'Extend waktu (${_ticket.extendedHours} jam × ${_ticket.formattedExtendHourlyRate}) • Lunas',
              value: _ticket.formattedExtendedParkingFee,
            ),
          ],
          const SizedBox(height: 11),
          TicketDetailRow(
            label: _ticket.isOvertime
                ? 'Biaya akumulasi (+${_ticket.overtimeHours} jam × ${_ticket.formattedOvertimeHourlyRate})'
                : 'Biaya akumulasi tambahan',
            value: _ticket.formattedOvertimeFee,
            isHighlight: _ticket.isOvertime,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          TicketDetailRow(
            label: _ticket.dueAtPickupFee > 0
                ? 'Tagihan akumulasi (Bayar sekarang)'
                : 'Tagihan tambahan saat ini',
            value: _ticket.dueAtPickupFee > 0
                ? _ticket.formattedDueAtPickupFee
                : 'Rp0 (Lunas)',
            isHighlight: true,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoNoticeCard(bool hasOvertimeFee) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: AppColors.softGoldBanner,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              color: AppColors.navActive,
              size: 18,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              hasOvertimeFee
                  ? 'Kuota parkir prabayar Anda telah habis tanpa extend. Selesaikan pembayaran biaya akumulasi ${_ticket.formattedOvertimeFee} agar petugas segera mengantar mobil ke lobi.'
                  : 'Valet dan kuota parkir ${_ticket.bookedHours} jam Anda sudah lunas di awal. Anda dapat langsung meminta mobil ke lobi tanpa biaya tambahan selama waktu belum habis.',
              style: TextStyle(
                color: AppColors.navActive,
                fontSize: 11.6,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomPayBar(bool hasOvertimeFee) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final isWaiting = _ticket.isWaitingForParking;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      padding: EdgeInsets.fromLTRB(
        21,
        12,
        21,
        bottomPadding > 0 ? bottomPadding + 8 : 14,
      ),
      child: Material(
        color: isWaiting ? AppColors.surfaceSubtle : AppColors.goldButton,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: isWaiting
              ? () async {
                  await AuthStore.refreshActiveTicketsFromSupabase();
                  if (!mounted) return;
                  if (_ticket.isWaitingForParking) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Mobil belum diparkirkan oleh petugas. Silakan tunggu konfirmasi petugas di lobi.',
                          ),
                        ),
                      );
                  }
                }
              : _processPaymentAndRequestCar,
          borderRadius: BorderRadius.circular(11),
          child: SizedBox(
            height: 49,
            child: Center(
              child: Text(
                isWaiting
                    ? 'Menunggu petugas memarkirkan mobil...'
                    : (hasOvertimeFee
                          ? 'Bayar akumulasi ${_ticket.formattedDueAtPickupFee} & ambil mobil'
                          : 'Ambil mobil ke lobi sekarang (Lunas)'),
                style: TextStyle(
                  color: isWaiting ? AppColors.textSecondary : AppColors.onGold,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
