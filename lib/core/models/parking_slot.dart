import 'ticket_data.dart';

enum SlotStatus {
  available, // Tersedia (Hijau)
  occupied, // Terisi (Merah/Gelap)
  reserved, // Dibooking / Menunggu (Emas)
}

enum VehicleType {
  car,
  motorcycle,
  vip,
}

class ParkingSlot {
  final String id;
  final String floor;
  final String zone;
  final String mallName;
  final SlotStatus status;
  final VehicleType vehicleType;
  final String? currentPlate;
  final String? currentVehicleModel;
  final String? entryTime;
  final String? driverName;
  final String? duration;
  final String? ticketNumber;

  const ParkingSlot({
    required this.id,
    required this.floor,
    required this.zone,
    this.mallName = 'Summarecon Mall Bekasi',
    required this.status,
    this.vehicleType = VehicleType.car,
    this.currentPlate,
    this.currentVehicleModel,
    this.entryTime,
    this.driverName,
    this.duration,
    this.ticketNumber,
  });

  /// Menggabungkan daftar slot fisik dengan data kendaraan aktif dari Supabase
  static List<ParkingSlot> buildSyncedSlots(
    List<ValetVehicle> activeVehicles, {
    String? mallFilter,
  }) {
    final baseSlots = <ParkingSlot>[
      const ParkingSlot(
        id: 'A-01',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-02',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-03',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-04',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-12',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-15',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'A-18',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet A',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'B-01',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet B',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'B-04',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet B',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'B-08',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet B',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'B-14',
        floor: 'Basement 1 (B1)',
        zone: 'Zona Valet B',
        status: SlotStatus.available,
        vehicleType: VehicleType.car,
      ),
      const ParkingSlot(
        id: 'C-02',
        floor: 'Basement 2 (B2)',
        zone: 'Zona VIP & EV',
        status: SlotStatus.available,
        vehicleType: VehicleType.vip,
      ),
      const ParkingSlot(
        id: 'C-05',
        floor: 'Basement 2 (B2)',
        zone: 'Zona VIP & EV',
        status: SlotStatus.available,
        vehicleType: VehicleType.vip,
      ),
      const ParkingSlot(
        id: 'C-08',
        floor: 'Basement 2 (B2)',
        zone: 'Zona VIP & EV',
        status: SlotStatus.available,
        vehicleType: VehicleType.vip,
      ),
      const ParkingSlot(
        id: 'V-11',
        floor: 'Basement 2 (B2)',
        zone: 'Zona Premier',
        status: SlotStatus.available,
        vehicleType: VehicleType.vip,
      ),
    ];

    final filteredVehicles = activeVehicles.where((v) {
      if (v.status == ValetVehicleStatus.sudahDiambil) return false;
      if (mallFilter != null &&
          mallFilter != 'Semua Lokasi Mall' &&
          v.locationName.toLowerCase() != mallFilter.toLowerCase()) {
        return false;
      }
      return true;
    }).toList();

    final usedSlotIds = <String, ValetVehicle>{};
    for (final v in filteredVehicles) {
      final cleanSlot = v.slot
          .replaceAll('00', '0')
          .replaceAll('(EV)', '')
          .trim()
          .toUpperCase();
      if (cleanSlot.isNotEmpty && !cleanSlot.contains('MENUNGGU')) {
        usedSlotIds[cleanSlot] = v;
      }
    }

    final result = <ParkingSlot>[];
    for (final base in baseSlots) {
      final matched = usedSlotIds.remove(base.id.toUpperCase());
      if (matched != null) {
        result.add(
          ParkingSlot(
            id: base.id,
            floor: base.floor,
            zone: base.zone,
            mallName: matched.locationName,
            status: matched.status == ValetVehicleStatus.akanDatang
                ? SlotStatus.reserved
                : SlotStatus.occupied,
            vehicleType: base.vehicleType,
            currentPlate: matched.plateNumber,
            currentVehicleModel: matched.vehicleModel,
            entryTime: matched.entryTime,
            driverName: matched.driverName,
            duration: matched.statusText,
            ticketNumber: matched.ticketNumber,
          ),
        );
      } else {
        result.add(base);
      }
    }

    // Jika ada tiket dengan nomor slot khusus di luar daftar base, tambahkan otomatis
    for (final entry in usedSlotIds.entries) {
      final v = entry.value;
      result.insert(
        0,
        ParkingSlot(
          id: entry.key,
          floor: 'Basement 1 (B1)',
          zone: 'Zona Valet Utama',
          mallName: v.locationName,
          status: v.status == ValetVehicleStatus.akanDatang
              ? SlotStatus.reserved
              : SlotStatus.occupied,
          vehicleType: VehicleType.car,
          currentPlate: v.plateNumber,
          currentVehicleModel: v.vehicleModel,
          entryTime: v.entryTime,
          driverName: v.driverName,
          duration: v.statusText,
          ticketNumber: v.ticketNumber,
        ),
      );
    }

    return result;
  }

  static List<ParkingSlot> generateSampleSlots() {
    return buildSyncedSlots(ValetVehicle.generateSampleVehicles());
  }
}
