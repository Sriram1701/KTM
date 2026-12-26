import 'package:intl/intl.dart';

class BikeProfile {
  final String id;
  final String model;
  final String year;
  final String nickname;
  final int odometer;
  final int fuelLevel;
  final double batteryVoltage;
  final String tftStatus;
  final bool tftVerified;
  final String deviceName;
  final String? customPhotoPath;

  BikeProfile({
    required this.id,
    required this.model,
    required this.year,
    required this.nickname,
    required this.odometer,
    required this.fuelLevel,
    required this.batteryVoltage,
    required this.tftStatus,
    required this.tftVerified,
    required this.deviceName,
    this.customPhotoPath,
  });

  static BikeProfile empty() => BikeProfile(
    id: 'unregistered',
    model: 'No Motorcycle Registered',
    year: '',
    nickname: 'Add your bike in My Gallery',
    odometer: 0,
    fuelLevel: 0,
    batteryVoltage: 0.0,
    tftStatus: 'DISCONNECTED',
    tftVerified: false,
    deviceName: '',
  );

  /// Formatted display name for UI screens (stripping year suffix if present)
  String get displayModel {
    return model.replaceAll(RegExp(r'\s*\(\d{4}\)|\s+\d{4}$'), '').trim();
  }

  BikeProfile copyWith({
    String? id,
    String? model,
    String? year,
    String? nickname,
    int? odometer,
    int? fuelLevel,
    double? batteryVoltage,
    String? tftStatus,
    bool? tftVerified,
    String? deviceName,
    String? customPhotoPath,
    bool clearCustomPhoto = false,
  }) {
    return BikeProfile(
      id: id ?? this.id,
      model: model ?? this.model,
      year: year ?? this.year,
      nickname: nickname ?? this.nickname,
      odometer: odometer ?? this.odometer,
      fuelLevel: fuelLevel ?? this.fuelLevel,
      batteryVoltage: batteryVoltage ?? this.batteryVoltage,
      tftStatus: tftStatus ?? this.tftStatus,
      tftVerified: tftVerified ?? this.tftVerified,
      deviceName: deviceName ?? this.deviceName,
      customPhotoPath: clearCustomPhoto ? null : (customPhotoPath ?? this.customPhotoPath),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'model': model,
    'year': year,
    'nickname': nickname,
    'odometer': odometer,
    'fuelLevel': fuelLevel,
    'batteryVoltage': batteryVoltage,
    'tftStatus': tftStatus,
    'tftVerified': tftVerified,
    'deviceName': deviceName,
    if (customPhotoPath != null) 'customPhotoPath': customPhotoPath,
  };

  factory BikeProfile.fromJson(Map<String, dynamic> json) => BikeProfile(
    id: json['id'] as String? ?? 'unregistered',
    model: json['model'] as String? ?? '',
    year: json['year'] as String? ?? '',
    nickname: json['nickname'] as String? ?? '',
    odometer: (json['odometer'] as num?)?.toInt() ?? 0,
    fuelLevel: (json['fuelLevel'] as num?)?.toInt() ?? 0,
    batteryVoltage: (json['batteryVoltage'] as num?)?.toDouble() ?? 0.0,
    tftStatus: json['tftStatus'] as String? ?? 'Disconnected',
    tftVerified: json['tftVerified'] as bool? ?? false,
    deviceName: json['deviceName'] as String? ?? '',
    customPhotoPath: json['customPhotoPath'] as String?,
  );
}

class GpsPoint {
  final double latitude;
  final double longitude;
  final double altitude;
  final double speedKmh;
  final double accuracyMeters;
  final DateTime timestamp;

  GpsPoint({
    required this.latitude,
    required this.longitude,
    this.altitude = 0.0,
    this.speedKmh = 0.0,
    this.accuracyMeters = 0.0,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'altitude': altitude,
    'speedKmh': speedKmh,
    'accuracyMeters': accuracyMeters,
    'timestamp': timestamp.toIso8601String(),
  };

  factory GpsPoint.fromJson(Map<String, dynamic> json) => GpsPoint(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    altitude: (json['altitude'] as num?)?.toDouble() ?? 0.0,
    speedKmh: (json['speedKmh'] as num?)?.toDouble() ?? 0.0,
    accuracyMeters: (json['accuracyMeters'] as num?)?.toDouble() ?? 0.0,
    timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
  );
}

class RideRecord {
  final String id;
  final String bikeId;
  final DateTime startTimestamp;
  final DateTime endTimestamp;
  final double startLatitude;
  final double startLongitude;
  final double endLatitude;
  final double endLongitude;
  final String startLocationName;
  final String endLocationName;
  final double distanceKm;
  final int durationSeconds;
  final double avgSpeedKmh;
  final double topSpeedKmh;
  final String recordingType; // 'automatic' | 'manual'
  final List<GpsPoint> routePoints;
  final DateTime createdAt;

  RideRecord({
    required this.id,
    this.bikeId = 'duke160',
    required this.startTimestamp,
    required this.endTimestamp,
    this.startLatitude = 0.0,
    this.startLongitude = 0.0,
    this.endLatitude = 0.0,
    this.endLongitude = 0.0,
    this.startLocationName = '',
    this.endLocationName = '',
    required this.distanceKm,
    required this.durationSeconds,
    required this.avgSpeedKmh,
    required this.topSpeedKmh,
    this.recordingType = 'automatic',
    this.routePoints = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  // Backward-compatible & display helpers
  String get date => DateFormat('dd MMM yyyy').format(startTimestamp);
  String get startTimeStr => DateFormat('h:mm a').format(startTimestamp);
  String get endTimeStr => DateFormat('h:mm a').format(endTimestamp);
  
  String get durationStr {
    final mins = durationSeconds ~/ 60;
    final secs = durationSeconds % 60;
    if (mins >= 60) {
      final hours = mins ~/ 60;
      final remMins = mins % 60;
      return '${hours}h ${remMins}m';
    }
    return '${mins}m ${secs}s';
  }

  String get title {
    if (startLocationName.isNotEmpty && endLocationName.isNotEmpty) {
      return '$startLocationName → $endLocationName';
    } else if (startLocationName.isNotEmpty) {
      return startLocationName;
    }
    return '${DateFormat('EEEE').format(startTimestamp)} Ride';
  }

  double get avgSpeed => avgSpeedKmh;
  double get topSpeed => topSpeedKmh;

  Map<String, dynamic> toJson() => {
    'id': id,
    'bikeId': bikeId,
    'startTimestamp': startTimestamp.toIso8601String(),
    'endTimestamp': endTimestamp.toIso8601String(),
    'startLatitude': startLatitude,
    'startLongitude': startLongitude,
    'endLatitude': endLatitude,
    'endLongitude': endLongitude,
    'startLocationName': startLocationName,
    'endLocationName': endLocationName,
    'distanceKm': distanceKm,
    'durationSeconds': durationSeconds,
    'avgSpeedKmh': avgSpeedKmh,
    'topSpeedKmh': topSpeedKmh,
    'recordingType': recordingType,
    'routePoints': routePoints.map((p) => p.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory RideRecord.fromJson(Map<String, dynamic> json) => RideRecord(
    id: json['id'] as String? ?? 'ride-${DateTime.now().millisecondsSinceEpoch}',
    bikeId: json['bikeId'] as String? ?? 'duke160',
    startTimestamp: DateTime.tryParse(json['startTimestamp'] as String? ?? '') ?? DateTime.now(),
    endTimestamp: DateTime.tryParse(json['endTimestamp'] as String? ?? '') ?? DateTime.now(),
    startLatitude: (json['startLatitude'] as num?)?.toDouble() ?? 0.0,
    startLongitude: (json['startLongitude'] as num?)?.toDouble() ?? 0.0,
    endLatitude: (json['endLatitude'] as num?)?.toDouble() ?? 0.0,
    endLongitude: (json['endLongitude'] as num?)?.toDouble() ?? 0.0,
    startLocationName: json['startLocationName'] as String? ?? '',
    endLocationName: json['endLocationName'] as String? ?? '',
    distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
    durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
    avgSpeedKmh: (json['avgSpeedKmh'] as num?)?.toDouble() ?? 0.0,
    topSpeedKmh: (json['topSpeedKmh'] as num?)?.toDouble() ?? (json['maxSpeedKmh'] as num?)?.toDouble() ?? 0.0,
    recordingType: json['recordingType'] as String? ?? 'automatic',
    routePoints: (json['routePoints'] as List<dynamic>?)
        ?.map((p) => GpsPoint.fromJson(p as Map<String, dynamic>))
        .toList() ?? const [],
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
  );
}

class ServiceReminder {
  final String id;
  final String title;
  final int dueOdometer;
  final String status;
  final bool urgent;
  final double percentage;
  final int intervalKm;
  final int? intervalDays;
  final int? lastCompletedOdo;
  final DateTime? lastCompletedDate;
  final DateTime? nextDueDate;
  final String taskType;
  final bool isCompleted;
  final int? lastNotifiedOdo;
  final DateTime? lastNotifiedDate;

  ServiceReminder({
    required this.id,
    required this.title,
    required this.dueOdometer,
    required this.status,
    required this.urgent,
    required this.percentage,
    this.intervalKm = 5000,
    this.intervalDays,
    this.lastCompletedOdo,
    this.lastCompletedDate,
    this.nextDueDate,
    this.taskType = 'general_service',
    this.isCompleted = false,
    this.lastNotifiedOdo,
    this.lastNotifiedDate,
  });

  ServiceReminder copyWith({
    String? id,
    String? title,
    String? status,
    bool? urgent,
    double? percentage,
    int? dueOdometer,
    int? intervalKm,
    int? intervalDays,
    int? lastCompletedOdo,
    DateTime? lastCompletedDate,
    DateTime? nextDueDate,
    String? taskType,
    bool? isCompleted,
    int? lastNotifiedOdo,
    DateTime? lastNotifiedDate,
  }) {
    return ServiceReminder(
      id: id ?? this.id,
      title: title ?? this.title,
      dueOdometer: dueOdometer ?? this.dueOdometer,
      status: status ?? this.status,
      urgent: urgent ?? this.urgent,
      percentage: percentage ?? this.percentage,
      intervalKm: intervalKm ?? this.intervalKm,
      intervalDays: intervalDays ?? this.intervalDays,
      lastCompletedOdo: lastCompletedOdo ?? this.lastCompletedOdo,
      lastCompletedDate: lastCompletedDate ?? this.lastCompletedDate,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      taskType: taskType ?? this.taskType,
      isCompleted: isCompleted ?? this.isCompleted,
      lastNotifiedOdo: lastNotifiedOdo ?? this.lastNotifiedOdo,
      lastNotifiedDate: lastNotifiedDate ?? this.lastNotifiedDate,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'dueOdometer': dueOdometer,
    'status': status,
    'urgent': urgent,
    'percentage': percentage,
    'intervalKm': intervalKm,
    'intervalDays': intervalDays,
    'lastCompletedOdo': lastCompletedOdo,
    'lastCompletedDate': lastCompletedDate?.toIso8601String(),
    'nextDueDate': nextDueDate?.toIso8601String(),
    'taskType': taskType,
    'isCompleted': isCompleted,
    'lastNotifiedOdo': lastNotifiedOdo,
    'lastNotifiedDate': lastNotifiedDate?.toIso8601String(),
  };

  factory ServiceReminder.fromJson(Map<String, dynamic> json) => ServiceReminder(
    id: json['id']?.toString() ?? '',
    title: json['title']?.toString() ?? 'Service Reminder',
    dueOdometer: (json['dueOdometer'] as num?)?.toInt() ?? 15000,
    status: json['status']?.toString() ?? 'Pending',
    urgent: json['urgent'] as bool? ?? false,
    percentage: (json['percentage'] as num?)?.toDouble() ?? 0.0,
    intervalKm: (json['intervalKm'] as num?)?.toInt() ?? 5000,
    intervalDays: (json['intervalDays'] as num?)?.toInt(),
    lastCompletedOdo: (json['lastCompletedOdo'] as num?)?.toInt(),
    lastCompletedDate: json['lastCompletedDate'] != null
        ? DateTime.tryParse(json['lastCompletedDate'].toString())
        : null,
    nextDueDate: json['nextDueDate'] != null
        ? DateTime.tryParse(json['nextDueDate'].toString())
        : null,
    taskType: json['taskType']?.toString() ?? 'general_service',
    isCompleted: json['isCompleted'] as bool? ?? false,
    lastNotifiedOdo: (json['lastNotifiedOdo'] as num?)?.toInt(),
    lastNotifiedDate: json['lastNotifiedDate'] != null
        ? DateTime.tryParse(json['lastNotifiedDate'].toString())
        : null,
  );
}

class FuelEntry {
  final String id;
  final String bikeId;
  final double quantityLitres;
  final double totalAmount;
  final double pricePerLitre;
  final int odometerKm;
  final bool isFullTank;
  final String stationName;
  final String notes;
  final DateTime createdAt;
  final DateTime? updatedAt;

  // Real full-tank interval metrics computed dynamically
  final double? calculatedMileage;
  final int? previousFullTankOdo;
  final int? distanceTravelled;
  final double? fuelUsedInInterval;

  FuelEntry({
    required this.id,
    required this.bikeId,
    required this.quantityLitres,
    required this.totalAmount,
    required this.pricePerLitre,
    required this.odometerKm,
    required this.isFullTank,
    this.stationName = '',
    this.notes = '',
    required this.createdAt,
    this.updatedAt,
    this.calculatedMileage,
    this.previousFullTankOdo,
    this.distanceTravelled,
    this.fuelUsedInInterval,
  });

  // Backward compatibility getters
  double get litres => quantityLitres;
  double get cost => totalAmount;
  int get odometer => odometerKm;
  double get mileage => calculatedMileage ?? 0.0;

  String get date {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[createdAt.month - 1];
    return '${createdAt.day} $m ${createdAt.year}';
  }

  FuelEntry copyWith({
    String? id,
    String? bikeId,
    double? quantityLitres,
    double? totalAmount,
    double? pricePerLitre,
    int? odometerKm,
    bool? isFullTank,
    String? stationName,
    String? notes,
    DateTime? createdAt,
    DateTime? updatedAt,
    double? calculatedMileage,
    int? previousFullTankOdo,
    int? distanceTravelled,
    double? fuelUsedInInterval,
  }) {
    return FuelEntry(
      id: id ?? this.id,
      bikeId: bikeId ?? this.bikeId,
      quantityLitres: quantityLitres ?? this.quantityLitres,
      totalAmount: totalAmount ?? this.totalAmount,
      pricePerLitre: pricePerLitre ?? this.pricePerLitre,
      odometerKm: odometerKm ?? this.odometerKm,
      isFullTank: isFullTank ?? this.isFullTank,
      stationName: stationName ?? this.stationName,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      calculatedMileage: calculatedMileage ?? this.calculatedMileage,
      previousFullTankOdo: previousFullTankOdo ?? this.previousFullTankOdo,
      distanceTravelled: distanceTravelled ?? this.distanceTravelled,
      fuelUsedInInterval: fuelUsedInInterval ?? this.fuelUsedInInterval,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'bikeId': bikeId,
      'quantityLitres': quantityLitres,
      'totalAmount': totalAmount,
      'pricePerLitre': pricePerLitre,
      'odometerKm': odometerKm,
      'isFullTank': isFullTank,
      'stationName': stationName,
      'notes': notes,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory FuelEntry.fromJson(Map<String, dynamic> json) {
    final qty = (json['quantityLitres'] as num?)?.toDouble() ?? (json['litres'] as num?)?.toDouble() ?? 0.0;
    final amt = (json['totalAmount'] as num?)?.toDouble() ?? (json['cost'] as num?)?.toDouble() ?? 0.0;
    final ppl = (json['pricePerLitre'] as num?)?.toDouble() ?? (qty > 0 ? amt / qty : 0.0);
    return FuelEntry(
      id: json['id']?.toString() ?? '',
      bikeId: json['bikeId']?.toString() ?? 'bike-1',
      quantityLitres: qty,
      totalAmount: amt,
      pricePerLitre: ppl,
      odometerKm: (json['odometerKm'] as num?)?.toInt() ?? (json['odometer'] as num?)?.toInt() ?? 0,
      isFullTank: json['isFullTank'] as bool? ?? true,
      stationName: json['stationName']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
    );
  }
}

class ExpenseEntry {
  final String id;
  final String bikeId;
  final String category;
  final double amount;
  final int odometerKm;
  final String description;
  final String vendor;
  final DateTime createdAt;
  final DateTime? updatedAt;

  ExpenseEntry({
    required this.id,
    required this.bikeId,
    required this.category,
    required this.amount,
    required this.odometerKm,
    this.description = '',
    this.vendor = '',
    required this.createdAt,
    this.updatedAt,
  });

  String get date {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[createdAt.month - 1];
    return '${createdAt.day} $m ${createdAt.year}';
  }

  ExpenseEntry copyWith({
    String? id,
    String? bikeId,
    String? category,
    double? amount,
    int? odometerKm,
    String? description,
    String? vendor,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ExpenseEntry(
      id: id ?? this.id,
      bikeId: bikeId ?? this.bikeId,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      odometerKm: odometerKm ?? this.odometerKm,
      description: description ?? this.description,
      vendor: vendor ?? this.vendor,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'bikeId': bikeId,
      'category': category,
      'amount': amount,
      'odometerKm': odometerKm,
      'description': description,
      'vendor': vendor,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  factory ExpenseEntry.fromJson(Map<String, dynamic> json) {
    return ExpenseEntry(
      id: json['id']?.toString() ?? '',
      bikeId: json['bikeId']?.toString() ?? 'bike-1',
      category: json['category']?.toString() ?? 'Other',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      odometerKm: (json['odometerKm'] as num?)?.toInt() ?? 0,
      description: json['description']?.toString() ?? '',
      vendor: json['vendor']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
    );
  }
}

class MaintenanceEntry {
  final String id;
  final String bikeId;
  final String maintenanceType;
  final double amount;
  final int odometerKm;
  final DateTime date;
  final String serviceCenter;
  final String description;
  final int? nextServiceOdo;
  final DateTime createdAt;
  final DateTime? updatedAt;

  MaintenanceEntry({
    required this.id,
    required this.bikeId,
    required this.maintenanceType,
    required this.amount,
    required this.odometerKm,
    required this.date,
    this.serviceCenter = '',
    this.description = '',
    this.nextServiceOdo,
    required this.createdAt,
    this.updatedAt,
  });

  String get dateStr {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[date.month - 1];
    return '${date.day} $m ${date.year}';
  }

  MaintenanceEntry copyWith({
    String? id,
    String? bikeId,
    String? maintenanceType,
    double? amount,
    int? odometerKm,
    DateTime? date,
    String? serviceCenter,
    String? description,
    int? nextServiceOdo,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return MaintenanceEntry(
      id: id ?? this.id,
      bikeId: bikeId ?? this.bikeId,
      maintenanceType: maintenanceType ?? this.maintenanceType,
      amount: amount ?? this.amount,
      odometerKm: odometerKm ?? this.odometerKm,
      date: date ?? this.date,
      serviceCenter: serviceCenter ?? this.serviceCenter,
      description: description ?? this.description,
      nextServiceOdo: nextServiceOdo ?? this.nextServiceOdo,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'bikeId': bikeId,
    'maintenanceType': maintenanceType,
    'amount': amount,
    'odometerKm': odometerKm,
    'date': date.toIso8601String(),
    'serviceCenter': serviceCenter,
    'description': description,
    'nextServiceOdo': nextServiceOdo,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory MaintenanceEntry.fromJson(Map<String, dynamic> json) => MaintenanceEntry(
    id: json['id']?.toString() ?? '',
    bikeId: json['bikeId']?.toString() ?? 'bike-1',
    maintenanceType: json['maintenanceType']?.toString() ?? 'General Service',
    amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
    odometerKm: (json['odometerKm'] as num?)?.toInt() ?? 0,
    date: json['date'] != null
        ? DateTime.tryParse(json['date'].toString()) ?? DateTime.now()
        : DateTime.now(),
    serviceCenter: json['serviceCenter']?.toString() ?? '',
    description: json['description']?.toString() ?? '',
    nextServiceOdo: (json['nextServiceOdo'] as num?)?.toInt(),
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
        : DateTime.now(),
    updatedAt: json['updatedAt'] != null ? DateTime.tryParse(json['updatedAt'].toString()) : null,
  );
}

class NavStep {
  final String destination;
  final int distanceMeters;
  final String turnInstruction;
  final String roadName;

  NavStep({
    required this.destination,
    required this.distanceMeters,
    required this.turnInstruction,
    required this.roadName,
  });

  NavStep copyWith({
    String? destination,
    int? distanceMeters,
    String? turnInstruction,
    String? roadName,
  }) {
    return NavStep(
      destination: destination ?? this.destination,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      turnInstruction: turnInstruction ?? this.turnInstruction,
      roadName: roadName ?? this.roadName,
    );
  }
}

// ============================================================================
// APP NOTIFICATIONS MODEL
// ============================================================================
enum NotificationCategory {
  maintenance,
  bluetooth,
  ride,
  system,
}

class AppNotification {
  final String id;
  final String title;
  final String message;
  final DateTime timestamp;
  final bool isRead;
  final NotificationCategory category;
  final String? actionPayload;

  const AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.timestamp,
    this.isRead = false,
    this.category = NotificationCategory.system,
    this.actionPayload,
  });

  AppNotification copyWith({
    String? id,
    String? title,
    String? message,
    DateTime? timestamp,
    bool? isRead,
    NotificationCategory? category,
    String? actionPayload,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      category: category ?? this.category,
      actionPayload: actionPayload ?? this.actionPayload,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'message': message,
    'timestamp': timestamp.toIso8601String(),
    'isRead': isRead,
    'category': category.name,
    'actionPayload': actionPayload,
  };

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    message: json['message'] as String? ?? '',
    timestamp: json['timestamp'] != null
        ? DateTime.tryParse(json['timestamp'] as String) ?? DateTime.now()
        : DateTime.now(),
    isRead: json['isRead'] as bool? ?? false,
    category: NotificationCategory.values.firstWhere(
      (c) => c.name == (json['category'] as String?),
      orElse: () => NotificationCategory.system,
    ),
    actionPayload: json['actionPayload'] as String?,
  );
}
