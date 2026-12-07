import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_colors.dart';
import '../models/auth_store.dart';
import '../models/ticket_model.dart';
import '../widgets/parve_bottom_nav.dart';
import '../widgets/parve_header.dart';
import '../widgets/ticket_card.dart';
import 'ambil_kendaraan_screen.dart';
import 'beranda_screen.dart';
import 'dompet_screen.dart';
import 'extend_waktu_screen.dart';
import 'kendaraan_saya_screen.dart';
import 'konfirmasi_terima_mobil_screen.dart';
import 'pantau_kendaraan_screen.dart';
import 'pesan_valet_screen.dart';
import 'profil_screen.dart';

class AktivitasScreen extends StatefulWidget {
  final int initialTabIndex;

  const AktivitasScreen({super.key, this.initialTabIndex = 0});

  @override
  State<AktivitasScreen> createState() => _AktivitasScreenState();
}

class _AktivitasScreenState extends State<AktivitasScreen> {
  late int _selectedTabIndex = widget.initialTabIndex;
  Timer? _syncTimer;

  List<ParkingTicket> get _activeTickets => AuthStore.activeTickets;

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    AuthStore.sessionNotifier.addListener(_onSessionChanged);
    AuthStore.ensureSessionLoaded();
    AuthStore.refreshActiveTicketsFromSupabase();
    _syncTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _activeTickets.isNotEmpty) {
        AuthStore.refreshActiveTicketsFromSupabase();
      }
    });
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    AuthStore.sessionNotifier.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _updateActiveTicket(ParkingTicket updated) {
    setState(() => AuthStore.upsertActiveTicket(updated));
  }

  Future<void> _openKendaraanSaya() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const KendaraanSayaScreen()),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openExtendWaktu(ParkingTicket ticket) async {
    final updated = await Navigator.push<ParkingTicket>(
      context,
      MaterialPageRoute(
        builder: (context) => ExtendWaktuScreen(
          ticket: ticket,
          onTicketUpdated: (newTicket) {
            if (mounted) {
              _updateActiveTicket(newTicket);
            }
          },
        ),
      ),
    );
    if (updated != null && mounted) {
      _updateActiveTicket(updated);
    }
  }

  Future<void> _openAmbilMobil(ParkingTicket ticket) async {
    final updated = await Navigator.push<ParkingTicket>(
      context,
      MaterialPageRoute(
        builder: (context) => AmbilKendaraanScreen(
          ticket: ticket,
          onTicketUpdated: (newTicket) {
            if (mounted) {
              _updateActiveTicket(newTicket);
            }
          },
        ),
      ),
    );
    if (updated != null && mounted) {
      _updateActiveTicket(updated);
    }
  }

  Future<void> _openKonfirmasiTerima(ParkingTicket ticket) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => KonfirmasiTerimaMobilScreen(
          ticket: ticket,
          remainingBalanceAfterPay: AuthStore.walletBalance,
          onTicketUpdated: (newTicket) {
            if (mounted) {
              setState(() {});
            }
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openPantauKendaraan(ParkingTicket ticket) async {
    final updated = await Navigator.push<ParkingTicket>(
      context,
      MaterialPageRoute(
        builder: (context) => PantauKendaraanScreen(
          ticket: ticket,
          onTicketUpdated: (newTicket) {
            if (mounted) {
              _updateActiveTicket(newTicket);
            }
          },
        ),
      ),
    );
    if (updated != null && mounted) {
      _updateActiveTicket(updated);
    }
  }

  void _onBottomNavTap(int index) {
    if (index == 0) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          settings: const RouteSettings(name: '/home'),
          pageBuilder: (_, _, _) => const BerandaScreen(),
          transitionDuration: Duration.zero,
        ),
      );
    } else if (index == 2) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          settings: const RouteSettings(name: '/dompet'),
          pageBuilder: (_, _, _) => const DompetScreen(),
          transitionDuration: Duration.zero,
        ),
      );
    } else if (index == 3) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          settings: const RouteSettings(name: '/profil'),
          pageBuilder: (_, _, _) => const ProfilScreen(),
          transitionDuration: Duration.zero,
        ),
      );
    }
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Bantuan Tiket Digital',
          style: TextStyle(color: AppColors.darkPrimary),
        ),
        content: Text(
          'Tunjukkan nomor tiket digital dan plat kendaraan kepada petugas valet di lobi saat mengambil mobil Anda. Anda dapat memperpanjang waktu parkir sebelum countdown habis.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Mengerti'),
          ),
        ],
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
                      ParveHeader(
                        title: 'Aktivitas',
                        onHelpTap: _showHelpDialog,
                      ),
                      const SizedBox(height: 15),
                      _buildSegmentedTabs(),
                      const SizedBox(height: 17),
                      if (_selectedTabIndex == 0) ...[
                        if (_activeTickets.isNotEmpty) ...[
                          for (int i = 0; i < _activeTickets.length; i++) ...[
                            if (i > 0) ...[
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                ),
                                child: Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: AppColors.divider,
                                ),
                              ),
                            ],
                            TicketCard(
                              ticket: _activeTickets[i],
                              onVehicleTap: _openKendaraanSaya,
                            ),
                            const SizedBox(height: 12),
                            if (!_activeTickets[i].isPickupRequested) ...[
                              if (_activeTickets[i].isWaitingForParking) ...[
                                _buildAmbilButton(_activeTickets[i]),
                              ] else ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: _buildExtendButton(
                                        _activeTickets[i],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: _buildAmbilButton(
                                        _activeTickets[i],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 10),
                            ] else ...[
                              _buildKonfirmasiTerimaButton(_activeTickets[i]),
                              const SizedBox(height: 10),
                            ],
                            _buildPantauButton(_activeTickets[i]),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            'Perpanjang waktu (Rp15.000/jam) sebelum habis agar tidak terkena biaya akumulasi Rp20.000/jam.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11.6,
                            ),
                          ),
                          const SizedBox(height: 14),
                          _buildBookAnotherCarButton(),
                        ] else ...[
                          _buildEmptyActiveTicketCard(),
                        ],
                      ] else ...[
                        if (AuthStore.ticketHistory.isEmpty) ...[
                          _buildEmptyHistoryCard(),
                        ] else ...[
                          for (final item in AuthStore.ticketHistory) ...[
                            TicketCard(ticket: item),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              ParveBottomNav(currentIndex: 1, onTap: _onBottomNavTap),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentedTabs() {
    final activeCount = _activeTickets.length;
    final tabs = [
      activeCount > 1 ? 'Tiket aktif ($activeCount)' : 'Tiket aktif',
      'Riwayat parkir',
    ];
    return Row(
      children: List.generate(tabs.length, (i) {
        final isSelected = _selectedTabIndex == i;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: i == 0 ? 0 : 4,
              right: i == 0 ? 4 : 0,
            ),
            child: GestureDetector(
              onTap: () => setState(() => _selectedTabIndex = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.heroDark : AppColors.surface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: isSelected
                        ? Colors.transparent
                        : AppColors.cardBorder,
                  ),
                ),
                child: Text(
                  tabs[i],
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppColors.textSecondary,
                    fontSize: 12.8,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildEmptyActiveTicketCard() {
    final hasHistory = AuthStore.ticketHistory.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 32, 22, 26),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.navPillBg,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.confirmation_number_outlined,
              color: AppColors.navActive,
              size: 27,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Tidak ada tiket parkir aktif',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.darkPrimary,
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasHistory
                ? 'Kendaraan Anda sudah diambil dan tiket aktif telah selesai. '
                      'Tiket sebelumnya kini tersimpan di tab Riwayat parkir.'
                : 'Anda belum memiliki sesi parkir yang sedang berjalan. '
                      'Pesan layanan valet saat tiba di mall pilihan Anda.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.6,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 22),
          Material(
            color: AppColors.goldButton,
            borderRadius: BorderRadius.circular(11),
            child: InkWell(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PesanValetScreen()),
                );
                if (mounted) setState(() {});
              },
              borderRadius: BorderRadius.circular(11),
              child: const SizedBox(
                height: 47,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.directions_car_outlined,
                      size: 18,
                      color: AppColors.onGold,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Pesan valet sekarang',
                      style: TextStyle(
                        color: AppColors.onGold,
                        fontSize: 13.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (hasHistory) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.darkPrimary,
                side: BorderSide(color: AppColors.cardBorder, width: 1.2),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              onPressed: () => setState(() => _selectedTabIndex = 1),
              icon: const Icon(Icons.history_rounded, size: 18),
              label: const Text(
                'Lihat riwayat parkir',
                style: TextStyle(fontSize: 13.2, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyHistoryCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 32, 22, 28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder, width: 1.2),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.history_rounded,
              color: AppColors.textMuted,
              size: 26,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Belum ada riwayat parkir',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.darkPrimary,
              fontSize: 16.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Riwayat tiket parkir valet Anda akan tersimpan secara otomatis di sini setelah sesi parkir selesai.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.4,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtendButton(ParkingTicket ticket) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => _openExtendWaktu(ticket),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.goldButton, width: 1.3),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.more_time_rounded,
                size: 17,
                color: AppColors.navActive,
              ),
              const SizedBox(width: 6),
              Text(
                'Extend waktu',
                style: TextStyle(
                  color: AppColors.darkPrimary,
                  fontSize: 13.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAmbilButton(ParkingTicket ticket) {
    final isWaiting = ticket.isWaitingForParking;
    return Material(
      color: AppColors.heroDark,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => _openAmbilMobil(ticket),
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isWaiting
                    ? Icons.confirmation_number_outlined
                    : Icons.directions_car_outlined,
                size: 17,
                color: AppColors.goldText,
              ),
              const SizedBox(width: 6),
              Text(
                isWaiting ? 'Lihat tiket aktif' : 'Ambil mobil',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKonfirmasiTerimaButton(ParkingTicket ticket) {
    final ready = ticket.isOfficerCompleted;
    return Material(
      color: AppColors.heroDark,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => _openKonfirmasiTerima(ticket),
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          height: 46,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                ready
                    ? Icons.check_circle_outline_rounded
                    : Icons.hourglass_top_rounded,
                size: 17,
                color: AppColors.goldText,
              ),
              const SizedBox(width: 7),
              Text(
                ready
                    ? 'Konfirmasi mobil sudah diterima'
                    : 'Status penjemputan di lobi',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPantauButton(ParkingTicket ticket) {
    return Material(
      color: AppColors.goldButton,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => _openPantauKendaraan(ticket),
        borderRadius: BorderRadius.circular(11),
        child: const SizedBox(
          height: 49,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.gps_fixed_rounded, size: 18, color: AppColors.onGold),
              SizedBox(width: 9),
              Text(
                'Pantau kendaraan',
                style: TextStyle(
                  color: AppColors.onGold,
                  fontSize: 14.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookAnotherCarButton() {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.darkPrimary,
        side: BorderSide(color: AppColors.cardBorder, width: 1.2),
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PesanValetScreen()),
        );
        if (mounted) setState(() {});
      },
      icon: Icon(
        Icons.add_circle_outline_rounded,
        size: 18,
        color: AppColors.navActive,
      ),
      label: const Text(
        'Pesan valet untuk mobil lain',
        style: TextStyle(fontSize: 13.0, fontWeight: FontWeight.w600),
      ),
    );
  }
}
