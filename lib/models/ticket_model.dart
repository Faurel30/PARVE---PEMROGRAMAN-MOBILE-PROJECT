import 'dart:typed_data';
import '../widgets/vehicle_illustration.dart';

class VehicleJourneyStep {
  final String title;
  final String subtitle;
  final String time;

  const VehicleJourneyStep({
    required this.title,
    required this.subtitle,
    required this.time,
  });
}

class ParkingTicket {
  static const int defaultHourlyRate = 5000;
  static const int defaultExtendHourlyRate = 15000;
  static const int defaultOvertimeHourlyRate = 20000;
  static const int defaultValetFee = 35000;
  static const int warningThresholdSeconds = 30 * 60; // 30 menit

  final String ticketCode;
  final String userName;
  final String fullDate;
  final String locationName;
  final String pickupLobby;
  final String statusText;
  final String vehicleName;
  final String plateNumber;
  final String vehicleSpecs;
  final VehicleSize vehicleSize;
  final Uint8List? vehiclePhotoBytes;
  final String entryTime;
  final String shortEntryTime;
  final String startHour;
  final String pickupTime;
  final int parkingHours;
  final int bookedHours;
  final int extendedHours;
  final int hourlyRate;
  final int extendHourlyRate;
  final int overtimeHourlyRate;
  final int valetFeeAmount;
  final int walletBalance;
  final String parkingArea;
  final String shortSlot;
  final String currentDuration;
  final String lastUpdated;
  final String valetOfficerName;
  final String valetPaymentMethod;
  final List<VehicleJourneyStep> journeySteps;
  final bool isActive;
  final bool isPickupRequested;
  final bool isOfficerCompleted;
  final DateTime? parkingStartedAt;
  final int? frozenElapsedSeconds;

  const ParkingTicket({
    required this.ticketCode,
    this.userName = 'Dimas',
    this.fullDate = '8 Oktober 2026',
    required this.locationName,
    this.pickupLobby = 'Lobi utama • Pintu selatan',
    required this.statusText,
    required this.vehicleName,
    required this.plateNumber,
    required this.vehicleSpecs,
    this.vehicleSize = VehicleSize.large,
    this.vehiclePhotoBytes,
    required this.entryTime,
    this.shortEntryTime = '8 Okt • 13.00',
    this.startHour = '13.00',
    this.pickupTime = '14.55 WIB',
    this.parkingHours = 2,
    this.bookedHours = 2,
    this.extendedHours = 0,
    this.hourlyRate = defaultHourlyRate,
    this.extendHourlyRate = defaultExtendHourlyRate,
    this.overtimeHourlyRate = defaultOvertimeHourlyRate,
    this.valetFeeAmount = defaultValetFee,
    this.walletBalance = 205000,
    required this.parkingArea,
    required this.shortSlot,
    required this.currentDuration,
    required this.lastUpdated,
    required this.valetOfficerName,
    this.valetPaymentMethod = 'QRIS (Midtrans Sandbox)',
    required this.journeySteps,
    this.isActive = true,
    this.isPickupRequested = false,
    this.isOfficerCompleted = false,
    this.parkingStartedAt,
    this.frozenElapsedSeconds,
  });

  /// True jika tiket sudah dibayar namun kendaraan belum diparkirkan oleh petugas
  /// (masuk antrean "Mau Diparkir" di aplikasi petugas, timer belum berjalan)
  bool get isWaitingForParking {
    if (!isActive || isPickupRequested) return false;
    final s = statusText.toLowerCase();
    final a = parkingArea.toLowerCase();
    return s.contains('menunggu') ||
        s.contains('drop') ||
        s.contains('antrean') ||
        a.contains('menunggu');
  }

  /// Total detik parkir yang sudah berjalan secara real-time (atau terkunci saat diambil)
  /// Bernilai 0 selama mobil masih menunggu diparkirkan oleh petugas.
  int get liveElapsedSeconds {
    if (isWaitingForParking) return 0;
    if (frozenElapsedSeconds != null) {
      return frozenElapsedSeconds!;
    }
    if (parkingStartedAt != null) {
      final diff = DateTime.now().difference(parkingStartedAt!).inSeconds;
      return diff < 0 ? 0 : diff;
    }
    return isActive ? 0 : parkingHours * 3600;
  }

  /// Total kuota detik parkir yang sudah dibayar di awal + extend
  int get totalAllowedSeconds => (bookedHours < 1 ? 1 : bookedHours) * 3600;

  /// Sisa detik waktu parkir (countdown menuju 0)
  int get remainingSeconds {
    final rem = totalAllowedSeconds - liveElapsedSeconds;
    return rem > 0 ? rem : 0;
  }

  /// Detik kelebihan waktu (overtime) jika user tidak extend dan melewati batas waktu
  int get overtimeSeconds {
    final over = liveElapsedSeconds - totalAllowedSeconds;
    return over > 0 ? over : 0;
  }

  /// True jika waktu parkir prabayar sudah habis dan masuk ke biaya akumulasi
  bool get isOvertime => overtimeSeconds > 0;

  /// True jika sisa waktu parkir <= 30 menit dan belum overtime (hanya setelah mobil terparkir)
  bool get isExpiringSoon =>
      isActive &&
      !isWaitingForParking &&
      !isPickupRequested &&
      !isOvertime &&
      remainingSeconds <= warningThresholdSeconds;

  /// Sisa menit parkir dibulatkan ke atas (untuk teks peringatan)
  int get remainingMinutes =>
      remainingSeconds <= 0 ? 0 : (remainingSeconds / 60).ceil();

  /// Rasio sisa waktu (1.0 penuh -> 0.0 habis) untuk progress bar
  double get countdownProgress {
    if (totalAllowedSeconds <= 0) return 0;
    return (remainingSeconds / totalAllowedSeconds).clamp(0.0, 1.0);
  }

  /// Format HH:MM:SS untuk detik tertentu
  static String formatHms(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = (safe ~/ 3600).toString().padLeft(2, '0');
    final m = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  /// Format countdown sisa waktu HH:MM:SS (contoh: "01:45:20")
  String get countdownText => formatHms(remainingSeconds);

  /// Format durasi kelebihan waktu (overtime) HH:MM:SS
  String get overtimeStopwatchText => formatHms(overtimeSeconds);

  /// Format stopwatch durasi berjalan HH:MM:SS
  String get liveStopwatchText => formatHms(liveElapsedSeconds);

  /// Format teks durasi berjalan secara real-time (contoh: "1 jam 30 menit 14d")
  String get liveDurationText {
    if (isWaitingForParking) {
      return 'Menunggu petugas memarkirkan';
    }
    if (!isActive && parkingStartedAt == null && frozenElapsedSeconds == null) {
      return currentDuration;
    }
    final total = liveElapsedSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '$h jam $m menit ${s}d';
    }
    if (m > 0) {
      return '$m menit ${s}d';
    }
    return '$s detik';
  }

  /// Format ringkas sisa waktu (contoh: "1 jam 42 mnt" atau "25 mnt 10d")
  String get remainingShortText {
    if (isWaitingForParking) return 'Belum dimulai';
    if (isOvertime) return 'Waktu habis';
    final total = remainingSeconds;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final s = total % 60;
    if (h > 0) {
      return '$h jam $m mnt';
    }
    if (m > 0) {
      return '$m mnt ${s}d';
    }
    return '$s detik';
  }

  /// Jam berakhir kuota parkir prabayar (contoh: "17.30 WIB")
  String get expiresAtText {
    if (isWaitingForParking || parkingStartedAt == null) {
      return 'Menunggu parkir';
    }
    final base = parkingStartedAt!;
    final exp = base.add(Duration(hours: bookedHours < 1 ? 1 : bookedHours));
    final hh = exp.hour.toString().padLeft(2, '0');
    final mm = exp.minute.toString().padLeft(2, '0');
    return '$hh.$mm WIB';
  }

  /// Jumlah jam kelebihan waktu (overtime) yang masuk ke biaya akumulasi
  int get overtimeHours {
    if (overtimeSeconds <= 0) return 0;
    return (overtimeSeconds / 3600).ceil();
  }

  /// Jumlah jam parkir awal yang dipilih saat pemesanan valet
  int get initialBookedHours {
    final init = bookedHours - extendedHours;
    return init < 1 ? 1 : init;
  }

  /// Biaya parkir awal prabayar (Rp5.000/jam)
  int get initialParkingFee => initialBookedHours * hourlyRate;

  /// Biaya perpanjangan / extend waktu parkir (Rp15.000/jam)
  int get extendedParkingFee =>
      (extendedHours < 0 ? 0 : extendedHours) * extendHourlyRate;

  /// Total biaya parkir prabayar (awal + extend) yang sudah lunas
  int get prepaidParkingFee => initialParkingFee + extendedParkingFee;

  /// Biaya akumulasi tambahan akibat melewati waktu tanpa extend (Rp20.000/jam, Rp0 jika masih dalam kuota)
  int get overtimeFee => overtimeHours * overtimeHourlyRate;

  /// Sisa tagihan yang perlu dibayar saat pengambilan mobil (hanya biaya akumulasi overtime)
  int get dueAtPickupFee => overtimeFee;

  /// Total jam parkir keseluruhan (prabayar + overtime akumulasi)
  int get accumulatedHours {
    if (!isActive && parkingStartedAt == null && frozenElapsedSeconds == null) {
      return parkingHours < 1 ? 1 : parkingHours;
    }
    return (bookedHours < 1 ? 1 : bookedHours) + overtimeHours;
  }

  /// Total biaya parkir keseluruhan (prabayar + extend + akumulasi overtime)
  int get totalParkingFee => prepaidParkingFee + overtimeFee;

  /// Total keseluruhan transaksi (valet + seluruh biaya parkir)
  int get grandTotalFee => valetFeeAmount + totalParkingFee;

  int get remainingWalletBalance => walletBalance - dueAtPickupFee;

  String get valetFee => formatRupiah(valetFeeAmount);
  String get formattedHourlyRate => formatRupiah(hourlyRate);
  String get formattedExtendHourlyRate => formatRupiah(extendHourlyRate);
  String get formattedOvertimeHourlyRate => formatRupiah(overtimeHourlyRate);
  String get formattedInitialParkingFee => formatRupiah(initialParkingFee);
  String get formattedExtendedParkingFee => formatRupiah(extendedParkingFee);
  String get formattedPrepaidParkingFee => formatRupiah(prepaidParkingFee);
  String get formattedOvertimeFee => formatRupiah(overtimeFee);
  String get formattedDueAtPickupFee => formatRupiah(dueAtPickupFee);
  String get formattedParkingFee => formatRupiah(totalParkingFee);
  String get formattedGrandTotal => formatRupiah(grandTotalFee);
  String get formattedWalletBalance => formatRupiah(walletBalance);
  String get formattedRemainingBalance => formatRupiah(remainingWalletBalance);

  String get shortVehicleModel {
    final parts = vehicleName.split(' ');
    return parts.length > 1 ? parts.sublist(1).join(' ') : vehicleName;
  }

  String get valetFirstName => valetOfficerName.split(' ').first;

  String get endHour {
    final parts = startHour.split('.');
    final startH = int.tryParse(parts.first) ?? 13;
    final startM = parts.length > 1 ? parts[1].padLeft(2, '0') : '00';
    final totalH = (startH + accumulatedHours) % 24;
    return '${totalH.toString().padLeft(2, '0')}.$startM';
  }

  static String formatRupiah(int amount) {
    final digits = amount.toString();
    final buffer = StringBuffer('Rp');
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  ParkingTicket copyWith({
    String? ticketCode,
    String? userName,
    String? fullDate,
    String? locationName,
    String? pickupLobby,
    String? statusText,
    String? vehicleName,
    String? plateNumber,
    String? vehicleSpecs,
    VehicleSize? vehicleSize,
    Uint8List? vehiclePhotoBytes,
    String? entryTime,
    String? shortEntryTime,
    String? startHour,
    String? pickupTime,
    int? parkingHours,
    int? bookedHours,
    int? extendedHours,
    int? hourlyRate,
    int? extendHourlyRate,
    int? overtimeHourlyRate,
    int? valetFeeAmount,
    int? walletBalance,
    String? parkingArea,
    String? shortSlot,
    String? currentDuration,
    String? lastUpdated,
    String? valetOfficerName,
    String? valetPaymentMethod,
    List<VehicleJourneyStep>? journeySteps,
    bool? isActive,
    bool? isPickupRequested,
    bool? isOfficerCompleted,
    DateTime? parkingStartedAt,
    bool clearParkingStartedAt = false,
    int? frozenElapsedSeconds,
    bool clearFrozenElapsed = false,
  }) {
    return ParkingTicket(
      ticketCode: ticketCode ?? this.ticketCode,
      userName: userName ?? this.userName,
      fullDate: fullDate ?? this.fullDate,
      locationName: locationName ?? this.locationName,
      pickupLobby: pickupLobby ?? this.pickupLobby,
      statusText: statusText ?? this.statusText,
      vehicleName: vehicleName ?? this.vehicleName,
      plateNumber: plateNumber ?? this.plateNumber,
      vehicleSpecs: vehicleSpecs ?? this.vehicleSpecs,
      vehicleSize: vehicleSize ?? this.vehicleSize,
      vehiclePhotoBytes: vehiclePhotoBytes ?? this.vehiclePhotoBytes,
      entryTime: entryTime ?? this.entryTime,
      shortEntryTime: shortEntryTime ?? this.shortEntryTime,
      startHour: startHour ?? this.startHour,
      pickupTime: pickupTime ?? this.pickupTime,
      parkingHours: parkingHours ?? this.parkingHours,
      bookedHours: bookedHours ?? this.bookedHours,
      extendedHours: extendedHours ?? this.extendedHours,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      extendHourlyRate: extendHourlyRate ?? this.extendHourlyRate,
      overtimeHourlyRate: overtimeHourlyRate ?? this.overtimeHourlyRate,
      valetFeeAmount: valetFeeAmount ?? this.valetFeeAmount,
      walletBalance: walletBalance ?? this.walletBalance,
      parkingArea: parkingArea ?? this.parkingArea,
      shortSlot: shortSlot ?? this.shortSlot,
      currentDuration: currentDuration ?? this.currentDuration,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      valetOfficerName: valetOfficerName ?? this.valetOfficerName,
      valetPaymentMethod: valetPaymentMethod ?? this.valetPaymentMethod,
      journeySteps: journeySteps ?? this.journeySteps,
      isActive: isActive ?? this.isActive,
      isPickupRequested: isPickupRequested ?? this.isPickupRequested,
      isOfficerCompleted: isOfficerCompleted ?? this.isOfficerCompleted,
      parkingStartedAt: clearParkingStartedAt
          ? null
          : (parkingStartedAt ?? this.parkingStartedAt),
      frozenElapsedSeconds: clearFrozenElapsed
          ? null
          : (frozenElapsedSeconds ?? this.frozenElapsedSeconds),
    );
  }

  static const Map<VehicleSize, ({String name, String specs})> vehiclePresets = {
    VehicleSize.small: (
      name: 'Honda Civic RS',
      specs: 'Putih • 2024',
    ),
    VehicleSize.medium: (
      name: 'Honda HR-V',
      specs: 'Hitam • 2024',
    ),
    VehicleSize.large: (
      name: 'Toyota Veloz',
      specs: 'Putih • 2024',
    ),
  };

  static const ParkingTicket sampleActive = ParkingTicket(
    ticketCode: 'PV-081026-0248',
    userName: 'Dimas',
    fullDate: '8 Oktober 2026',
    locationName: 'Senayan City',
    pickupLobby: 'Lobi utama • Pintu selatan',
    statusText: 'Terparkir aman',
    vehicleName: 'Toyota Veloz',
    plateNumber: 'B 2148 SJD',
    vehicleSpecs: 'Putih • 2024',
    vehicleSize: VehicleSize.large,
    entryTime: '8 Okt 2026 • 13.00',
    shortEntryTime: '8 Okt • 13.00',
    startHour: '13.00',
    pickupTime: '14.55 WIB',
    parkingHours: 2,
    bookedHours: 2,
    extendedHours: 0,
    hourlyRate: 5000,
    valetFeeAmount: 35000,
    walletBalance: 205000,
    parkingArea: 'B1 • Blok A-12',
    shortSlot: 'B1 A-12',
    currentDuration: '1 jam 30 menit',
    lastUpdated: 'Diperbarui 14.30 WIB',
    valetOfficerName: 'Andi Saputra',
    journeySteps: [
      VehicleJourneyStep(
        title: 'Diserahkan ke petugas',
        subtitle: 'Lobi utama • Pintu selatan',
        time: '13.00',
      ),
      VehicleJourneyStep(
        title: 'Terparkir aman',
        subtitle: 'B1 • Blok A-12',
        time: '13.08',
      ),
    ],
    isActive: true,
  );

  /// Membuat state tiket awal kosong (belum ada sesi parkir aktif saat user baru mulai)
  static ParkingTicket createEmptyInitial() {
    return sampleActive.copyWith(
      walletBalance: 0,
      isActive: false,
      isPickupRequested: false,
      statusText: 'Belum ada sesi',
    );
  }

  /// Membuat tiket aktif awal dengan countdown berjalan (sisa ~30 menit untuk demo)
  static ParkingTicket createInitialSampleActive() {
    return sampleActive.copyWith(
      bookedHours: 2,
      extendedHours: 0,
      parkingStartedAt: DateTime.now().subtract(
        const Duration(hours: 1, minutes: 30, seconds: 12),
      ),
    );
  }

  static const List<ParkingTicket> sampleHistory = [
    ParkingTicket(
      ticketCode: 'PV-021026-0119',
      locationName: 'Grand Indonesia',
      statusText: 'Selesai',
      vehicleName: 'Honda HR-V',
      plateNumber: 'B 1829 KLP',
      vehicleSpecs: 'Hitam • 2024',
      vehicleSize: VehicleSize.medium,
      entryTime: '2 Okt 2026 • 18.30',
      parkingHours: 3,
      bookedHours: 3,
      parkingArea: 'P2 • Valet Zone B',
      shortSlot: 'P2 B-04',
      currentDuration: '2 jam 15 menit',
      lastUpdated: 'Selesai 20.45 WIB',
      valetOfficerName: 'Budi Santoso',
      journeySteps: [],
      isActive: false,
    ),
    ParkingTicket(
      ticketCode: 'PV-250926-0084',
      locationName: 'Plaza Senayan',
      statusText: 'Selesai',
      vehicleName: 'Honda Civic RS',
      plateNumber: 'B 1042 TZX',
      vehicleSpecs: 'Silver • 2023',
      vehicleSize: VehicleSize.small,
      entryTime: '25 Sep 2026 • 11.15',
      parkingHours: 2,
      bookedHours: 2,
      parkingArea: 'Lobby Utama • A-04',
      shortSlot: 'L1 A-04',
      currentDuration: '1 jam 45 menit',
      lastUpdated: 'Selesai 13.00 WIB',
      valetOfficerName: 'Rizky Pratama',
      journeySteps: [],
      isActive: false,
    ),
  ];
}
