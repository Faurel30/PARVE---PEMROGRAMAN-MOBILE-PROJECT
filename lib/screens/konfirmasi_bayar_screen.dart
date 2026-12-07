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
import 'aktivitas_screen.dart';
import 'ambil_kendaraan_screen.dart';
import 'isi_saldo_screen.dart';

class KonfirmasiBayarScreen extends StatefulWidget {
  final ValetLocation location;
  final SavedVehicle vehicle;
  final String arrivalDateLabel;
  final String arrivalHour;
  final int bookedHours;

  const KonfirmasiBayarScreen({
    super.key,
    required this.location,
    required this.vehicle,
    required this.arrivalDateLabel,
    required this.arrivalHour,
    this.bookedHours = 2,
  });

  @override
  State<KonfirmasiBayarScreen> createState() => _KonfirmasiBayarScreenState();
}

class _KonfirmasiBayarScreenState extends State<KonfirmasiBayarScreen> {
  static const int _valetFee = ParkingTicket.defaultValetFee;

  int get _prepaidParkingFee =>
      widget.bookedHours * ParkingTicket.defaultHourlyRate;
  int get _totalUpfrontFee => _valetFee + _prepaidParkingFee;

  late PaymentMethodOption _selectedMethod =
      PaymentMethodOption.parveWalletOption(AuthStore.formattedWalletBalance);

  void _finalizeBooking() {
    final now = DateTime.now();
    final parts = widget.arrivalHour.split('.');
    final startH = int.tryParse(parts.first) ?? now.hour;
    final startM = parts.length > 1 ? parts[1].padLeft(2, '0') : '00';
    final endH = (startH + widget.bookedHours) % 24;
    final parkedMin = '${startH.toString().padLeft(2, '0')}.08';
    final shortDate = AuthStore.formatRealTimeShortDate(now);
    final dd = now.day.toString().padLeft(2, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final seq = ((now.millisecondsSinceEpoch % 9000) + 1000).toString();
    final newTicketCode = 'PV-$dd$mm$yy-$seq';

    // Kurangi 1 slot parkir valet secara real-time di mall yang dipesan
    AuthStore.recordNewValetBooking(widget.location.name);

    final newTicket = ParkingTicket.createEmptyInitial().copyWith(
      ticketCode: newTicketCode,
      userName: AuthStore.currentUser?.firstName ?? 'Pengguna',
      fullDate: AuthStore.formatRealTimeFullDate(now),
      locationName: widget.location.name,
      pickupLobby: widget.location.lobbySubtitle,
      parkingArea: 'Menunggu Penempatan Slot',
      shortSlot: 'Menunggu Slot',
      vehicleName: widget.vehicle.name,
      plateNumber: widget.vehicle.plateNumber,
      vehicleSpecs: widget.vehicle.specs,
      vehiclePhotoBytes: widget.vehicle.photoBytes,
      entryTime: '${widget.arrivalDateLabel} • ${widget.arrivalHour}',
      shortEntryTime: '$shortDate • ${widget.arrivalHour}',
      startHour: widget.arrivalHour,
      pickupTime: '${endH.toString().padLeft(2, '0')}.$startM WIB',
      parkingHours: widget.bookedHours,
      bookedHours: widget.bookedHours,
      extendedHours: 0,
      currentDuration: 'Menunggu petugas memarkirkan',
      clearParkingStartedAt: true,
      clearFrozenElapsed: true,
      walletBalance: AuthStore.walletBalance,
      valetOfficerName:
          widget.location.assignedOfficer?.name ?? 'Andi Saputra',
      statusText: 'Menunggu Parkir',
      valetPaymentMethod: _selectedMethod.title,
      isActive: true,
      isPickupRequested: false,
      journeySteps: [
        VehicleJourneyStep(
          title:
              'Valet & parkir ${widget.bookedHours} jam lunas (${ParkingTicket.formatRupiah(_totalUpfrontFee)})',
          subtitle: widget.location.lobbySubtitle,
          time: widget.arrivalHour,
        ),
        VehicleJourneyStep(
          title: 'Masuk antrean Mau Diparkir • Menunggu petugas',
          subtitle: 'Timer parkir mulai berjalan saat mobil diparkirkan petugas',
          time: parkedMin,
        ),
      ],
    );

    AuthStore.upsertActiveTicket(newTicket);
    AuthStore.syncActiveTicketToSupabase(newTicket);

    // Setelah bayar, arahkan ke halaman Tiket Aktif (menunggu petugas memarkirkan)
    // dan letakkan AktivitasScreen di bawahnya agar tombol kembali tetap rapi
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/aktivitas'),
        builder: (_) => const AktivitasScreen(),
      ),
      (_) => false,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AmbilKendaraanScreen(ticket: newTicket),
      ),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Pembayaran ${ParkingTicket.formatRupiah(_totalUpfrontFee)} berhasil! Tiket masuk antrean Mau Diparkir — timer mulai saat petugas memarkirkan mobil.',
        ),
      ),
    );
  }

  Future<void> _handlePayValet() async {
    if (!widget.location.canBookValet) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              !widget.location.isOfficerOnDuty || !widget.location.isMallOpen
                  ? 'Tidak ada petugas valet bertugas di ${widget.location.name}. Valet buka mulai pukul 08.00 WIB.'
                  : 'Slot valet di ${widget.location.name} sedang penuh.',
            ),
          ),
        );
      return;
    }

    final existingActive = AuthStore.findActiveTicketForPlate(
      widget.vehicle.plateNumber,
    );
    if (existingActive != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '${widget.vehicle.name} (${widget.vehicle.plateNumber}) masih memiliki tiket aktif (${existingActive.ticketCode}). Selesaikan tiket tersebut atau gunakan mobil lain.',
            ),
          ),
        );
      return;
    }

    if (_selectedMethod.category == PaymentCategory.parveWallet) {
      final ok = AuthStore.deductWallet(
        amount: _totalUpfrontFee,
        title: 'Layanan valet (${widget.bookedHours} jam parkir)',
        subtitle: '${widget.location.name} • ${widget.arrivalHour}',
      );
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Saldo Dompet PARVE tidak mencukupi. Silakan isi saldo atau pilih metode lain.',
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
      _finalizeBooking();
      return;
    }

    await showMidtransSandboxSheet(
      context: context,
      method: _selectedMethod,
      amount: _totalUpfrontFee,
      description:
          'Valet Rp35.000 + Parkir ${widget.bookedHours} jam (${ParkingTicket.formatRupiah(_prepaidParkingFee)})',
      onConfirmed: () {
        AuthStore.recordExternalPaymentTransaction(
          amount: _totalUpfrontFee,
          title: 'Layanan valet (${widget.bookedHours} jam parkir)',
          subtitle: '${widget.location.name} • ${widget.arrivalHour}',
          paymentMethod: _selectedMethod.shortName,
        );
        _finalizeBooking();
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
                      const BookingTopBar(title: 'Konfirmasi & bayar'),
                      const SizedBox(height: 18),
                      const BookingStepIndicator(currentStep: 2),
                      const SizedBox(height: 14),
                      _buildBookingSummaryCard(),
                      const SizedBox(height: 20),
                      Text(
                        'Rincian biaya',
                        style: TextStyle(
                          color: AppColors.darkPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildCostBreakdownCard(),
                      const SizedBox(height: 20),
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
                      _buildDeductionInfoBanner(),
                    ],
                  ),
                ),
              ),
              BookingStickyBottomBar(
                icon: Icons.lock_outline_rounded,
                label:
                    'Bayar sekarang · ${ParkingTicket.formatRupiah(_totalUpfrontFee)}',
                onTap: _handlePayValet,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingSummaryCard() {
    final v = widget.vehicle;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      widget.location.name,
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 15.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.location.lobbySubtitle,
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
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          Row(
            children: [
              SizedBox(
                width: 88,
                height: 48,
                child: Center(
                  child: AnimatedVehicleIllustration(
                    photoBytes: v.photoBytes,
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
                      v.name,
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 15.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      v.plateNumber,
                      style: TextStyle(
                        color: AppColors.darkPrimary,
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      v.specs,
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
          const SizedBox(height: 16),
          TicketDetailRow(
            label: 'Kedatangan',
            value: '${widget.arrivalDateLabel} • ${widget.arrivalHour} WIB',
          ),
          const SizedBox(height: 10),
          TicketDetailRow(
            label: 'Durasi parkir dipilih',
            value: '${widget.bookedHours} jam',
            isHighlight: true,
          ),
        ],
      ),
    );
  }

  Widget _buildCostBreakdownCard() {
    return Container(
      padding: const EdgeInsets.all(18),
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
            value: ParkingTicket.formatRupiah(_valetFee),
          ),
          const SizedBox(height: 11),
          TicketDetailRow(
            label: 'Parkir gedung (${widget.bookedHours} jam × Rp5.000)',
            value: ParkingTicket.formatRupiah(_prepaidParkingFee),
          ),
          const SizedBox(height: 11),
          const TicketDetailRow(label: 'Biaya layanan', value: 'Rp0'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1, thickness: 1, color: AppColors.divider),
          ),
          TicketDetailRow(
            label: 'Total dibayar sekarang',
            value: ParkingTicket.formatRupiah(_totalUpfrontFee),
            isHighlight: true,
          ),
          const SizedBox(height: 8),
          Text(
            'Setelah pembayaran berhasil, countdown ${widget.bookedHours} jam berjalan otomatis. Anda akan diingatkan saat sisa waktu 30 menit.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11.4),
          ),
        ],
      ),
    );
  }

  Widget _buildDeductionInfoBanner() {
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
              '${ParkingTicket.formatRupiah(_totalUpfrontFee)} dibayar sekarang untuk layanan valet dan ${widget.bookedHours} jam parkir. '
              'Jika perlu tambahan waktu, biaya extend Rp15.000/jam. Jika waktu habis tanpa extend, biaya akumulasi Rp20.000/jam baru dihitung saat pengambilan.',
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
