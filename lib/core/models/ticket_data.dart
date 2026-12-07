class Officer {
  final String initials;
  final String name;
  final String shift;
  final bool isDuty;
  final String location;
  final String email;
  final String officerId;
  final String phone;
  final String uniqueCode;

  const Officer({
    required this.initials,
    required this.name,
    required this.shift,
    this.isDuty = true,
    this.location = 'Summarecon Mall Bekasi',
    this.email = '',
    this.officerId = '',
    this.phone = '',
    this.uniqueCode = 'PV-7788',
  });

  Officer copyWith({
    String? initials,
    String? name,
    String? shift,
    bool? isDuty,
    String? location,
    String? email,
    String? officerId,
    String? phone,
    String? uniqueCode,
  }) {
    return Officer(
      initials: initials ?? this.initials,
      name: name ?? this.name,
      shift: shift ?? this.shift,
      isDuty: isDuty ?? this.isDuty,
      location: location ?? this.location,
      email: email ?? this.email,
      officerId: officerId ?? this.officerId,
      phone: phone ?? this.phone,
      uniqueCode: uniqueCode ?? this.uniqueCode,
    );
  }

  /// True jika petugas sedang bertugas mengikuti jam real-time (mulai 08.00 – 22.00 WIB)
  bool get isOnDutyNow {
    if (!isDuty) return false;
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    return mins >= 8 * 60 && mins < 22 * 60;
  }

  /// 5 Lokasi Mall Resmi PARVE (Sinkron dengan User App & Admin Web)
  static const List<String> officialMalls = [
    'Summarecon Mall Bekasi',
    'Grand Indonesia',
    'PIM 2',
    'Senayan City',
    'Pacific Place Jakarta',
  ];

  static const Officer andi = Officer(
    initials: 'AS',
    name: 'Andi Saputra',
    shift: 'Shift 08.00–22.00',
    isDuty: true,
    location: 'Summarecon Mall Bekasi',
    email: 'andi.saputra@parve.id',
    officerId: 'PET-0810-00',
    phone: '081211223344',
    uniqueCode: 'PV-1122',
  );

  static const Officer budi = Officer(
    initials: 'BS',
    name: 'Budi Santoso',
    shift: 'Shift 08.00–22.00',
    isDuty: true,
    location: 'Grand Indonesia',
    email: 'budi.santoso@parve.id',
    officerId: 'PET-0810-03',
    phone: '081255667788',
    uniqueCode: 'PV-3344',
  );

  static const Officer dimas = Officer(
    initials: 'DP',
    name: 'Dimas Pratama',
    shift: 'Shift 08.00–22.00',
    isDuty: true,
    location: 'PIM 2',
    email: 'dimas.pratama@parve.id',
    officerId: 'PET-0810-04',
    phone: '081266778899',
    uniqueCode: 'PV-5566',
  );

  static const Officer fajar = Officer(
    initials: 'FH',
    name: 'Fajar Hidayat',
    shift: 'Shift 08.00–22.00',
    isDuty: true,
    location: 'Senayan City',
    email: 'fajar.hidayat@parve.id',
    officerId: 'PET-0810-02',
    phone: '081298765432',
    uniqueCode: 'PV-9900',
  );

  static const Officer rizky = Officer(
    initials: 'RS',
    name: 'Rizky Saputra',
    shift: 'Shift 08.00–22.00',
    isDuty: true,
    location: 'Pacific Place Jakarta',
    email: 'rizky.saputra@parve.id',
    officerId: 'PET-0810-01',
    phone: '081234567890',
    uniqueCode: 'PV-7788',
  );

  /// 5 Petugas Valet Resmi PARVE (1 petugas tetap untuk 1 mall)
  static const List<Officer> allOfficers = [
    andi,
    budi,
    dimas,
    fajar,
    rizky,
  ];

  static Officer forMall(String mallName) {
    final target = mallName.trim().toLowerCase();
    for (final o in allOfficers) {
      if (o.location.toLowerCase() == target) return o;
    }
    return andi;
  }
}

enum ValetVehicleStatus {
  akanDatang,
  terparkir,
  mauDiambil,
  sudahDiambil;

  String get label {
    switch (this) {
      case ValetVehicleStatus.akanDatang:
        return 'Antrean Drop-Off (Mau Diparkir)';
      case ValetVehicleStatus.terparkir:
        return 'Terparkir Aman';
      case ValetVehicleStatus.mauDiambil:
        return 'Permintaan Jemput (Siapkan di Lobi)';
      case ValetVehicleStatus.sudahDiambil:
        return 'Serah Terima Selesai';
    }
  }

  String get shortLabel {
    switch (this) {
      case ValetVehicleStatus.akanDatang:
        return 'Mau Diparkir';
      case ValetVehicleStatus.terparkir:
        return 'Terparkir';
      case ValetVehicleStatus.mauDiambil:
        return 'Mau Diambil';
      case ValetVehicleStatus.sudahDiambil:
        return 'Sudah Keluar';
    }
  }
}

class ValetVehicle {
  final String id;
  final String plateNumber;
  final String driverName;
  final String vehicleModel;
  final String slot;
  final ValetVehicleStatus status;
  final String entryTime;
  final String? exitTime;
  final String paymentStatus;
  final String ticketNumber;
  final String locationName;
  final String pickupLobby;
  final String userEmail;
  final int valetFee;
  final int hourlyRate;
  final String statusText;
  final String note;
  final String phoneNumber;
  final String officerName;
  final String imageUrl;
  final String transmission;
  final String fuelType;
  final String bodyCondition;
  final String color;
  final String keyLocker;
  final DateTime? parkingStartedAt;
  final int parkingDurationMinutes;

  static const int defaultParkingDurationMinutes = 120;
  static const int expiringWarningMinutes = 15;
  static const int extendHourlyRate = 15000;
  static const int overtimeHourlyRate = 20000;

  const ValetVehicle({
    required this.id,
    required this.plateNumber,
    required this.driverName,
    required this.vehicleModel,
    required this.slot,
    required this.status,
    required this.entryTime,
    this.exitTime,
    required this.paymentStatus,
    required this.ticketNumber,
    this.locationName = 'Summarecon Mall Bekasi',
    this.pickupLobby = 'The Downtown Walk • Lobi Utama',
    this.userEmail = '',
    this.valetFee = 35000,
    this.hourlyRate = 5000,
    this.statusText = 'Terparkir aman',
    this.note = '',
    this.phoneNumber = '0812-3456-7890',
    this.officerName = 'Andi Saputra',
    this.imageUrl =
        'https://images.unsplash.com/photo-1617814076367-b759c7d7e738?auto=format&fit=crop&w=800&q=80',
    this.transmission = 'Otomatis (AT)',
    this.fuelType = 'Bensin (Pertamax)',
    this.bodyCondition = 'Terverifikasi Normal',
    this.color = 'Putih',
    this.keyLocker = 'Loker Valet A-01',
    this.parkingStartedAt,
    this.parkingDurationMinutes = defaultParkingDurationMinutes,
  });

  DateTime? get parkingExpiresAt => parkingStartedAt?.add(
        Duration(minutes: parkingDurationMinutes),
      );

  Duration? remainingDuration([DateTime? now]) {
    if (status != ValetVehicleStatus.terparkir || parkingExpiresAt == null) {
      return null;
    }
    return parkingExpiresAt!.difference(now ?? DateTime.now());
  }

  bool isExpiringSoon([DateTime? now]) {
    final remaining = remainingDuration(now);
    if (remaining == null) return false;
    return remaining > Duration.zero &&
        remaining <= const Duration(minutes: expiringWarningMinutes);
  }

  bool isExpired([DateTime? now]) {
    final remaining = remainingDuration(now);
    if (remaining == null) return false;
    return remaining <= Duration.zero;
  }

  /// Durasi keterlambatan setelah waktu parkir habis (jika belum selesai).
  Duration overtimeDuration([DateTime? now]) {
    if ((status != ValetVehicleStatus.terparkir &&
            status != ValetVehicleStatus.mauDiambil) ||
        parkingExpiresAt == null) {
      return Duration.zero;
    }
    final diff = (now ?? DateTime.now()).difference(parkingExpiresAt!);
    return diff > Duration.zero ? diff : Duration.zero;
  }

  /// Akumulasi jam keterlambatan (dibulatkan ke atas per jam).
  int overtimeHours([DateTime? now]) {
    final overtime = overtimeDuration(now);
    if (overtime <= Duration.zero) return 0;
    return (overtime.inSeconds + 3599) ~/ 3600;
  }

  /// Total biaya akumulasi parkir per jam saat waktu habis dan user tidak extend.
  int overtimeFee([DateTime? now]) {
    return overtimeHours(now) * overtimeHourlyRate;
  }

  static String formatRupiah(int amount) {
    final str = amount.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(str[i]);
    }
    return 'Rp $buffer';
  }

  static String formatCountdown(Duration duration) {
    final isNegative = duration.isNegative;
    final abs = duration.abs();
    final hours = abs.inHours;
    final minutes = abs.inMinutes.remainder(60);
    final seconds = abs.inSeconds.remainder(60);
    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return isNegative ? '-$hh:$mm:$ss' : '$hh:$mm:$ss';
  }

  ValetVehicle copyWith({
    String? id,
    String? plateNumber,
    String? driverName,
    String? vehicleModel,
    String? slot,
    ValetVehicleStatus? status,
    String? entryTime,
    String? exitTime,
    String? paymentStatus,
    String? ticketNumber,
    String? locationName,
    String? pickupLobby,
    String? userEmail,
    int? valetFee,
    int? hourlyRate,
    String? statusText,
    String? note,
    String? phoneNumber,
    String? officerName,
    String? imageUrl,
    String? transmission,
    String? fuelType,
    String? bodyCondition,
    String? color,
    String? keyLocker,
    DateTime? parkingStartedAt,
    int? parkingDurationMinutes,
  }) {
    return ValetVehicle(
      id: id ?? this.id,
      plateNumber: plateNumber ?? this.plateNumber,
      driverName: driverName ?? this.driverName,
      vehicleModel: vehicleModel ?? this.vehicleModel,
      slot: slot ?? this.slot,
      status: status ?? this.status,
      entryTime: entryTime ?? this.entryTime,
      exitTime: exitTime ?? this.exitTime,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      ticketNumber: ticketNumber ?? this.ticketNumber,
      locationName: locationName ?? this.locationName,
      pickupLobby: pickupLobby ?? this.pickupLobby,
      userEmail: userEmail ?? this.userEmail,
      valetFee: valetFee ?? this.valetFee,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      statusText: statusText ?? this.statusText,
      note: note ?? this.note,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      officerName: officerName ?? this.officerName,
      imageUrl: imageUrl ?? this.imageUrl,
      transmission: transmission ?? this.transmission,
      fuelType: fuelType ?? this.fuelType,
      bodyCondition: bodyCondition ?? this.bodyCondition,
      color: color ?? this.color,
      keyLocker: keyLocker ?? this.keyLocker,
      parkingStartedAt: parkingStartedAt ?? this.parkingStartedAt,
      parkingDurationMinutes:
          parkingDurationMinutes ?? this.parkingDurationMinutes,
    );
  }

  /// Konversi baris tabel `tickets` dari Supabase ke model `ValetVehicle`
  factory ValetVehicle.fromSupabaseRow(
    Map<String, dynamic> row, {
    Map<String, Map<String, dynamic>>? profilesByEmail,
  }) {
    final ticketCode =
        (row['ticket_code'] ?? 'PV-231126-0001').toString().trim();
    final email = (row['user_email'] ?? '').toString().trim().toLowerCase();
    final Map<String, dynamic>? profile =
        (email.isNotEmpty && profilesByEmail != null)
            ? profilesByEmail[email]
            : null;

    String driverName = (row['user_name'] ??
            row['driver_name'] ??
            profile?['full_name'] ??
            profile?['name'] ??
            '')
        .toString()
        .trim();
    if (driverName.isEmpty) {
      if (email.isNotEmpty && email.contains('@')) {
        final localPart = email.split('@').first.replaceAll('.', ' ');
        driverName = localPart
            .split(' ')
            .where((w) => w.isNotEmpty)
            .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
      } else {
        driverName = 'Pelanggan Valet';
      }
    }

    final phone =
        (profile?['phone'] ?? row['phone'] ?? '0812-8877-6655').toString();
    final locationName =
        (row['location_name'] ?? 'Summarecon Mall Bekasi').toString();
    final pickupLobby =
        (row['pickup_lobby'] ?? 'The Downtown Walk • Lobi Utama').toString();
    final vehicleName = (row['vehicle_name'] ?? 'Toyota Veloz').toString();
    final plateNumber = (row['plate_number'] ?? 'B 1234 PAR').toString();
    final vehicleSpecs = (row['vehicle_specs'] ?? 'Putih • 2024').toString();
    final colorPart = vehicleSpecs.contains('•')
        ? vehicleSpecs.split('•').first.trim()
        : vehicleSpecs;
    final parkingArea =
        (row['parking_area'] ?? 'B1 • Zona Valet A-01').toString();

    String shortSlot = parkingArea;
    if (parkingArea.contains('•')) {
      shortSlot = parkingArea
          .split('•')
          .last
          .replaceAll('Zona Valet', '')
          .replaceAll('Valet Zone', '')
          .replaceAll('Blok', '')
          .replaceAll('VIP Zone', '')
          .replaceAll('Valet Premier', '')
          .trim();
    }

    final isActive = row['is_active'] != false;
    final isPickupRequested = row['is_pickup_requested'] == true;
    final rawStatusText =
        (row['status_text'] ?? (isActive ? 'Terparkir aman' : 'Selesai'))
            .toString();
    final statusLower = rawStatusText.toLowerCase();

    ValetVehicleStatus computedStatus;
    if (!isActive || statusLower.contains('selesai')) {
      computedStatus = ValetVehicleStatus.sudahDiambil;
    } else if (isPickupRequested ||
        statusLower.contains('lobi') ||
        statusLower.contains('ambil') ||
        statusLower.contains('antar') ||
        statusLower.contains('jemput')) {
      computedStatus = ValetVehicleStatus.mauDiambil;
    } else if (statusLower.contains('menunggu') ||
        statusLower.contains('drop') ||
        statusLower.contains('baru') ||
        shortSlot.toLowerCase().contains('menunggu')) {
      computedStatus = ValetVehicleStatus.akanDatang;
    } else {
      computedStatus = ValetVehicleStatus.terparkir;
    }

    final entryTime = (row['entry_time'] ?? 'Hari ini • 10.30').toString();
    final officerName =
        (row['valet_officer_name'] ?? 'Andi Saputra').toString();
    final paymentStatus = (row['payment_status'] ?? 'Lunas').toString();
    final valetFee = row['valet_fee'] is int
        ? row['valet_fee'] as int
        : (int.tryParse((row['valet_fee'] ?? '35000').toString()) ?? 35000);
    final hourlyRate = row['hourly_rate'] is int
        ? row['hourly_rate'] as int
        : (int.tryParse((row['hourly_rate'] ?? '5000').toString()) ?? 5000);

    DateTime? parkingStartedAt;
    final rawStartedAt = row['parking_started_at'] ?? row['created_at'];
    if (rawStartedAt != null) {
      parkingStartedAt = DateTime.tryParse(rawStartedAt.toString())?.toLocal();
    }
    if (parkingStartedAt == null &&
        computedStatus == ValetVehicleStatus.terparkir) {
      parkingStartedAt = DateTime.now();
    }

    int parkingDurationMinutes = ValetVehicle.defaultParkingDurationMinutes;
    final rawDurationMins =
        row['parking_duration_minutes'] ?? row['duration_minutes'];
    if (rawDurationMins is int && rawDurationMins > 0) {
      parkingDurationMinutes = rawDurationMins;
    } else if (rawDurationMins != null) {
      final parsed = int.tryParse(rawDurationMins.toString());
      if (parsed != null && parsed > 0) {
        parkingDurationMinutes = parsed;
      }
    } else if (row['duration_hours'] != null) {
      final hours = int.tryParse(row['duration_hours'].toString());
      if (hours != null && hours > 0) {
        parkingDurationMinutes = hours * 60;
      }
    } else if (row['parking_expires_at'] != null && parkingStartedAt != null) {
      final expiresAt =
          DateTime.tryParse(row['parking_expires_at'].toString())?.toLocal();
      if (expiresAt != null) {
        final diff = expiresAt.difference(parkingStartedAt).inMinutes;
        if (diff > 0) {
          parkingDurationMinutes = diff;
        }
      }
    }

    final noteText = switch (computedStatus) {
      ValetVehicleStatus.akanDatang =>
        'Kendaraan tiba di $pickupLobby ($locationName). Siapkan penempatan slot.',
      ValetVehicleStatus.terparkir =>
        'Terparkir aman di $parkingArea ($locationName). Kunci tersimpan di loker valet.',
      ValetVehicleStatus.mauDiambil =>
        'Pelanggan telah menyelesaikan pembayaran dan menunggu kendaraan di $pickupLobby.',
      ValetVehicleStatus.sudahDiambil =>
        'Serah terima kendaraan dan kunci di $pickupLobby telah selesai.',
    };

    return ValetVehicle(
      id: ticketCode,
      plateNumber: plateNumber,
      driverName: driverName,
      vehicleModel: '$vehicleName · $colorPart',
      slot: shortSlot.isEmpty ? 'A-01' : shortSlot,
      status: computedStatus,
      entryTime: entryTime,
      exitTime: computedStatus == ValetVehicleStatus.sudahDiambil
          ? 'Selesai'
          : null,
      paymentStatus: paymentStatus,
      ticketNumber: ticketCode,
      locationName: locationName,
      pickupLobby: pickupLobby,
      userEmail: email,
      valetFee: valetFee,
      hourlyRate: hourlyRate,
      statusText: rawStatusText,
      note: noteText,
      phoneNumber: phone,
      officerName: officerName,
      color: colorPart,
      keyLocker: 'Loker $shortSlot',
      parkingStartedAt: parkingStartedAt,
      parkingDurationMinutes: parkingDurationMinutes,
    );
  }

  static List<ValetVehicle> generateSampleVehicles() {
    final now = DateTime.now();
    return [
      ValetVehicle(
        id: 'PV-231126-8782',
        plateNumber: 'B 1234',
        driverName: 'Calvin',
        vehicleModel: 'Toyota · Putih',
        slot: 'A-01',
        status: ValetVehicleStatus.terparkir,
        entryTime: '23 Nov 2026 · 10.33',
        paymentStatus: 'Valet Lunas',
        ticketNumber: 'PV-231126-8782',
        locationName: 'Summarecon Mall Bekasi',
        pickupLobby: 'The Downtown Walk • Lobi Utama',
        note: 'Terparkir di B1 • Zona Valet A-01. Kunci tersimpan di Loker A-01.',
        phoneNumber: '0812-8877-6655',
        officerName: 'Andi Saputra',
        transmission: 'Otomatis (AT)',
        fuelType: 'Bensin',
        bodyCondition: 'Terverifikasi Normal',
        color: 'Putih',
        keyLocker: 'Loker A-01',
        parkingStartedAt: now.subtract(const Duration(minutes: 109)),
        parkingDurationMinutes: defaultParkingDurationMinutes,
      ),
      ValetVehicle(
        id: 'PV-231126-0248',
        plateNumber: 'B 2148 SJD',
        driverName: 'Dimas Pratama',
        vehicleModel: 'Toyota Veloz · Putih',
        slot: 'A-12',
        status: ValetVehicleStatus.terparkir,
        entryTime: '23 Nov 2026 · 09.15',
        paymentStatus: 'Valet Lunas',
        ticketNumber: 'PV-231126-0248',
        locationName: 'Senayan City',
        pickupLobby: 'Lobi Utama • Pintu Selatan',
        note: 'Terparkir aman di B1 • Blok A-12.',
        phoneNumber: '0812-3344-5566',
        officerName: 'Andi Saputra',
        transmission: 'Otomatis (CVT)',
        fuelType: 'Bensin',
        bodyCondition: 'Terverifikasi Normal',
        color: 'Putih',
        keyLocker: 'Loker A-12',
        parkingStartedAt: now.subtract(const Duration(minutes: 35)),
        parkingDurationMinutes: defaultParkingDurationMinutes,
      ),
      const ValetVehicle(
        id: 'PV-231126-0246',
        plateNumber: 'B 2024 FAK',
        driverName: 'Farhan Akbar',
        vehicleModel: 'Honda Civic · Putih',
        slot: 'B-04',
        status: ValetVehicleStatus.mauDiambil,
        entryTime: '23 Nov 2026 · 13.30',
        exitTime: '14.30 WIB',
        paymentStatus: 'Lunas',
        ticketNumber: 'PV-231126-0246',
        locationName: 'Grand Indonesia',
        pickupLobby: 'East Mall • Pintu Arjuna',
        statusText: 'Siap di lobi',
        note: 'Pelanggan sudah membayar parkir dan menunggu di East Mall • Pintu Arjuna.',
        phoneNumber: '0813-2211-9988',
        officerName: 'Fajar Hidayat',
        transmission: 'Otomatis (CVT)',
        fuelType: 'Bensin',
        bodyCondition: 'Terverifikasi Normal',
        color: 'Putih Mutiara',
        keyLocker: 'Loker B-04',
      ),
      const ValetVehicle(
        id: 'PV-231126-0250',
        plateNumber: 'B 8899 LUX',
        driverName: 'Jessica Tan',
        vehicleModel: 'Mercedes-Benz C200 · Abu-abu',
        slot: 'Menunggu Slot',
        status: ValetVehicleStatus.akanDatang,
        entryTime: '23 Nov 2026 · 14.38',
        paymentStatus: 'Valet Lunas',
        ticketNumber: 'PV-231126-0250',
        locationName: 'Pacific Place Jakarta',
        pickupLobby: 'Lobi Selatan • SCBD Lot 3–5',
        statusText: 'Menunggu Parkir',
        note: 'Baru tiba di Lobi Drop-off. Pengemudi menyerahkan kunci.',
        phoneNumber: '0818-4455-6677',
        officerName: 'Rizky Saputra',
        transmission: 'Otomatis (9G-Tronic)',
        fuelType: 'Bensin',
        bodyCondition: 'Terverifikasi Normal',
        color: 'Abu-abu Selenite',
        keyLocker: 'Loker Drop-off',
      ),
      const ValetVehicle(
        id: 'PV-231126-0240',
        plateNumber: 'B 9012 BOS',
        driverName: 'Hendra Gunawan',
        vehicleModel: 'BMW X5 · Hitam',
        slot: 'C-08',
        status: ValetVehicleStatus.sudahDiambil,
        entryTime: '23 Nov 2026 · 11.00',
        exitTime: '14.10 WIB',
        paymentStatus: 'Lunas',
        ticketNumber: 'PV-231126-0240',
        locationName: 'Pacific Place Jakarta',
        pickupLobby: 'Lobi Selatan • SCBD Lot 3–5',
        statusText: 'Selesai',
        note: 'Selesai serah terima di Lobi Selatan oleh Petugas Rizky.',
        phoneNumber: '0812-3344-5566',
        officerName: 'Rizky Saputra',
        transmission: 'Otomatis (Steptronic)',
        fuelType: 'Bensin',
        bodyCondition: 'Terverifikasi Normal',
        color: 'Hitam',
        keyLocker: 'Kunci Diserahkan',
      ),
    ];
  }
}

class VehicleTicket {
  final String plateNumber;
  final String driverName;
  final String vehicleModel;
  final String ticketNumber;
  final String slot;
  final String scanTime;
  final String officerName;
  final String paymentStatus;
  final String exitApprovalStatus;
  final bool isApproved;
  final String? approvedBy;
  final String? approvalTime;
  final String transactionStatus;

  const VehicleTicket({
    required this.plateNumber,
    required this.driverName,
    this.vehicleModel = 'Mobil Valet',
    required this.ticketNumber,
    this.slot = 'Area Valet',
    this.scanTime = '23 Nov 2026',
    this.officerName = 'Petugas Valet',
    this.paymentStatus = 'Lunas',
    this.exitApprovalStatus = 'Disetujui',
    this.isApproved = false,
    this.approvedBy,
    this.approvalTime,
    this.transactionStatus = 'Selesai',
  });

  static const VehicleTicket sampleExitScan = VehicleTicket(
    plateNumber: 'B 1234 PAR',
    driverName: 'Aditya Wijaya',
    vehicleModel: 'Toyota Alphard · Hitam',
    ticketNumber: 'PV-231126-0248',
    slot: 'A-18',
    scanTime: '23 Nov 2026 · 14.38 WIB',
    officerName: 'Rizky Saputra',
    paymentStatus: 'Lunas',
    exitApprovalStatus: 'Siap Diserahkan',
    isApproved: false,
    transactionStatus: 'Menunggu Serah Terima',
  );

  static const VehicleTicket sampleApprovedExit = VehicleTicket(
    plateNumber: 'B 2024 FAK',
    driverName: 'Farhan Akbar',
    vehicleModel: 'Honda Civic · Putih',
    ticketNumber: 'PV-231126-0246',
    slot: 'B-04',
    scanTime: '23 Nov 2026 · 14.28 WIB',
    officerName: 'Fajar Hidayat',
    paymentStatus: 'Lunas',
    exitApprovalStatus: 'Keluar Disetujui',
    isApproved: true,
    approvedBy: 'Sistem Valet PARVE',
    approvalTime: '23 Nov 2026 · 14.30 WIB',
    transactionStatus: 'Selesai',
  );
}

class OfficerNotification {
  final String id;
  final String title;
  final String subtitle;
  final String time;
  final String authorInfo;
  final VehicleTicket ticket;
  final bool isRead;
  final bool isDetailOpen;
  final ValetVehicleStatus? vehicleStatus;
  final bool isWarning;

  const OfficerNotification({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.time,
    required this.authorInfo,
    required this.ticket,
    this.isRead = false,
    this.isDetailOpen = true,
    this.vehicleStatus,
    this.isWarning = false,
  });

  factory OfficerNotification.parkingExpiring({
    required ValetVehicle vehicle,
    required Duration remaining,
  }) {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')} WIB';
    final isExpired = remaining <= Duration.zero;
    final minsLeft = remaining.inMinutes.clamp(0, 999);

    return OfficerNotification(
      id: 'exp-notif-${vehicle.ticketNumber}-${isExpired ? 'expired' : 'soon'}',
      title: isExpired
          ? 'Waktu Parkir Telah Habis'
          : 'Waktu Parkir Hampir Habis (${minsLeft == 0 ? '< 1' : minsLeft} mnt)',
      subtitle: '${vehicle.plateNumber} · ${vehicle.driverName}',
      time: timeStr,
      authorInfo: '${vehicle.locationName} · Slot ${vehicle.slot}',
      vehicleStatus: ValetVehicleStatus.terparkir,
      isDetailOpen: true,
      isWarning: true,
      ticket: VehicleTicket(
        plateNumber: vehicle.plateNumber,
        driverName: vehicle.driverName,
        vehicleModel: vehicle.vehicleModel,
        ticketNumber: vehicle.ticketNumber,
        slot: '${vehicle.locationName} · Slot ${vehicle.slot}',
        officerName: vehicle.officerName,
        paymentStatus: vehicle.paymentStatus,
        exitApprovalStatus: isExpired ? 'Waktu Habis' : 'Hampir Habis',
        isApproved: false,
        approvedBy: 'Timer Parkir PARVE',
        approvalTime: timeStr,
        transactionStatus: isExpired ? 'Lewat Batas Waktu' : 'Segera Berakhir',
      ),
    );
  }

  factory OfficerNotification.fromVehicleStatus({
    required ValetVehicle vehicle,
    required ValetVehicleStatus status,
    String? customNote,
  }) {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')} WIB';

    String title;
    String subtitle;
    String author;

    switch (status) {
      case ValetVehicleStatus.akanDatang:
        title = 'Kendaraan Baru Tiba di Lobi';
        subtitle = '${vehicle.plateNumber} · ${vehicle.driverName}';
        author = '${vehicle.locationName} · ${vehicle.pickupLobby}';
        break;
      case ValetVehicleStatus.terparkir:
        title = 'Kendaraan Terparkir di Slot ${vehicle.slot}';
        subtitle = '${vehicle.plateNumber} · ${vehicle.driverName}';
        author = '${vehicle.locationName} · Petugas ${vehicle.officerName}';
        break;
      case ValetVehicleStatus.mauDiambil:
        title = 'Permintaan Penjemputan Mobil';
        subtitle = '${vehicle.plateNumber} · ${vehicle.driverName}';
        author = 'Antar ke ${vehicle.pickupLobby} (${vehicle.locationName})';
        break;
      case ValetVehicleStatus.sudahDiambil:
        title = 'Serah Terima Kendaraan Selesai';
        subtitle = '${vehicle.plateNumber} · ${vehicle.driverName}';
        author = '${vehicle.locationName} · Petugas ${vehicle.officerName}';
        break;
    }

    return OfficerNotification(
      id: 'notif-${vehicle.ticketNumber}-${now.millisecondsSinceEpoch}',
      title: title,
      subtitle: subtitle,
      time: timeStr,
      authorInfo: author,
      vehicleStatus: status,
      isDetailOpen: false,
      ticket: VehicleTicket(
        plateNumber: vehicle.plateNumber,
        driverName: vehicle.driverName,
        vehicleModel: vehicle.vehicleModel,
        ticketNumber: vehicle.ticketNumber,
        slot: '${vehicle.locationName} · Slot ${vehicle.slot}',
        officerName: vehicle.officerName,
        paymentStatus: vehicle.paymentStatus,
        exitApprovalStatus: status.shortLabel,
        isApproved: status == ValetVehicleStatus.sudahDiambil,
        approvedBy: 'Sistem Operasional PARVE',
        approvalTime: timeStr,
        transactionStatus: status.shortLabel,
      ),
    );
  }

  static List<OfficerNotification> generateInitialNotifications(
    List<ValetVehicle> vehicles,
  ) {
    final list = <OfficerNotification>[];

    for (final v in vehicles) {
      list.add(
        OfficerNotification(
          id: 'init-notif-${v.ticketNumber}',
          title: switch (v.status) {
            ValetVehicleStatus.akanDatang => 'Kendaraan Baru Tiba di Lobi',
            ValetVehicleStatus.terparkir =>
              'Kendaraan Terparkir di Slot ${v.slot}',
            ValetVehicleStatus.mauDiambil => 'Permintaan Penjemputan Mobil',
            ValetVehicleStatus.sudahDiambil =>
              'Serah Terima Kendaraan Selesai',
          },
          subtitle: '${v.plateNumber} · ${v.driverName}',
          time: v.exitTime ?? v.entryTime,
          authorInfo: switch (v.status) {
            ValetVehicleStatus.akanDatang =>
              '${v.locationName} · ${v.pickupLobby}',
            ValetVehicleStatus.terparkir =>
              '${v.locationName} · Slot ${v.slot}',
            ValetVehicleStatus.mauDiambil =>
              'Antar ke ${v.pickupLobby} (${v.locationName})',
            ValetVehicleStatus.sudahDiambil =>
              '${v.locationName} · Petugas ${v.officerName}',
          },
          vehicleStatus: v.status,
          isDetailOpen: v.status == ValetVehicleStatus.mauDiambil,
          ticket: VehicleTicket(
            plateNumber: v.plateNumber,
            driverName: v.driverName,
            vehicleModel: v.vehicleModel,
            ticketNumber: v.ticketNumber,
            slot: '${v.locationName} · Slot ${v.slot}',
            officerName: v.officerName,
            paymentStatus: v.paymentStatus,
            exitApprovalStatus: v.status.shortLabel,
            isApproved: v.status == ValetVehicleStatus.sudahDiambil,
            approvedBy: 'Sistem Operasional PARVE',
            approvalTime: v.exitTime ?? v.entryTime,
            transactionStatus: v.status.shortLabel,
          ),
        ),
      );
    }

    return list;
  }

  static final OfficerNotification sampleFigmaNotification =
      OfficerNotification(
    id: 'notif-1',
    title: 'Permintaan Penjemputan Mobil',
    subtitle: 'B 2024 FAK · Farhan Akbar',
    time: '14.30 WIB',
    authorInfo: 'Grand Indonesia · East Mall Pintu Arjuna',
    ticket: VehicleTicket.sampleApprovedExit,
    isRead: false,
    isDetailOpen: true,
    vehicleStatus: ValetVehicleStatus.mauDiambil,
  );
}
