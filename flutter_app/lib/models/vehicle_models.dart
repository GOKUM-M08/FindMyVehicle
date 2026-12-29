/// Strongly typed Phase 1 data models. Nullable fields stay null when
/// the GPS tracker does not send them so the UI honestly displays "Not available".
class Vehicle {
  final String id;
  final String name;
  final String? regNumber;
  final String? makeModel;
  final String fuelType;
  final double? mileageKmpl;
  final String? city;
  final String? imei;

  const Vehicle({
    required this.id,
    required this.name,
    this.regNumber,
    this.makeModel,
    this.fuelType = 'petrol',
    this.mileageKmpl,
    this.city,
    this.imei,
  });

  bool get isLinked => imei != null && imei!.trim().isNotEmpty;

  factory Vehicle.fromJson(Map<String, dynamic> json) => Vehicle(
        id: json['id'].toString(),
        name: (json['name'] ?? 'Vehicle').toString(),
        regNumber: json['reg_number']?.toString(),
        makeModel: json['make_model']?.toString(),
        fuelType: (json['fuel_type'] ?? 'petrol').toString(),
        mileageKmpl: (json['mileage_kmpl'] as num?)?.toDouble(),
        city: json['city']?.toString(),
        imei: json['imei']?.toString(),
      );
}

class VehicleLiveState {
  final String vehicleId;
  final bool linked;
  final bool isLive;
  final String status; // moving | idle | parked | offline | not_linked
  final double? latitude;
  final double? longitude;
  final double? speedKmh;
  final double? course;
  final bool? ignition;
  final double? batteryV;
  final double? fuelPct;
  final String? fixTime;

  const VehicleLiveState({
    required this.vehicleId,
    required this.linked,
    required this.isLive,
    required this.status,
    this.latitude,
    this.longitude,
    this.speedKmh,
    this.course,
    this.ignition,
    this.batteryV,
    this.fuelPct,
    this.fixTime,
  });

  factory VehicleLiveState.fromJson(Map<String, dynamic> json) => VehicleLiveState(
        vehicleId: json['vehicle_id'].toString(),
        linked: json['linked'] == true,
        isLive: json['is_live'] == true,
        status: (json['status'] ?? 'offline').toString(),
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        speedKmh: (json['speed_kmh'] as num?)?.toDouble(),
        course: (json['course'] as num?)?.toDouble(),
        ignition: json['ignition'] is bool ? json['ignition'] as bool : null,
        batteryV: (json['battery_v'] as num?)?.toDouble(),
        fuelPct: (json['fuel_pct'] as num?)?.toDouble(),
        fixTime: json['fix_time']?.toString(),
      );

  bool get hasCoordinates => latitude != null && longitude != null;
}

class TodaySummary {
  final int tripCount;
  final double distanceKm;
  final double? fuelCostEstimate;
  final int? alertsCount;
  final String? nextRenewal;

  const TodaySummary({
    required this.tripCount,
    required this.distanceKm,
    this.fuelCostEstimate,
    this.alertsCount,
    this.nextRenewal,
  });

  factory TodaySummary.fromJson(Map<String, dynamic> json) => TodaySummary(
        tripCount: (json['trip_count'] as num?)?.toInt() ?? 0,
        distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
        fuelCostEstimate: (json['fuel_cost_estimate'] as num?)?.toDouble(),
        alertsCount: (json['alerts_count'] as num?)?.toInt(),
        nextRenewal: json['next_renewal']?.toString(),
      );
}

class TripRecord {
  final String id;
  final String vehicleId;
  final String startedAt;
  final String? endedAt;
  final bool isActive;
  final double distanceKm;
  final int durationSec;
  final double? avgSpeedKmh;
  final double? maxSpeedKmh;

  const TripRecord({
    required this.id,
    required this.vehicleId,
    required this.startedAt,
    this.endedAt,
    required this.isActive,
    required this.distanceKm,
    required this.durationSec,
    this.avgSpeedKmh,
    this.maxSpeedKmh,
  });

  factory TripRecord.fromJson(Map<String, dynamic> json) => TripRecord(
        id: json['id'].toString(),
        vehicleId: json['vehicle_id'].toString(),
        startedAt: (json['started_at'] ?? '').toString(),
        endedAt: json['ended_at']?.toString(),
        isActive: json['is_active'] == true,
        distanceKm: (json['distance_km'] as num?)?.toDouble() ?? 0.0,
        durationSec: (json['duration_sec'] as num?)?.toInt() ?? 0,
        avgSpeedKmh: (json['avg_speed_kmh'] as num?)?.toDouble(),
        maxSpeedKmh: (json['max_speed_kmh'] as num?)?.toDouble(),
      );
}

class LocationPoint {
  final double latitude;
  final double longitude;
  final double speedKmh;
  final String recordedAt;

  const LocationPoint({
    required this.latitude,
    required this.longitude,
    required this.speedKmh,
    required this.recordedAt,
  });

  factory LocationPoint.fromJson(Map<String, dynamic> json) => LocationPoint(
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        speedKmh: (json['speed_kmh'] as num?)?.toDouble() ?? 0.0,
        recordedAt: (json['recorded_at'] ?? '').toString(),
      );
}
