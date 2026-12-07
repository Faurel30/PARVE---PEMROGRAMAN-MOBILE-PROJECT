import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_colors.dart';
import '../models/auth_store.dart';
import '../models/booking_models.dart';
import '../models/ticket_model.dart';
import '../services/midtrans_service.dart';

Future<void> showMidtransSandboxSheet({
  required BuildContext context,
  required PaymentMethodOption method,
  required int amount,
  required String description,
  required VoidCallback onConfirmed,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    isDismissible: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _MidtransSnapPaymentSheet(
      method: method,
      amount: amount,
      description: description,
      onConfirmed: onConfirmed,
    ),
  );
}

class _MidtransSnapPaymentSheet extends StatefulWidget {
  final PaymentMethodOption method;
  final int amount;
  final String description;
  final VoidCallback onConfirmed;

  const _MidtransSnapPaymentSheet({
    required this.method,
    required this.amount,
    required this.description,
    required this.onConfirmed,
  });

  @override
  State<_MidtransSnapPaymentSheet> createState() =>
      _MidtransSnapPaymentSheetState();
}

class _MidtransSnapPaymentSheetState extends State<_MidtransSnapPaymentSheet> {
  bool _isCreating = true;
  bool _isChecking = false;
  bool _hasOpenedSnap = false;
  bool _isCompleted = false;
  String? _errorMessage;
  String _statusLabel = 'Menyiapkan transaksi Midtrans Snap...';
  MidtransSnapSession? _session;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initSnapTransaction();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initSnapTransaction() async {
    setState(() {
      _isCreating = true;
      _errorMessage = null;
      _statusLabel = 'Menghubungkan ke Midtrans Snap Sandbox...';
    });

    final user = AuthStore.currentUser;
    try {
      final session = await MidtransService.createSnapTransaction(
        amount: widget.amount,
        description: widget.description,
        paymentType: widget.method.midtransPaymentType,
        customerName:
            (user != null && user.fullName.trim().isNotEmpty)
                ? user.fullName.trim()
                : 'Pelanggan PARVE',
        customerEmail:
            (user != null && user.email.trim().isNotEmpty)
                ? user.email.trim()
                : 'user@parve.id',
        customerPhone:
            (user != null && user.phone.trim().isNotEmpty)
                ? user.phone.trim()
                : '081234567890',
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _isCreating = false;
        _statusLabel = 'Menunggu pembayaran di halaman Midtrans Snap';
      });
    } on MidtransException catch (e) {
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCreating = false;
        _errorMessage = 'Terjadi kesalahan saat membuat transaksi: $e';
      });
    }
  }

  Future<void> _openSnapPage() async {
    final session = _session;
    if (session == null) return;

    final uri = Uri.parse(session.redirectUrl);
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );

    if (!mounted) return;
    if (!launched) {
      setState(() {
        _errorMessage =
            'Gagal membuka halaman pembayaran Midtrans. Pastikan pop-up browser diizinkan.';
      });
      return;
    }

    setState(() {
      _hasOpenedSnap = true;
      _statusLabel =
          'Menunggu konfirmasi bayar dari Midtrans (dicek otomatis)...';
    });
    _startAutoPolling();
  }

  Future<void> _openSimulator() async {
    final uri = Uri.parse(MidtransService.simulatorUrl);
    await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  }

  void _startAutoPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_isChecking && !_isCompleted && mounted) {
        _checkStatus(silent: true);
      }
    });
  }

  Future<void> _checkStatus({bool silent = false}) async {
    final session = _session;
    if (session == null || _isCompleted) return;

    if (!silent) {
      setState(() {
        _isChecking = true;
        _errorMessage = null;
      });
    } else {
      _isChecking = true;
    }

    try {
      final status = await MidtransService.checkTransactionStatus(
        session.orderId,
      );
      if (!mounted) return;

      if (status.isPaid) {
        _pollTimer?.cancel();
        _isCompleted = true;
        Navigator.pop(context);
        widget.onConfirmed();
        return;
      }

      if (status.isFailed) {
        _pollTimer?.cancel();
        setState(() {
          _isChecking = false;
          _statusLabel = 'Transaksi ${status.transactionStatus.toUpperCase()}';
          _errorMessage =
              'Pembayaran dibatalkan atau kedaluwarsa. Silakan buat transaksi ulang.';
        });
        return;
      }

      setState(() {
        _isChecking = false;
        _statusLabel = status.transactionStatus == 'waiting_selection'
            ? 'Menunggu pelanggan menyelesaikan pembayaran di Midtrans Snap...'
            : 'Status Midtrans: ${status.transactionStatus.toUpperCase()} (belum lunas)';
      });
    } on MidtransException catch (e) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        if (!silent) _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final formattedAmount = ParkingTicket.formatRupiah(widget.amount);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(21, 18, 21, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.navPillBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'MIDTRANS SNAP SANDBOX • ${widget.method.midtransPaymentType.toUpperCase()}',
                    style: TextStyle(
                      color: AppColors.navActive,
                      fontSize: 10.6,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AppColors.darkPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Pembayaran ${widget.method.title}',
              style: TextStyle(
                color: AppColors.darkPrimary,
                fontSize: 17.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.description}: $formattedAmount',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.6,
              ),
            ),
            const SizedBox(height: 16),

            if (_isCreating) ...[
              Container(
                padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.bgPage,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        color: AppColors.goldButton,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _statusLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_errorMessage != null && _session == null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4F2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF3C4BC)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: Color(0xFFB42318),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Midtrans Backend Belum Siap',
                          style: TextStyle(
                            color: Color(0xFFB42318),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Color(0xFF7A271A),
                        fontSize: 12.2,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _initSnapTransaction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldButton,
                    foregroundColor: AppColors.onGold,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Coba Hubungkan Lagi',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ] else if (_session != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.bgPage,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Order ID Midtrans',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                        Text(
                          _session!.orderId,
                          style: TextStyle(
                            color: AppColors.darkPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: AppColors.navActive,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _statusLabel,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.2,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  style: const TextStyle(
                    color: Color(0xFFB42318),
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _openSnapPage,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(
                    _hasOpenedSnap
                        ? 'Buka Ulang Halaman Midtrans'
                        : 'Bayar via Midtrans • $formattedAmount',
                    style: const TextStyle(
                      fontSize: 14.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldButton,
                    foregroundColor: AppColors.onGold,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _isChecking ? null : () => _checkStatus(),
                  icon: _isChecking
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.darkPrimary,
                          ),
                        )
                      : Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: AppColors.darkPrimary,
                        ),
                  label: Text(
                    _isChecking
                        ? 'Memeriksa status...'
                        : 'Saya Sudah Bayar • Cek Status',
                    style: TextStyle(
                      color: AppColors.darkPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.cardBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: TextButton(
                  onPressed: _openSimulator,
                  child: Text(
                    'Buka Midtrans Sandbox Simulator (simulator.sandbox.midtrans.com)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.navActive,
                      fontSize: 11.8,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
