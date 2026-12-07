import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/models/ticket_data.dart';
import '../widgets/parve_header.dart';

class NotificationsScreen extends StatefulWidget {
  final Officer officer;
  final List<OfficerNotification> notifications;
  final VoidCallback? onBackToVehicles;
  final VoidCallback? onBackToScan;
  final VoidCallback onSwitchOfficer;
  final VoidCallback? onClearNotifications;

  const NotificationsScreen({
    super.key,
    required this.officer,
    required this.notifications,
    this.onBackToVehicles,
    this.onBackToScan,
    required this.onSwitchOfficer,
    this.onClearNotifications,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Set<String> _expandedIds = {};

  void _toggleExpanded(String id) {
    setState(() {
      if (_expandedIds.contains(id)) {
        _expandedIds.remove(id);
      } else {
        _expandedIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ParveHeader(
            officer: widget.officer,
            unreadNotifications: widget.notifications.length,
            onSwitchOfficer: widget.onSwitchOfficer,
          ),
          const SizedBox(height: 16),
          const Text(
            'Log Aktivitas & Sinyal Operasional',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 19.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Catatan riwayat pergerakan kendaraan valet dan permintaan penjemputan lobi untuk ${widget.officer.name}.',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'RIWAYAT OPERASIONAL TERKINI',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                ),
              ),
              Text(
                '${widget.notifications.length} Tercatat',
                style: const TextStyle(
                  color: AppColors.goldPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (widget.notifications.isEmpty)
            _buildEmptyState()
          else
            ...widget.notifications.map((notif) => _buildNotificationCard(notif)),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton(
              onPressed: widget.onBackToVehicles ?? widget.onBackToScan,
              style: OutlinedButton.styleFrom(
                backgroundColor: AppColors.card,
                side: const BorderSide(color: AppColors.goldBorder, width: 1.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Kembali ke Antrean Kendaraan',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: const Column(
        children: [
          Text(
            'Belum Ada Log Aktivitas',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Setiap pemesanan baru dan permintaan jemput mobil dari aplikasi pelanggan akan muncul secara otomatis.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationCard(OfficerNotification notif) {
    final isExpanded = _expandedIds.contains(notif.id);

    final Color accentColor;
    final String statusTag;

    if (notif.isWarning) {
      final isExpired = notif.title.toLowerCase().contains('telah habis');
      accentColor =
          isExpired ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
      statusTag = isExpired ? 'WAKTU HABIS' : 'HAMPIR HABIS';
    } else {
      switch (notif.vehicleStatus) {
        case ValetVehicleStatus.akanDatang:
          accentColor = AppColors.goldPrimary;
          statusTag = 'DROP-OFF';
          break;
        case ValetVehicleStatus.terparkir:
          accentColor = AppColors.successGreen;
          statusTag = 'TERPARKIR';
          break;
        case ValetVehicleStatus.mauDiambil:
          accentColor = const Color(0xFF38BDF8);
          statusTag = 'JEMPUT LOBI';
          break;
        case ValetVehicleStatus.sudahDiambil:
        case null:
          accentColor = AppColors.textSecondary;
          statusTag = 'SELESAI';
          break;
      }
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => _toggleExpanded(notif.id),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                statusTag,
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Text(
                              notif.time,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          notif.title,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${notif.subtitle} Â· ${notif.authorInfo}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textMuted,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(color: AppColors.divider, height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDetailRow(
                    'Kode Tiket',
                    notif.ticket.ticketNumber,
                    isMono: true,
                  ),
                  const SizedBox(height: 6),
                  _buildDetailRow('Nomor Plat', notif.ticket.plateNumber),
                  const SizedBox(height: 6),
                  _buildDetailRow('Nama Pelanggan', notif.ticket.driverName),
                  const SizedBox(height: 6),
                  _buildDetailRow('Lokasi & Slot', notif.ticket.slot),
                  const SizedBox(height: 6),
                  _buildDetailRow(
                    'Petugas Penanggung Jawab',
                    notif.ticket.officerName,
                  ),
                  const SizedBox(height: 6),
                  _buildDetailRow(
                    'Status Pembayaran',
                    notif.ticket.paymentStatus,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isMono = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFamily: isMono ? 'monospace' : null,
            ),
          ),
        ),
      ],
    );
  }
}
