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
import 'isi_saldo_screen.dart';

class ExtendWaktuScreen extends StatefulWidget {
  final ParkingTicket ticket;
  final ValueChanged<ParkingTicket>? onTicketUpdated;

  const ExtendWaktuScreen({
    super.key,
    required this.ticket,
    this.onTicketUpdated,
  });

  @override
  State<ExtendWaktuScreen> createState() => _ExtendWaktuScreenState();
}

class _ExtendWaktuScreenState extends State<ExtendWaktuScreen> {
  static const List<int> _presetHours = [1, 2, 3, 4, 6];

  late final ParkingTicket _ticket = widget.ticket;
  int _additionalHours = 1;
  late PaymentMethodOption _selectedMethod =
      PaymentMethodOption.parveWalletOption(AuthStore.formattedWalletBalance);
  Timer? _liveTimer;

  int get _extendFee => _additionalHours * _ticket.extendHourlyRate;
  int get _newTotalBookedHours => _ticket.bookedHours + _additionalHours;

  String get _newExpiresAtText {
    final base = _ticket.parkingStartedAt ?? DateTime.now();
    final newExp = base.add(Duration(hours: _newTotalBookedHours));
    final hh = newExp.hour.toString().padLeft(2, '0');
    final mm = newExp.minute.toString().padLeft(2, '0');
    return '$hh.$mm WIB';
  }

  @override
  void initState() {
    super.initState();
    _liveTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _ticket.frozenElapsedSeconds == null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  void _finalizeExtend() {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';
    final costText = ParkingTicket.formatRupiah(_extendFee);
    final newBooked = _ticket.bookedHours + _additionalHours;
    final newExtended = _ticket.extendedHours + _additionalHours;

    final updated = _ticket.copyWith(
      bookedHours: newBooked,
      extendedHours: newExtended,
      parkingHours: newBooked,
      walletBalance: AuthStore.walletBalance,
      lastUpdated: 'Diperpanjang +$_additionalHours jam ($timeStr WIB)',
      journeySteps: [
        ..._ticket.journeySteps,
        VehicleJourneyStep(
          title:
              'Perpanjang waktu parkir (+$_additionalHours jam • $costText)',
          subtitle: 'Kuota baru: $newBooked jam • Berakhir $_newExpiresAtText',
          time: timeStr,
        ),
      ],
    );

    AuthStore.upsertActiveTicket(updated);
    AuthStore.syncTicketExtensionToSupabase(
      ticket: updated,
      addedHours: _additionalHours,
      feeAmount: _extendFee,
      paymentMethod: _selectedMethod.title,
    );
    widget.onTicketUpdated?.call(updated);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Waktu parkir berhasil diperpanjang +$_additionalHours jam ($costText). Batas waktu baru: $_newExpiresAtText.',
          ),
        ),
      );

    Navigator.pop(context, updated);
  }

  Future<void> _processExtendPayment() async {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';

    if (_selectedMethod.category == PaymentCategory.parveWallet) {
      final ok = AuthStore.deductWallet(
        amount: _extendFee,
        title: 'Perpanjang parkir (+$_additionalHours jam)',
        subtitle: '${_ticket.locationName} • $timeStr',
      );
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Saldo Dompet PARVE tidak mencukupi. Silakan isi saldo atau pilih metode pembayaran lain.',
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
                }
              },
            ),
          ),
        );
        return;
      }

      _finalizeExtend();
      return;
    }

    await showMidtransSandboxSheet(
      context: context,
      method: _selectedMethod,
      amount: _extendFee,
      description: 'Perpanjangan waktu parkir (+$_additionalHours jam)',
      onConfirmed: () {
        AuthStore.recordExternalPaymentTransaction(
          amount: _extendFee,
          title: 'Layanan valet (Extend +$_additionalHours jam)',
          subtitle: '${_ticket.locationName} • $timeStr',
          paymentMethod: _selectedMethod.shortName,
        );
        _finalizeExtend();
      },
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
                  padding: const EdgeInsets.fromLTRB(21, 12, 21, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const BookingTopBar(title: 'Perpanjang waktu'),
                      const SizedBox(height: 16),
                      _buildCurrentCountdownHero(),
                      const SizedBox(height: 18),
                      Text(
                        'Tambah durasi parkir',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildDurationSelectorCard(),
                      const SizedBox(height: 18),
                      Text(
                        'Rincian perpanjangan',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildCostSummaryCard(),
                      const SizedBox(height: 18),
                      Text(
                        'Metode pembayaran',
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
                      const SizedBox(height: 14),
                      _buildInfoBanner(),
                    ],
                  ),
                ),
              ),
              BookingStickyBottomBar(
                icon: Icons.more_time_rounded,
                label:
                    'Bayar ${ParkingTicket.formatRupiah(_extendFee)} · +$_additionalHours jam',
                onTap: _processExtendPayment,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentCountdownHero() {
    final isOvertime = _ticket.isOvertime;
    final isWarning = _ticket.isExpiringSoon;
    final accentColor = isOvertime
        ? const Color(0xFFFF7B7B)
        : (isWarning ? const Color(0xFFF5BE44) : AppColors.goldText);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.heroDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    isOvertime
                        ? 'WAKTU PARKIR HABIS'
                        : (isWarning
                              ? 'KURANG DARI 30 MENIT'
                              : 'SISA WAKTU PARKIR'),
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 10.8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
              Text(
                _ticket.ticketCode,
                style: const TextStyle(
                  color: Color(0xFFA0A39E),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isOvertime
                        ? 'Melewati batas ${_ticket.expiresAtText}'
                        : 'Berakhir pukul ${_ticket.expiresAtText}',
                    style: const TextStyle(
                      color: Color(0xFFA0A39E),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Kuota saat ini',
                      style: TextStyle(
                        color: Color(0xFFA0A39E),
                        fontSize: 10.2,
                      ),
                    ),
                    Text(
                      '${_ticket.bookedHours} jam',
                      style: const TextStyle(
                        color: AppColors.goldText,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _ticket.countdownProgress,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(accentColor),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${_ticket.locationName} • ${_ticket.vehicleName} (${_ticket.plateNumber})',
            style: const TextStyle(
              color: Color(0xFFC5C7C1),
              fontSize: 11.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDurationSelectorCard() {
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
          // Stepper custom jam
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tambahan durasi',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '+$_additionalHours jam',
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildStepButton(
                    icon: Icons.remove_rounded,
                    enabled: _additionalHours > 1,
                    onTap: () => setState(() => _additionalHours--),
                  ),
                  const SizedBox(width: 10),
                  _buildStepButton(
                    icon: Icons.add_rounded,
                    enabled: _additionalHours < 12,
                    onTap: () => setState(() => _additionalHours++),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Preset chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _presetHours.map((hrs) {
              final isSelected = _additionalHours == hrs;
              return GestureDetector(
                onTap: () => setState(() => _additionalHours = hrs),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '+$hrs jam',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppColors.darkPrimary,
                          fontSize: 12.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ParkingTicket.formatRupiah(
                          hrs * _ticket.extendHourlyRate,
                        ),
                        style: TextStyle(
                          color: isSelected
                              ? AppColors.goldText
                              : AppColors.textMuted,
                          fontSize: 10.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Estimasi batas waktu baru',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.4,
                ),
              ),
              Text(
                '$_newExpiresAtText ($_newTotalBookedHours jam total)',
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 12.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepButton({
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
          width: 38,
          height: 38,
          child: Icon(
            icon,
            size: 20,
            color: enabled ? AppColors.navActive : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildCostSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: [
          TicketDetailRow(
            label:
                'Perpanjangan ($_additionalHours jam × ${_ticket.formattedExtendHourlyRate})',
            value: ParkingTicket.formatRupiah(_extendFee),
          ),
          const SizedBox(height: 11),
          const TicketDetailRow(label: 'Biaya layanan', value: 'Rp0'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          TicketDetailRow(
            label: 'Total bayar perpanjangan',
            value: ParkingTicket.formatRupiah(_extendFee),
            isHighlight: true,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              size: 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Perpanjangan waktu dikenakan ${_ticket.formattedExtendHourlyRate}/jam dan langsung menambah sisa countdown parkir Anda. '
              'Jika tidak diperpanjang dan melewati batas waktu, biaya akumulasi ${_ticket.formattedOvertimeHourlyRate}/jam akan dihitung saat pengambilan.',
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
}
