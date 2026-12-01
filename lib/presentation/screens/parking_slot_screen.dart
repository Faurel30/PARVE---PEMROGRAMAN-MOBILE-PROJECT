import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/models/ticket_data.dart';
import '../../core/models/parking_slot.dart';
import '../widgets/parve_header.dart';

class ParkingSlotScreen extends StatefulWidget {
  final Officer officer;
  final List<ValetVehicle> vehicles;
  final VoidCallback onOpenNotifications;
  final VoidCallback onSwitchOfficer;

  const ParkingSlotScreen({
    super.key,
    required this.officer,
    this.vehicles = const [],
    required this.onOpenNotifications,
    required this.onSwitchOfficer,
  });

  @override
  State<ParkingSlotScreen> createState() => _ParkingSlotScreenState();
}

class _ParkingSlotScreenState extends State<ParkingSlotScreen> {
  String _selectedMall = 'Semua Lokasi Mall';
  String _selectedFloor = 'Semua Lantai';
  String _searchQuery = '';

  final TextEditingController _searchController = TextEditingController();

  List<String> get _mallOptions => [
        'Semua Lokasi Mall',
        ...Officer.officialMalls,
      ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ParkingSlot> get _syncedSlots {
    final source = widget.vehicles.isNotEmpty
        ? widget.vehicles
        : ValetVehicle.generateSampleVehicles();
    return ParkingSlot.buildSyncedSlots(
      source,
      mallFilter: _selectedMall,
    );
  }

  List<ParkingSlot> get _filteredSlots {
    return _syncedSlots.where((slot) {
      final matchesFloor = _selectedFloor == 'Semua Lantai' ||
          slot.floor.contains(_selectedFloor);

      final matchesSearch = _searchQuery.isEmpty ||
          slot.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (slot.currentPlate != null &&
              slot.currentPlate!
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase())) ||
          (slot.driverName != null &&
              slot.driverName!
                  .toLowerCase()
                  .contains(_searchQuery.toLowerCase()));

      return matchesFloor && matchesSearch;
    }).toList();
  }

  int get _totalAvailable =>
      _syncedSlots.where((s) => s.status == SlotStatus.available).length;
  int get _totalOccupied =>
      _syncedSlots.where((s) => s.status == SlotStatus.occupied).length;
  int get _totalReserved =>
      _syncedSlots.where((s) => s.status == SlotStatus.reserved).length;

  void _showSlotDetail(ParkingSlot slot) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.background,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: Color(0xFF16181F),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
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
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF231D12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.goldBorder,
                            width: 1,
                          ),
                        ),
                        child: Text(
                          slot.id,
                          style: const TextStyle(
                            color: AppColors.goldPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            slot.floor,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${slot.zone} · ${slot.mallName}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  _buildStatusBadge(slot.status),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.divider, height: 1),
              const SizedBox(height: 16),
              if (slot.status == SlotStatus.available) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.successGreenDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.successGreenBorder,
                      width: 1,
                    ),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Slot Kosong & Siap Digunakan',
                        style: TextStyle(
                          color: AppColors.successGreen,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Petugas dapat menempatkan kendaraan yang baru tiba di lobi drop-off ke nomor slot ini.',
                        style: TextStyle(
                          color: AppColors.successGreenMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border, width: 1),
                  ),
                  child: Column(
                    children: [
                      if (slot.ticketNumber != null) ...[
                        _buildInfoRow('Kode Tiket', slot.ticketNumber!),
                        const SizedBox(height: 10),
                      ],
                      _buildInfoRow('Plat Nomor', slot.currentPlate ?? '-'),
                      const SizedBox(height: 10),
                      _buildInfoRow(
                        'Model Kendaraan',
                        slot.currentVehicleModel ?? '-',
                      ),
                      const SizedBox(height: 10),
                      _buildInfoRow('Nama Pelanggan', slot.driverName ?? '-'),
                      const SizedBox(height: 10),
                      _buildInfoRow('Lokasi Mall', slot.mallName),
                      const SizedBox(height: 10),
                      _buildInfoRow('Waktu Masuk', slot.entryTime ?? '-'),
                      const SizedBox(height: 10),
                      _buildInfoRow('Status Operasional', slot.duration ?? '-'),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text(
                    'Tutup Detail Slot',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredSlots;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ParveHeader(
            officer: widget.officer,
            unreadNotifications: 1,
            onNotificationTap: widget.onOpenNotifications,
            onSwitchOfficer: widget.onSwitchOfficer,
          ),
          const SizedBox(height: 16),
          const Text(
            'Denah & Kapasitas Slot Valet',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 19.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Kapasitas standar 15 slot valet per mall yang tersinkronisasi dengan tiket aktif Supabase.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),

          // Summary Cards (Zero Emojis)
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  title: 'SLOT KOSONG',
                  count: '$_totalAvailable',
                  color: AppColors.successGreen,
                  bgColor: AppColors.successGreenDark,
                  borderColor: AppColors.successGreenBorder,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSummaryCard(
                  title: 'SLOT TERISI',
                  count: '$_totalOccupied',
                  color: const Color(0xFFFF5252),
                  bgColor: const Color(0xFF281416),
                  borderColor: const Color(0xFF4D2225),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSummaryCard(
                  title: 'ANTREAN DROP',
                  count: '$_totalReserved',
                  color: AppColors.goldPrimary,
                  bgColor: AppColors.goldDarkBg,
                  borderColor: AppColors.goldBorder,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Mall Filter & Search Row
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
                          mall == 'Semua Lokasi Mall' ? 'Semua Mall' : mall,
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
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppColors.card,
                      hintText: 'Cari kode slot, plat, atau pelanggan...',
                      hintStyle: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.goldPrimary,
                        size: 17,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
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
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Floor Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip(
                  label: 'Semua Lantai',
                  isSelected: _selectedFloor == 'Semua Lantai',
                  onTap: () => setState(() => _selectedFloor = 'Semua Lantai'),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  label: 'Basement 1 (B1)',
                  isSelected: _selectedFloor == 'Basement 1 (B1)',
                  onTap: () =>
                      setState(() => _selectedFloor = 'Basement 1 (B1)'),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  label: 'Basement 2 (B2)',
                  isSelected: _selectedFloor == 'Basement 2 (B2)',
                  onTap: () =>
                      setState(() => _selectedFloor = 'Basement 2 (B2)'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.45,
            ),
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              return _buildSlotCard(filtered[index]);
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required String title,
    required String count,
    required Color color,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            count,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.goldPrimary : AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.goldPrimary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.black : AppColors.textSecondary,
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildSlotCard(ParkingSlot slot) {
    Color statusColor;
    Color statusBg;
    String statusText;

    switch (slot.status) {
      case SlotStatus.available:
        statusColor = AppColors.successGreen;
        statusBg = AppColors.successGreenDark;
        statusText = 'KOSONG';
        break;
      case SlotStatus.occupied:
        statusColor = const Color(0xFFFF5252);
        statusBg = const Color(0xFF281416);
        statusText = 'TERISI';
        break;
      case SlotStatus.reserved:
        statusColor = AppColors.goldPrimary;
        statusBg = AppColors.goldDarkBg;
        statusText = 'ANTREAN';
        break;
    }

    return InkWell(
      onTap: () => _showSlotDetail(slot),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: slot.status == SlotStatus.occupied
                ? const Color(0xFF4D2225)
                : AppColors.border,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  slot.id,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.45),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            if (slot.status == SlotStatus.available)
              const Text(
                'Tersedia untuk Drop-Off',
                style: TextStyle(
                  color: AppColors.successGreenMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slot.currentPlate ?? '-',
                    style: const TextStyle(
                      color: AppColors.goldPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${slot.driverName ?? '-'} · ${slot.mallName}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 10.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            Text(
              '${slot.floor} · ${slot.zone}',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(SlotStatus status) {
    Color color;
    Color bg;
    String label;

    switch (status) {
      case SlotStatus.available:
        color = AppColors.successGreen;
        bg = AppColors.successGreenDark;
        label = 'TERSEDIA';
        break;
      case SlotStatus.occupied:
        color = const Color(0xFFFF5252);
        bg = const Color(0xFF281416);
        label = 'TERISI';
        break;
      case SlotStatus.reserved:
        color = AppColors.goldPrimary;
        bg = AppColors.goldDarkBg;
        label = 'ANTREAN';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
