import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/models/ticket_data.dart';
import '../widgets/parve_header.dart';

class VehicleListScreen extends StatefulWidget {
  final Officer officer;
  final List<ValetVehicle> vehicles;
  final Function(ValetVehicle newVehicle, OfficerNotification newNotif)?
      onAddNewVehicle;
  final Function(ValetVehicle updatedVehicle, OfficerNotification? newNotif)?
      onUpdateVehicle;
  final VoidCallback onOpenNotifications;
  final VoidCallback onSwitchOfficer;
  final Future<void> Function()? onRefreshSupabase;
  final String? initialFilter;
  final int unreadNotifications;

  const VehicleListScreen({
    super.key,
    required this.officer,
    required this.vehicles,
    this.onAddNewVehicle,
    this.onUpdateVehicle,
    required this.onOpenNotifications,
    required this.onSwitchOfficer,
    this.onRefreshSupabase,
    this.initialFilter,
    this.unreadNotifications = 1,
  });

  @override
  State<VehicleListScreen> createState() => _VehicleListScreenState();
}

class _VehicleListScreenState extends State<VehicleListScreen> {
  String _selectedFilter = 'Semua';
  String _selectedMall = 'Semua Lokasi Mall';
  String _searchQuery = '';
  bool _isRefreshing = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _countdownTimer;

  final List<String> _filters = [
    'Semua',
    'Mau Diparkir',
    'Terparkir',
    'Mau Diambil',
    'Sudah Keluar',
  ];

  List<String> get _mallOptions => [
        'Semua Lokasi Mall',
        ...Officer.officialMalls,
      ];

  @override
  void initState() {
    super.initState();
    if (widget.initialFilter != null) {
      _selectedFilter = widget.initialFilter!;
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final hasActiveTimer = widget.vehicles.any(
        (v) =>
            v.status == ValetVehicleStatus.terparkir &&
            v.parkingStartedAt != null,
      );
      if (hasActiveTimer) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant VehicleListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFilter != null &&
        widget.initialFilter != oldWidget.initialFilter) {
      setState(() {
        _selectedFilter = widget.initialFilter!;
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  List<ValetVehicle> get _mallScopedVehicles {
    if (_selectedMall == 'Semua Lokasi Mall') {
      return widget.vehicles;
    }
    return widget.vehicles
        .where(
          (v) => v.locationName.toLowerCase() == _selectedMall.toLowerCase(),
        )
        .toList();
  }

  List<ValetVehicle> get _filteredVehicles {
    return _mallScopedVehicles.where((v) {
      final matchesFilter = switch (_selectedFilter) {
        'Mau Diparkir' => v.status == ValetVehicleStatus.akanDatang,
        'Terparkir' => v.status == ValetVehicleStatus.terparkir,
        'Mau Diambil' => v.status == ValetVehicleStatus.mauDiambil,
        'Sudah Keluar' => v.status == ValetVehicleStatus.sudahDiambil,
        _ => true,
      };

      final q = _searchQuery.toLowerCase();
      final matchesSearch = q.isEmpty ||
          v.plateNumber.toLowerCase().contains(q) ||
          v.driverName.toLowerCase().contains(q) ||
          v.vehicleModel.toLowerCase().contains(q) ||
          v.slot.toLowerCase().contains(q) ||
          v.ticketNumber.toLowerCase().contains(q) ||
          v.locationName.toLowerCase().contains(q);

      return matchesFilter && matchesSearch;
    }).toList();
  }

  int get _countAkanDatang => _mallScopedVehicles
      .where((v) => v.status == ValetVehicleStatus.akanDatang)
      .length;
  int get _countTerparkir => _mallScopedVehicles
      .where((v) => v.status == ValetVehicleStatus.terparkir)
      .length;
  int get _countMauDiambil => _mallScopedVehicles
      .where((v) => v.status == ValetVehicleStatus.mauDiambil)
      .length;
  int get _countSudahDiambil => _mallScopedVehicles
      .where((v) => v.status == ValetVehicleStatus.sudahDiambil)
      .length;

  Future<void> _handleManualRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    await widget.onRefreshSupabase?.call();
    if (mounted) {
      setState(() => _isRefreshing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Data antrean kendaraan berhasil disinkronkan dari Supabase.',
            style: TextStyle(color: Colors.white, fontSize: 12.5),
          ),
          backgroundColor: Color(0xFF14241B),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showAddWalkInDialog() {
    final plateCtrl = TextEditingController();
    final driverCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final colorCtrl = TextEditingController(text: 'Putih');
    String selectedMall = widget.officer.location;
    if (!Officer.officialMalls.contains(selectedMall)) {
      selectedMall = Officer.officialMalls.first;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.goldBorder),
            ),
            title: const Text(
              'Input Kedatangan Drop-Off Baru',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDialogTextField(
                    label: 'Nomor Plat Kendaraan',
                    hint: 'contoh: B 2849 KJD',
                    controller: plateCtrl,
                    caps: true,
                  ),
                  const SizedBox(height: 12),
                  _buildDialogTextField(
                    label: 'Nama Pelanggan / Pengemudi',
                    hint: 'contoh: Hendra Wijaya',
                    controller: driverCtrl,
                  ),
                  const SizedBox(height: 12),
                  _buildDialogTextField(
                    label: 'Merek & Tipe Mobil',
                    hint: 'contoh: Toyota Fortuner',
                    controller: modelCtrl,
                  ),
                  const SizedBox(height: 12),
                  _buildDialogTextField(
                    label: 'Warna Kendaraan',
                    hint: 'contoh: Hitam Metalik',
                    controller: colorCtrl,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Lokasi Mall Drop-Off',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedMall,
                        isExpanded: true,
                        dropdownColor: AppColors.card,
                        items: Officer.officialMalls
                            .map(
                              (m) => DropdownMenuItem(
                                value: m,
                                child: Text(
                                  m,
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedMall = val);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Batal',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.goldPrimary,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  final plate = plateCtrl.text.trim().toUpperCase();
                  final driver = driverCtrl.text.trim();
                  final model = modelCtrl.text.trim();
                  final color = colorCtrl.text.trim();
                  if (plate.isEmpty || driver.isEmpty || model.isEmpty) {
                    return;
                  }

                  final now = DateTime.now();
                  final rand = (now.millisecondsSinceEpoch % 9000 + 1000);
                  final code =
                      'PV-${now.day.toString().padLeft(2, '0')}${now.month.toString().padLeft(2, '0')}${now.year.toString().substring(2)}-$rand';
                  final timeStr =
                      '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')} WIB';

                  final newVehicle = ValetVehicle(
                    id: code,
                    ticketNumber: code,
                    plateNumber: plate,
                    driverName: driver,
                    vehicleModel: '$model · $color',
                    color: color,
                    slot: 'Menunggu Slot',
                    status: ValetVehicleStatus.akanDatang,
                    entryTime: 'Hari ini · $timeStr',
                    paymentStatus: 'Valet Lunas',
                    locationName: selectedMall,
                    pickupLobby: 'Lobi Utama Valet',
                    officerName: widget.officer.name,
                    note:
                        'Diterima di lobi drop-off oleh ${widget.officer.name}. Menunggu penempatan slot.',
                  );

                  final notif = OfficerNotification.fromVehicleStatus(
                    vehicle: newVehicle,
                    status: ValetVehicleStatus.akanDatang,
                  );

                  Navigator.pop(ctx);
                  widget.onAddNewVehicle?.call(newVehicle, notif);
                },
                child: const Text(
                  'Simpan ke Antrean',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDialogTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool caps = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: controller,
          textCapitalization:
              caps ? TextCapitalization.characters : TextCapitalization.words,
          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: AppColors.textSubtle,
              fontSize: 12.5,
            ),
            filled: true,
            fillColor: AppColors.card,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 11,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.border),
            ),
          ),
        ),
      ],
    );
  }

  void _showAssignSlotDialog(ValetVehicle vehicle) {
    String selectedSlot = 'A-01';
    final slots = [
      'A-01',
      'A-02',
      'A-03',
      'A-04',
      'A-12',
      'A-15',
      'A-18',
      'B-01',
      'B-04',
      'B-08',
      'B-14',
      'C-02',
      'C-05',
      'C-08',
      'V-11',
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.goldBorder),
            ),
            title: Text(
              'Penempatan Slot: ${vehicle.plateNumber}',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tiket: ${vehicle.ticketNumber}\nPelanggan: ${vehicle.driverName}\nLokasi: ${vehicle.locationName}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Pilih Nomor Slot Parkir Basement:',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedSlot,
                      isExpanded: true,
                      dropdownColor: AppColors.card,
                      items: slots.map((s) {
                        return DropdownMenuItem(
                          value: s,
                          child: Text(
                            'B1 • Zona Valet $s',
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedSlot = val);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Batal',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.goldPrimary,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  final updated = vehicle.copyWith(
                    slot: selectedSlot,
                    status: ValetVehicleStatus.terparkir,
                    statusText: 'Terparkir aman',
                    officerName: widget.officer.name,
                    keyLocker: 'Loker $selectedSlot',
                    parkingStartedAt: vehicle.parkingStartedAt ?? DateTime.now(),
                    note:
                        'Terparkir aman di Slot $selectedSlot (${vehicle.locationName}) oleh Petugas ${widget.officer.name}.',
                  );
                  final notif = OfficerNotification.fromVehicleStatus(
                    vehicle: updated,
                    status: ValetVehicleStatus.terparkir,
                  );
                  widget.onUpdateVehicle?.call(updated, notif);
                },
                child: const Text(
                  'Simpan & Terparkir',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Dialog Konfirmasi Serah Terima Mobil ke Pelanggan (Tanpa Scan Barcode)
  void _showHandoverConfirmationDialog(ValetVehicle vehicle) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.goldBorder),
        ),
        title: const Text(
          'Verifikasi Pengantaran & Serah Terima',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vehicle.plateNumber,
                    style: const TextStyle(
                      color: AppColors.goldPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${vehicle.vehicleModel} · ${vehicle.driverName}',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(color: AppColors.divider, height: 1),
                  const SizedBox(height: 8),
                  _buildMiniMeta('Kode Tiket User', vehicle.ticketNumber),
                  const SizedBox(height: 4),
                  _buildMiniMeta('Titik Lobi Jemput', vehicle.pickupLobby),
                  const SizedBox(height: 4),
                  _buildMiniMeta('Lokasi Mall', vehicle.locationName),
                  const SizedBox(height: 4),
                  _buildMiniMeta('Status Tagihan', vehicle.paymentStatus),
                ],
              ),
            ),
            if (vehicle.overtimeFee() > 0) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B1215),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF5C1E24)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Akumulasi Parkir (${vehicle.overtimeHours()} jam)',
                          style: const TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          ValetVehicle.formatRupiah(vehicle.overtimeFee()),
                          style: const TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'User tidak extend (Rp 15.000/jam) · Tarif parkir Rp 20.000/jam',
                      style: TextStyle(
                        color: Color(0xFFFCA5A5),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Cocokkan kode tiket di layar aplikasi pelanggan dengan data di atas, lalu serahkan kunci kendaraan secara langsung tanpa perlu scan barcode.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Batal',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successGreen,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              final now = DateTime.now();
              final timeStr =
                  '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')} WIB';
              final updated = vehicle.copyWith(
                status: ValetVehicleStatus.sudahDiambil,
                statusText: 'Selesai',
                exitTime: timeStr,
                officerName: widget.officer.name,
                keyLocker: 'Kunci Diserahkan',
                note:
                    'Mobil telah diantar ke ${vehicle.pickupLobby} dan kunci diserahkan oleh ${widget.officer.name}.',
              );
              final notif = OfficerNotification.fromVehicleStatus(
                vehicle: updated,
                status: ValetVehicleStatus.sudahDiambil,
              );
              widget.onUpdateVehicle?.call(updated, notif);
            },
            child: const Text(
              'Konfirmasi Mobil Diserahkan',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniMeta(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  void _showVehicleDetailSheet(ValetVehicle vehicle) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Text(
                          vehicle.plateNumber,
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              vehicle.vehicleModel,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Tiket: ${vehicle.ticketNumber}',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildStatusChip(vehicle.status),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: AppColors.divider),
                  const SizedBox(height: 10),
                  _buildDetailRow('Nomor Tiket Digital', vehicle.ticketNumber),
                  _buildDetailRow('Pelanggan / Pemilik', vehicle.driverName),
                  _buildDetailRow('Nomor Kontak', vehicle.phoneNumber),
                  _buildDetailRow('Lokasi Gedung Mall', vehicle.locationName),
                  _buildDetailRow('Titik Lobi Valet', vehicle.pickupLobby),
                  _buildDetailRow('Slot Parkir', vehicle.slot),
                  _buildDetailRow('Posisi Loker Kunci', vehicle.keyLocker),
                  _buildDetailRow('Warna Kendaraan', vehicle.color),
                  _buildDetailRow('Kondisi Cek Fisik', vehicle.bodyCondition),
                  _buildDetailRow('Waktu Masuk', vehicle.entryTime),
                  if (vehicle.exitTime != null)
                    _buildDetailRow('Waktu Selesai', vehicle.exitTime!),
                  if (vehicle.status == ValetVehicleStatus.terparkir &&
                      vehicle.parkingStartedAt != null) ...[
                    const SizedBox(height: 8),
                    StreamBuilder<int>(
                      stream: Stream.periodic(
                        const Duration(seconds: 1),
                        (i) => i,
                      ),
                      builder: (context, _) =>
                          _buildParkingTimerBanner(vehicle),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildDetailRow('Status Pembayaran', vehicle.paymentStatus),
                  _buildDetailRow(
                    'Tarif Extend',
                    '${ValetVehicle.formatRupiah(ValetVehicle.extendHourlyRate)} / jam',
                  ),
                  _buildDetailRow(
                    'Tarif Parkir (Lewat Batas)',
                    '${ValetVehicle.formatRupiah(ValetVehicle.overtimeHourlyRate)} / jam',
                  ),
                  if (vehicle.overtimeFee() > 0)
                    _buildDetailRow(
                      'Akumulasi Biaya (${vehicle.overtimeHours()} jam)',
                      ValetVehicle.formatRupiah(vehicle.overtimeFee()),
                    ),
                  _buildDetailRow(
                    'Petugas Penanggung Jawab',
                    vehicle.officerName,
                  ),
                  if (vehicle.note.isNotEmpty)
                    _buildDetailRow('Catatan Operasional', vehicle.note),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      if (vehicle.status == ValetVehicleStatus.akanDatang) ...[
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.goldPrimary,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showAssignSlotDialog(vehicle);
                            },
                            child: const Text(
                              'Tetapkan Slot Parkir',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ] else if (vehicle.status ==
                          ValetVehicleStatus.terparkir) ...[
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: vehicle.isExpired()
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFFEF4444),
                            side: BorderSide(
                              color: vehicle.isExpired()
                                  ? const Color(0xFF664714)
                                  : const Color(0xFF5C1E24),
                            ),
                            backgroundColor: vehicle.isExpired()
                                ? const Color(0xFF2B200E)
                                : const Color(0xFF2B1215),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 13,
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            if (vehicle.isExpired()) {
                              _resetParkingTimer(vehicle);
                            } else {
                              _simulateParkingExpired(vehicle);
                            }
                          },
                          icon: Icon(
                            vehicle.isExpired()
                                ? Icons.restart_alt_rounded
                                : Icons.timer_off_outlined,
                            size: 16,
                          ),
                          label: Text(
                            vehicle.isExpired()
                                ? 'Reset Timer'
                                : 'Simulasi Habis',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF38BDF8),
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              final updated = vehicle.copyWith(
                                status: ValetVehicleStatus.mauDiambil,
                                statusText: 'Siap di lobi',
                                officerName: widget.officer.name,
                                note:
                                    'Mobil sedang diantar petugas ke ${vehicle.pickupLobby}.',
                              );
                              final notif =
                                  OfficerNotification.fromVehicleStatus(
                                vehicle: updated,
                                status: ValetVehicleStatus.mauDiambil,
                              );
                              widget.onUpdateVehicle?.call(updated, notif);
                            },
                            child: const Text(
                              'Antar Mobil ke Lobi Jemput',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ] else if (vehicle.status ==
                          ValetVehicleStatus.mauDiambil) ...[
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.successGreen,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showHandoverConfirmationDialog(vehicle);
                            },
                            child: const Text(
                              'Konfirmasi Serah Terima Kunci',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.card,
                          foregroundColor: AppColors.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 13,
                            horizontal: 18,
                          ),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Tutup'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(ValetVehicleStatus status) {
    Color bg;
    Color fg;
    Color border;

    switch (status) {
      case ValetVehicleStatus.akanDatang:
        bg = const Color(0xFF2B2112);
        fg = AppColors.goldPrimary;
        border = AppColors.goldBorder;
        break;
      case ValetVehicleStatus.terparkir:
        bg = AppColors.successGreenDark;
        fg = AppColors.successGreen;
        border = AppColors.successGreenBorder;
        break;
      case ValetVehicleStatus.mauDiambil:
        bg = const Color(0xFF0C2938);
        fg = const Color(0xFF38BDF8);
        border = const Color(0xFF164E63);
        break;
      case ValetVehicleStatus.sudahDiambil:
        bg = const Color(0xFF1E2128);
        fg = AppColors.textSecondary;
        border = AppColors.border;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: fg,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status.shortLabel.toUpperCase(),
            style: TextStyle(
              color: fg,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredVehicles;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ParveHeader(
            officer: widget.officer,
            unreadNotifications: widget.unreadNotifications > 0
                ? widget.unreadNotifications
                : (_countMauDiambil + _countAkanDatang),
            onNotificationTap: widget.onOpenNotifications,
            onSwitchOfficer: widget.onSwitchOfficer,
          ),
          const SizedBox(height: 16),

          // Title & Action Buttons Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Antrean & Kendaraan Valet',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 19.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Sinkron real-time dengan pesanan aplikasi pelanggan & admin',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _handleManualRefresh,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sync_rounded,
                        color: AppColors.goldPrimary,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isRefreshing ? 'Sync...' : 'Sync',
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: _showAddWalkInDialog,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldDarkBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.goldBorder),
                  ),
                  child: const Text(
                    '+ Drop-Off',
                    style: TextStyle(
                      color: AppColors.goldPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Architectural 4-Column KPI Grid (Zero Emojis, Clean Typography)
          Row(
            children: [
              Expanded(
                child: _buildKpiMetricBox(
                  label: 'DROP-OFF',
                  count: _countAkanDatang,
                  color: AppColors.goldPrimary,
                  isActive: _selectedFilter == 'Mau Diparkir',
                  onTap: () => setState(() => _selectedFilter = 'Mau Diparkir'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildKpiMetricBox(
                  label: 'TERPARKIR',
                  count: _countTerparkir,
                  color: AppColors.successGreen,
                  isActive: _selectedFilter == 'Terparkir',
                  onTap: () => setState(() => _selectedFilter = 'Terparkir'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildKpiMetricBox(
                  label: 'JEMPUT LOBI',
                  count: _countMauDiambil,
                  color: const Color(0xFF38BDF8),
                  isActive: _selectedFilter == 'Mau Diambil',
                  onTap: () => setState(() => _selectedFilter = 'Mau Diambil'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildKpiMetricBox(
                  label: 'SELESAI',
                  count: _countSudahDiambil,
                  color: AppColors.textSecondary,
                  isActive: _selectedFilter == 'Sudah Keluar',
                  onTap: () => setState(() => _selectedFilter = 'Sudah Keluar'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Filter Lokasi Mall & Search Bar
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedMall,
                    dropdownColor: AppColors.card,
                    icon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.goldPrimary,
                      size: 18,
                    ),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    items: _mallOptions.map((mall) {
                      return DropdownMenuItem(
                        value: mall,
                        child: Text(
                          mall == 'Semua Lokasi Mall' ? 'Semua Mall (5)' : mall,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedMall = val);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12.5,
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Cari plat, tiket PV, nama, slot...',
                      hintStyle: const TextStyle(
                        color: AppColors.textSubtle,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: AppColors.card,
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.goldPrimary,
                        size: 17,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 0,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                          color: AppColors.goldPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Filter Segmented Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((filter) {
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    onTap: () => setState(() => _selectedFilter = filter),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.goldPrimary
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppColors.goldPrimary
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        filter,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.black
                              : AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight:
                              isSelected ? FontWeight.w800 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          if (filtered.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.cardSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Text(
                    'Tidak Ada Kendaraan pada Kategori Ini',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Ubah filter lokasi mall atau tekan tombol Sync untuk menarik tiket terbaru dari Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.goldPrimary,
                      side: const BorderSide(color: AppColors.goldBorder),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _selectedFilter = 'Semua';
                        _selectedMall = 'Semua Lokasi Mall';
                        _searchQuery = '';
                      });
                    },
                    child: const Text('Tampilkan Semua Antrean'),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final v = filtered[index];
                return _buildVehicleCard(v);
              },
            ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildKpiMetricBox({
    required String label,
    required int count,
    required Color color,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? color.withValues(alpha: 0.12) : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? color : AppColors.border,
            width: isActive ? 1.3 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isActive ? color : AppColors.textMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$count',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _simulateParkingExpired(ValetVehicle vehicle) {
    final expiredStart = DateTime.now().subtract(
      Duration(minutes: vehicle.parkingDurationMinutes, seconds: 5),
    );
    final updated = vehicle.copyWith(
      parkingStartedAt: expiredStart,
    );
    widget.onUpdateVehicle?.call(updated, null);
    if (mounted) {
      _showExpiredSimulationDialog(updated);
    }
  }

  void _resetParkingTimer(ValetVehicle vehicle) {
    final updated = vehicle.copyWith(
      parkingStartedAt: DateTime.now(),
    );
    widget.onUpdateVehicle?.call(updated, null);
  }

  void _deliverToLobby(ValetVehicle vehicle) {
    final updated = vehicle.copyWith(
      status: ValetVehicleStatus.mauDiambil,
      statusText: 'Siap di lobi',
      officerName: widget.officer.name,
      note: 'Mobil sedang diantar petugas ke ${vehicle.pickupLobby}.',
    );
    final notif = OfficerNotification.fromVehicleStatus(
      vehicle: updated,
      status: ValetVehicleStatus.mauDiambil,
    );
    widget.onUpdateVehicle?.call(updated, notif);
  }

  void _showExpiredSimulationDialog(ValetVehicle vehicle) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF5C1E24)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF2B1215),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF5C1E24)),
              ),
              child: const Icon(
                Icons.timer_off_outlined,
                color: Color(0xFFEF4444),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Waktu Parkir Habis',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Simulasi waktu parkir habis aktif untuk ${vehicle.plateNumber} (Slot ${vehicle.slot}).',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF2B1215),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF5C1E24)),
              ),
              child: Text(
                'Karena waktu habis dan user tidak extend (${ValetVehicle.formatRupiah(ValetVehicle.extendHourlyRate)}/jam), kendaraan masuk ke akumulasi biaya parkir ${ValetVehicle.formatRupiah(ValetVehicle.overtimeHourlyRate)}/jam. Akumulasi saat ini: ${ValetVehicle.formatRupiah(vehicle.overtimeFee())} (${vehicle.overtimeHours()} jam).',
                style: const TextStyle(
                  color: Color(0xFFFCA5A5),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _resetParkingTimer(vehicle);
            },
            child: const Text(
              'Reset Timer',
              style: TextStyle(
                color: Color(0xFFF59E0B),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Tutup',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF38BDF8),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _deliverToLobby(vehicle);
            },
            child: const Text(
              'Antar ke Lobi',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParkingTimerBanner(ValetVehicle vehicle) {
    final remaining = vehicle.remainingDuration() ?? Duration.zero;
    final isExpired = remaining <= Duration.zero;
    final isExpiringSoon = !isExpired &&
        remaining <=
            const Duration(minutes: ValetVehicle.expiringWarningMinutes);

    final Color accentColor;
    final Color bgColor;
    final Color borderColor;
    final String label;
    final IconData icon;

    if (isExpired) {
      accentColor = const Color(0xFFEF4444);
      bgColor = const Color(0xFF2B1215);
      borderColor = const Color(0xFF5C1E24);
      label = 'WAKTU PARKIR HABIS';
      icon = Icons.timer_off_outlined;
    } else if (isExpiringSoon) {
      accentColor = const Color(0xFFF59E0B);
      bgColor = const Color(0xFF2B200E);
      borderColor = const Color(0xFF664714);
      label = 'WAKTU MAU HABIS';
      icon = Icons.warning_amber_rounded;
    } else {
      accentColor = AppColors.successGreen;
      bgColor = AppColors.successGreenDark;
      borderColor = AppColors.successGreenBorder;
      label = 'SISA WAKTU PARKIR';
      icon = Icons.timer_outlined;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accentColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              Text(
                ValetVehicle.formatCountdown(remaining),
                style: TextStyle(
                  color: accentColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          if (isExpired) ...[
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.only(top: 5),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: borderColor, width: 0.8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Akumulasi Parkir (${vehicle.overtimeHours()} jam · ${ValetVehicle.formatRupiah(ValetVehicle.overtimeHourlyRate)}/jam)',
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '+${ValetVehicle.formatRupiah(vehicle.overtimeFee())}',
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVehicleCard(ValetVehicle vehicle) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _showVehicleDetailSheet(vehicle),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: vehicle.status == ValetVehicleStatus.mauDiambil
                  ? const Color(0xFF164E63)
                  : AppColors.border,
              width: 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Plate, Ticket Code & Status Pill
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF111318),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: Text(
                          vehicle.plateNumber,
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        vehicle.ticketNumber,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  _buildStatusChip(vehicle.status),
                ],
              ),
              const SizedBox(height: 10),

              // Row 2: Driver, Vehicle Model, Location & Slot Box
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vehicle.driverName,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${vehicle.vehicleModel} · ${vehicle.locationName}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Titik Lobi: ${vehicle.pickupLobby}',
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'SLOT',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          vehicle.slot,
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (vehicle.status == ValetVehicleStatus.terparkir &&
                  vehicle.parkingStartedAt != null) ...[
                const SizedBox(height: 10),
                _buildParkingTimerBanner(vehicle),
              ],
              const SizedBox(height: 10),
              const Divider(color: AppColors.divider, height: 1),
              const SizedBox(height: 9),

              // Row 3: Timestamp & Operational Action
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Masuk: ${vehicle.entryTime} · ${vehicle.paymentStatus}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (vehicle.status == ValetVehicleStatus.akanDatang)
                    InkWell(
                      onTap: () => _showAssignSlotDialog(vehicle),
                      borderRadius: BorderRadius.circular(7),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldDarkBg,
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: AppColors.goldBorder),
                        ),
                        child: const Text(
                          'Tetapkan Slot',
                          style: TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else if (vehicle.status == ValetVehicleStatus.terparkir)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => vehicle.isExpired()
                              ? _resetParkingTimer(vehicle)
                              : _simulateParkingExpired(vehicle),
                          borderRadius: BorderRadius.circular(7),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: vehicle.isExpired()
                                  ? const Color(0xFF2B200E)
                                  : const Color(0xFF2B1215),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: vehicle.isExpired()
                                    ? const Color(0xFF664714)
                                    : const Color(0xFF5C1E24),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  vehicle.isExpired()
                                      ? Icons.restart_alt_rounded
                                      : Icons.timer_off_outlined,
                                  size: 12,
                                  color: vehicle.isExpired()
                                      ? const Color(0xFFF59E0B)
                                      : const Color(0xFFEF4444),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  vehicle.isExpired()
                                      ? 'Reset Timer'
                                      : 'Simulasi Habis',
                                  style: TextStyle(
                                    color: vehicle.isExpired()
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFFEF4444),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _deliverToLobby(vehicle),
                          borderRadius: BorderRadius.circular(7),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Text(
                              'Antar ke Lobi',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (vehicle.status == ValetVehicleStatus.mauDiambil)
                    InkWell(
                      onTap: () => _showHandoverConfirmationDialog(vehicle),
                      borderRadius: BorderRadius.circular(7),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C2938),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: const Color(0xFF164E63)),
                        ),
                        child: const Text(
                          'Konfirmasi Serah Terima',
                          style: TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else
                    const Text(
                      'Detail Tiket >',
                      style: TextStyle(
                        color: AppColors.goldMutedText,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
