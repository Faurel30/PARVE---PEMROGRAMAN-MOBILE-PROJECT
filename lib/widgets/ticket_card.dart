import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../models/ticket_model.dart';
import 'vehicle_illustration.dart';

class TicketCard extends StatefulWidget {
  final ParkingTicket ticket;
  final VoidCallback? onVehicleTap;

  const TicketCard({super.key, required this.ticket, this.onVehicleTap});

  @override
  State<TicketCard> createState() => _TicketCardState();
}

class _TicketCardState extends State<TicketCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant TicketCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    if (widget.ticket.isActive && widget.ticket.frozenElapsedSeconds == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.heroDark,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'PARVE / TIKET DIGITAL',
                      style: TextStyle(
                        color: AppColors.goldText,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.55,
                      ),
                    ),
                    Icon(
                      Icons.confirmation_number_outlined,
                      color: AppColors.goldText,
                      size: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  ticket.locationName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  ticket.ticketCode,
                  style: const TextStyle(
                    color: Color(0xFFA0A39E),
                    fontSize: 12.8,
                  ),
                ),
              ],
            ),
          ),
          if (ticket.isActive) ...[
            Container(
              margin: const EdgeInsets.fromLTRB(18, 14, 18, 2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.isDark
                    ? const Color(0xFF222621)
                    : const Color(0xFFF8F7F3),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.isDark
                      ? const Color(0xFF333830)
                      : const Color(0xFFEBE6DA),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.directions_car_filled_outlined,
                    size: 16,
                    color: AppColors.goldText,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Tunjukkan nomor tiket ini ke petugas valet lobi saat pengambilan mobil.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.8,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 17, 18, 19),
            child: Column(
              children: [
                VehicleSummaryRow(
                  ticket: ticket,
                  onVehicleTap: widget.onVehicleTap,
                  trailing: StatusBadge(
                    text: ticket.statusText,
                    isActive: ticket.isActive,
                  ),
                ),
                const SizedBox(height: 18),
                TicketDetailRow(label: 'Waktu masuk', value: ticket.entryTime),
                const SizedBox(height: 12),
                TicketDetailRow(
                  label: 'Area parkir',
                  value: ticket.parkingArea,
                ),
                const SizedBox(height: 12),
                TicketDetailRow(
                  label: 'Petugas valet',
                  value: ticket.valetOfficerName,
                ),
                const SizedBox(height: 12),
                if (ticket.isActive) ...[
                  TicketDetailRow(
                    label: ticket.isWaitingForParking
                        ? 'Status timer parkir'
                        : (ticket.isOvertime
                              ? 'Status waktu (Melewati batas)'
                              : 'Sisa waktu parkir'),
                    value: ticket.isWaitingForParking
                        ? 'Menunggu diparkirkan (${ticket.bookedHours} jam)'
                        : (ticket.isOvertime
                              ? '+${ticket.overtimeStopwatchText} (${ticket.overtimeHours} jam)'
                              : '${ticket.countdownText} (${ticket.bookedHours} jam)'),
                    isHighlight: ticket.isWaitingForParking ||
                        ticket.isExpiringSoon ||
                        ticket.isOvertime,
                  ),
                  const SizedBox(height: 12),
                  TicketDetailRow(
                    label: 'Valet & parkir (${ticket.bookedHours} jam) Lunas',
                    value: ParkingTicket.formatRupiah(
                      ticket.valetFeeAmount + ticket.prepaidParkingFee,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TicketDetailRow(
                    label: 'Biaya akumulasi tambahan',
                    value: ticket.isOvertime
                        ? ticket.formattedOvertimeFee
                        : 'Rp0 (Dalam kuota)',
                    isHighlight: ticket.isOvertime,
                  ),
                ] else ...[
                  TicketDetailRow(
                    label: 'Durasi parkir',
                    value: ticket.currentDuration,
                  ),
                  const SizedBox(height: 12),
                  TicketDetailRow(
                    label: 'Total valet & parkir',
                    value: ticket.formattedGrandTotal,
                    isHighlight: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VehicleSummaryRow extends StatelessWidget {
  final ParkingTicket ticket;
  final VoidCallback? onVehicleTap;
  final Widget? trailing;

  const VehicleSummaryRow({
    super.key,
    required this.ticket,
    this.onVehicleTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onVehicleTap,
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: 88,
            height: 46,
            child: Center(
              child: AnimatedVehicleIllustration(
                sizeCategory: ticket.vehicleSize,
                colorName: ticket.vehicleSpecs,
                photoBytes: ticket.vehiclePhotoBytes,
                width: 84,
                height: 48,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ticket.vehicleName,
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 15.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                ticket.plateNumber,
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                ticket.vehicleSpecs,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12.2),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String text;
  final bool isActive;

  const StatusBadge({super.key, required this.text, this.isActive = true});

  @override
  Widget build(BuildContext context) {
    final fg = isActive ? AppColors.badgeGreen : AppColors.textSecondary;
    final bg = isActive ? AppColors.badgeBg : AppColors.surfaceSubtle;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class TicketDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isHighlight;

  const TicketDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.isHighlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13.2),
        ),
        Text(
          value,
          style: TextStyle(
            color: AppColors.darkPrimary,
            fontSize: isHighlight ? 14.8 : 13.2,
            fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
