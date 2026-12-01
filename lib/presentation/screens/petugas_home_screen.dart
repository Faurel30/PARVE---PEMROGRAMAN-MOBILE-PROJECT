import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/models/ticket_data.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/supabase_service.dart';
import 'auth/welcome_screen.dart';
import 'vehicle_list_screen.dart';
import 'notifications_screen.dart';
import 'parking_slot_screen.dart';

class PetugasHomeScreen extends StatefulWidget {
  final bool animateLaser;
  final Officer? initialOfficer;

  const PetugasHomeScreen({
    super.key,
    this.animateLaser = true,
    this.initialOfficer,
  });

  @override
  State<PetugasHomeScreen> createState() => _PetugasHomeScreenState();
}

class _PetugasHomeScreenState extends State<PetugasHomeScreen> {
  int _currentTab = 0; // 0: Kendaraan, 1: Slot Parkir, 2: Notifikasi
  String? _vehicleInitialFilter;
  late Officer _currentOfficer;

  List<ValetVehicle> _vehicles = SupabaseService.instance.currentVehicles;
  List<OfficerNotification> _notifications =
      SupabaseService.instance.currentNotifications;

  StreamSubscription<List<ValetVehicle>>? _vehicleSubscription;
  StreamSubscription<List<OfficerNotification>>? _notifSubscription;
  Timer? _expiryMonitorTimer;

  final Set<String> _notifiedExpiringSoon = {};
  final Set<String> _notifiedExpired = {};
  bool _isBannerDismissed = false;

  @override
  void initState() {
    super.initState();
    _currentOfficer = widget.initialOfficer ??
        AuthService.instance.currentOfficer ??
        Officer.andi;

    _vehicleSubscription =
        SupabaseService.instance.streamVehicles().listen((vehicles) {
      if (mounted && vehicles.isNotEmpty) {
        setState(() {
          _vehicles = List.from(vehicles);
        });
        _checkExpiringVehicles(showSnackBar: false);
      }
    });

    _notifSubscription =
        SupabaseService.instance.streamNotifications().listen((notifs) {
      if (mounted && notifs.isNotEmpty) {
        setState(() {
          _notifications = List.from(notifs);
        });
      }
    });

    _expiryMonitorTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _checkExpiringVehicles(showSnackBar: true);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkExpiringVehicles(showSnackBar: true);
      }
    });

    SupabaseService.instance.fetchAndSyncTickets();
  }

  @override
  void dispose() {
    _expiryMonitorTimer?.cancel();
    _vehicleSubscription?.cancel();
    _notifSubscription?.cancel();
    super.dispose();
  }

  List<ValetVehicle> get _expiringVehicles {
    final now = DateTime.now();
    return _vehicles.where((v) {
      if (v.status != ValetVehicleStatus.terparkir) return false;
      return v.isExpiringSoon(now) || v.isExpired(now);
    }).toList();
  }

  void _checkExpiringVehicles({required bool showSnackBar}) {
    final now = DateTime.now();
    bool hasAnyExpiring = false;

    for (final v in _vehicles) {
      if (v.status != ValetVehicleStatus.terparkir) continue;
      final remaining = v.remainingDuration(now);
      if (remaining == null) continue;

      if (remaining <= Duration.zero) {
        hasAnyExpiring = true;
        if (!_notifiedExpired.contains(v.ticketNumber)) {
          _notifiedExpired.add(v.ticketNumber);
          _isBannerDismissed = false;
          final notif = OfficerNotification.parkingExpiring(
            vehicle: v,
            remaining: remaining,
          );
          SupabaseService.instance.addNotification(notif);
          if (showSnackBar && mounted) {
            _showExpiringSnackBar(v, remaining, isExpired: true);
          }
        }
      } else if (remaining <=
          const Duration(minutes: ValetVehicle.expiringWarningMinutes)) {
        _notifiedExpired.remove(v.ticketNumber);
        hasAnyExpiring = true;
        if (!_notifiedExpiringSoon.contains(v.ticketNumber)) {
          _notifiedExpiringSoon.add(v.ticketNumber);
          _isBannerDismissed = false;
          final notif = OfficerNotification.parkingExpiring(
            vehicle: v,
            remaining: remaining,
          );
          SupabaseService.instance.addNotification(notif);
          if (showSnackBar && mounted) {
            _showExpiringSnackBar(v, remaining, isExpired: false);
          }
        }
      } else {
        _notifiedExpired.remove(v.ticketNumber);
        _notifiedExpiringSoon.remove(v.ticketNumber);
      }
    }

    if (hasAnyExpiring && mounted) {
      setState(() {});
    }
  }

  void _showExpiringSnackBar(
    ValetVehicle vehicle,
    Duration remaining, {
    required bool isExpired,
  }) {
    final mins = remaining.inMinutes.clamp(0, 999);
    final message = isExpired
        ? 'Waktu parkir ${vehicle.plateNumber} (Slot ${vehicle.slot}) telah habis!'
        : 'Waktu parkir ${vehicle.plateNumber} (Slot ${vehicle.slot}) hampir habis (${mins == 0 ? '< 1' : mins} mnt lagi)';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
        content: Row(
          children: [
            Icon(
              isExpired
                  ? Icons.timer_off_outlined
                  : Icons.warning_amber_rounded,
              color: isExpired
                  ? const Color(0xFFEF4444)
                  : const Color(0xFFF59E0B),
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF231D12),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(14),
        duration: const Duration(seconds: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isExpired
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B),
          ),
        ),
        action: SnackBarAction(
          label: 'Lihat',
          textColor: AppColors.goldPrimary,
          onPressed: () {
            setState(() {
              _vehicleInitialFilter = 'Terparkir';
              _currentTab = 0;
            });
          },
        ),
      ),
    );
  }

  void _onAddNewVehicle(ValetVehicle newVehicle, OfficerNotification newNotif) {
    SupabaseService.instance.insertWalkInVehicleToSupabase(
      newVehicle,
      notification: newNotif,
    );
  }

  void _onUpdateVehicle(
    ValetVehicle updatedVehicle,
    OfficerNotification? newNotif,
  ) {
    SupabaseService.instance.updateVehicleInSupabase(
      updatedVehicle,
      notification: newNotif,
    );

    if (newNotif != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                color: AppColors.goldPrimary,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${newNotif.title} (${updatedVehicle.plateNumber})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF1E2129),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          action: SnackBarAction(
            label: 'Log',
            textColor: AppColors.goldPrimary,
            onPressed: () => setState(() => _currentTab = 2),
          ),
        ),
      );
    }
  }

  void _switchToNotifications() {
    setState(() {
      _currentTab = 2;
    });
  }

  void _switchToVehicles() {
    setState(() {
      _currentTab = 0;
    });
  }

  void _showOfficerMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.goldDarkBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.goldBorder),
                      ),
                      child: Center(
                        child: Text(
                          _currentOfficer.initials,
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _currentOfficer.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_currentOfficer.officerId.isNotEmpty ? "${_currentOfficer.officerId} · " : ""}${_currentOfficer.location}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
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
                        color: AppColors.successGreenDark,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'Aktif Bertugas',
                        style: TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(color: AppColors.divider, height: 1),
                const SizedBox(height: 12),
                const Text(
                  'GANTI LOKASI PENUGASAN MALL:',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: Officer.officialMalls.map((mall) {
                    final isCurrent =
                        _currentOfficer.location.toLowerCase() ==
                            mall.toLowerCase();
                    return InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _currentOfficer =
                              _currentOfficer.copyWith(location: mall);
                        });
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? AppColors.goldDarkBg
                              : AppColors.card,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isCurrent
                                ? AppColors.goldPrimary
                                : AppColors.border,
                          ),
                        ),
                        child: Text(
                          mall,
                          style: TextStyle(
                            color: isCurrent
                                ? AppColors.goldPrimary
                                : AppColors.textSecondary,
                            fontSize: 11.5,
                            fontWeight:
                                isCurrent ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                const Divider(color: AppColors.divider, height: 1),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.goldPrimary,
                    ),
                  ),
                  title: const Text(
                    'Serah Terima Shift (Ganti Personel)',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Beralih cepat antar petugas shift aktif',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _toggleOfficer();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B1212),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.logout_rounded,
                      color: Color(0xFFEF4444),
                    ),
                  ),
                  title: const Text(
                    'Akhiri Shift (Logout)',
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Keluar dari terminal operasional petugas',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    AuthService.instance.logout();
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WelcomeScreen(),
                      ),
                      (route) => false,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _toggleOfficer() {
    setState(() {
      if (_currentOfficer.name == Officer.andi.name) {
        _currentOfficer = Officer.rizky;
      } else if (_currentOfficer.name == Officer.rizky.name) {
        _currentOfficer = Officer.fajar;
      } else {
        _currentOfficer = Officer.andi;
      }
    });

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
        content: Text(
          'Personel aktif: ${_currentOfficer.name} (${_currentOfficer.location})',
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
        ),
        backgroundColor: AppColors.card,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildBody() {
    switch (_currentTab) {
      case 0:
        return VehicleListScreen(
          officer: _currentOfficer,
          vehicles: _vehicles,
          initialFilter: _vehicleInitialFilter,
          unreadNotifications: _notifications.length,
          onAddNewVehicle: _onAddNewVehicle,
          onUpdateVehicle: _onUpdateVehicle,
          onOpenNotifications: _switchToNotifications,
          onSwitchOfficer: _showOfficerMenu,
          onRefreshSupabase: () =>
              SupabaseService.instance.fetchAndSyncTickets(),
        );
      case 1:
        return ParkingSlotScreen(
          officer: _currentOfficer,
          vehicles: _vehicles,
          onOpenNotifications: _switchToNotifications,
          onSwitchOfficer: _showOfficerMenu,
        );
      case 2:
      default:
        return NotificationsScreen(
          officer: _currentOfficer,
          notifications: _notifications,
          onBackToVehicles: _switchToVehicles,
          onBackToScan: _switchToVehicles,
          onSwitchOfficer: _showOfficerMenu,
        );
    }
  }

  Widget _buildExpiringAlertBanner() {
    final expiring = _expiringVehicles;
    if (expiring.isEmpty || _isBannerDismissed) {
      return const SizedBox.shrink();
    }

    final first = expiring.first;
    final remaining = first.remainingDuration() ?? Duration.zero;
    final hasExpired = expiring.any((v) => v.isExpired());
    final accentColor =
        hasExpired ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
    final bgColor =
        hasExpired ? const Color(0xFF2B1215) : const Color(0xFF2B200E);
    final borderColor =
        hasExpired ? const Color(0xFF5C1E24) : const Color(0xFF664714);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          Icon(
            hasExpired
                ? Icons.timer_off_outlined
                : Icons.warning_amber_rounded,
            color: accentColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasExpired
                      ? 'Waktu Parkir Habis (${expiring.length} kendaraan)'
                      : 'Waktu Parkir Mau Habis (${expiring.length} kendaraan)',
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  first.overtimeFee() > 0
                      ? '${first.plateNumber} · Slot ${first.slot} · ${ValetVehicle.formatCountdown(remaining)} · Akumulasi +${ValetVehicle.formatRupiah(first.overtimeFee())}'
                      : '${first.plateNumber} · Slot ${first.slot} · ${ValetVehicle.formatCountdown(remaining)}',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _vehicleInitialFilter = 'Terparkir';
                _currentTab = 0;
              });
            },
            style: TextButton.styleFrom(
              foregroundColor: accentColor,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Lihat',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          InkWell(
            onTap: () => setState(() => _isBannerDismissed = true),
            borderRadius: BorderRadius.circular(6),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                _buildExpiringAlertBanner(),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Container(
        height: 68,
        decoration: const BoxDecoration(
          color: AppColors.navBackground,
          border: Border(
            top: BorderSide(color: AppColors.divider, width: 1),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _buildBottomNav(),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    final pendingCount = _vehicles
        .where(
          (v) =>
              v.status == ValetVehicleStatus.akanDatang ||
              v.status == ValetVehicleStatus.mauDiambil,
        )
        .length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildNavItem(
            index: 0,
            icon: Icons.directions_car_outlined,
            label: 'Antrean Valet',
            isActive: _currentTab == 0,
            badgeCount: pendingCount,
            onTap: () => setState(() => _currentTab = 0),
          ),
          _buildNavItem(
            index: 1,
            icon: Icons.grid_view_rounded,
            label: 'Denah Slot',
            isActive: _currentTab == 1,
            onTap: () => setState(() => _currentTab = 1),
          ),
          _buildNavItem(
            index: 2,
            icon: Icons.receipt_long_outlined,
            label: 'Log Aktivitas',
            isActive: _currentTab == 2,
            badgeCount: _notifications.length,
            onTap: () => setState(() => _currentTab = 2),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(
          horizontal: isActive ? 14 : 10,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: isActive ? AppColors.navActiveBg : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isActive
              ? Border.all(
                  color: AppColors.goldBorder.withValues(alpha: 0.7),
                  width: 1,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isActive
                  ? AppColors.goldPrimary
                  : AppColors.navInactiveText,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isActive
                    ? AppColors.goldPrimary
                    : AppColors.navInactiveText,
                fontSize: 12,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.goldPrimary.withValues(alpha: 0.2)
                      : AppColors.card,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '$badgeCount',
                  style: TextStyle(
                    color: isActive
                        ? AppColors.goldPrimary
                        : AppColors.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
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
