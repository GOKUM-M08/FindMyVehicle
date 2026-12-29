// Strongly typed models for Phases 2–5 (nullable fields stay null — never faked).

class GeofenceItem {
  final String id;
  final String name;
  final double centerLat;
  final double centerLon;
  final int radiusM;
  final bool alertOnEnter;
  final bool alertOnExit;
  final bool isActive;

  const GeofenceItem({
    required this.id,
    required this.name,
    required this.centerLat,
    required this.centerLon,
    required this.radiusM,
    required this.alertOnEnter,
    required this.alertOnExit,
    required this.isActive,
  });

  factory GeofenceItem.fromJson(Map<String, dynamic> j) => GeofenceItem(
        id: j['id'].toString(),
        name: (j['name'] ?? 'Zone').toString(),
        centerLat: (j['center_lat'] as num).toDouble(),
        centerLon: (j['center_lon'] as num).toDouble(),
        radiusM: (j['radius_m'] as num?)?.toInt() ?? 300,
        alertOnEnter: j['alert_on_enter'] != false,
        alertOnExit: j['alert_on_exit'] != false,
        isActive: j['is_active'] != false,
      );
}

class AlertItem {
  final String id;
  final String type;
  final String severity;
  final String titleEn;
  final String titleTa;
  final String bodyEn;
  final String bodyTa;
  final Map<String, dynamic> data;
  final bool isRead;
  final String createdAt;

  const AlertItem({
    required this.id,
    required this.type,
    required this.severity,
    required this.titleEn,
    required this.titleTa,
    required this.bodyEn,
    required this.bodyTa,
    required this.data,
    required this.isRead,
    required this.createdAt,
  });

  factory AlertItem.fromJson(Map<String, dynamic> j) => AlertItem(
        id: j['id'].toString(),
        type: (j['type'] ?? 'info').toString(),
        severity: (j['severity'] ?? 'info').toString(),
        titleEn: (j['title_en'] ?? 'Alert').toString(),
        titleTa: (j['title_ta'] ?? 'எச்சரிக்கை').toString(),
        bodyEn: (j['body_en'] ?? '').toString(),
        bodyTa: (j['body_ta'] ?? '').toString(),
        data: Map<String, dynamic>.from((j['data'] ?? j['snapshot'] ?? {}) as Map),
        isRead: j['is_read'] == true,
        createdAt: (j['created_at'] ?? '').toString(),
      );

  double? get lat => (data['lat'] as num?)?.toDouble();
  double? get lon => (data['lon'] as num?)?.toDouble();
}

class AlertPrefs {
  final double overspeedLimitKmh;
  final bool overspeedEnabled;
  final bool theftAlertEnabled;
  final bool tamperAlertEnabled;
  final bool drivingAlertsEnabled;
  final bool nightGuardEnabled;
  final int nightStartHour;
  final int nightEndHour;

  const AlertPrefs({
    this.overspeedLimitKmh = 80,
    this.overspeedEnabled = true,
    this.theftAlertEnabled = true,
    this.tamperAlertEnabled = true,
    this.drivingAlertsEnabled = false,
    this.nightGuardEnabled = false,
    this.nightStartHour = 23,
    this.nightEndHour = 5,
  });

  factory AlertPrefs.fromJson(Map<String, dynamic> j) => AlertPrefs(
        overspeedLimitKmh: (j['overspeed_limit_kmh'] as num?)?.toDouble() ?? 80,
        overspeedEnabled: j['overspeed_enabled'] != false,
        theftAlertEnabled: j['theft_alert_enabled'] != false,
        tamperAlertEnabled: j['tamper_alert_enabled'] != false,
        drivingAlertsEnabled: j['driving_alerts_enabled'] == true,
        nightGuardEnabled: j['night_guard_enabled'] == true,
        nightStartHour: (j['night_start_hour'] as num?)?.toInt() ?? 23,
        nightEndHour: (j['night_end_hour'] as num?)?.toInt() ?? 5,
      );
}

class TrustedContact {
  final String id;
  final String contactEmail;
  final String? contactName;
  final String status;
  final List<String> alertTypes;

  const TrustedContact({
    required this.id,
    required this.contactEmail,
    this.contactName,
    required this.status,
    required this.alertTypes,
  });

  factory TrustedContact.fromJson(Map<String, dynamic> j) => TrustedContact(
        id: j['id'].toString(),
        contactEmail: (j['contact_email'] ?? '').toString(),
        contactName: j['contact_name']?.toString(),
        status: (j['status'] ?? 'pending').toString(),
        alertTypes: ((j['alert_types'] as List?) ?? []).map((e) => e.toString()).toList(),
      );
}

class FuelPriceInfo {
  final bool available;
  final String? city;
  final double? petrolPrice;
  final double? dieselPrice;
  final String? priceDate;
  final bool isStale;

  const FuelPriceInfo({
    required this.available,
    this.city,
    this.petrolPrice,
    this.dieselPrice,
    this.priceDate,
    this.isStale = false,
  });

  factory FuelPriceInfo.fromJson(Map<String, dynamic> j) => FuelPriceInfo(
        available: j['available'] == true,
        city: j['city']?.toString(),
        petrolPrice: (j['petrol_price'] as num?)?.toDouble(),
        dieselPrice: (j['diesel_price'] as num?)?.toDouble(),
        priceDate: j['price_date']?.toString(),
        isStale: j['is_stale'] == true,
      );
}

class FuelEstimateInfo {
  final bool available;
  final double todayDistanceKm;
  final double? todayEstimateInr;
  final String? priceDate;

  const FuelEstimateInfo({
    required this.available,
    required this.todayDistanceKm,
    this.todayEstimateInr,
    this.priceDate,
  });

  factory FuelEstimateInfo.fromJson(Map<String, dynamic> j) => FuelEstimateInfo(
        available: j['available'] == true,
        todayDistanceKm: (j['today_distance_km'] as num?)?.toDouble() ?? 0,
        todayEstimateInr: (j['today_estimate_inr'] as num?)?.toDouble(),
        priceDate: j['price_date']?.toString(),
      );
}

class FuelLogItem {
  final String id;
  final String fuelType;
  final double litres;
  final double pricePerLitre;
  final double totalCost;
  final String loggedAt;

  const FuelLogItem({
    required this.id,
    required this.fuelType,
    required this.litres,
    required this.pricePerLitre,
    required this.totalCost,
    required this.loggedAt,
  });

  factory FuelLogItem.fromJson(Map<String, dynamic> j) => FuelLogItem(
        id: j['id'].toString(),
        fuelType: (j['fuel_type'] ?? 'petrol').toString(),
        litres: (j['litres'] as num?)?.toDouble() ?? 0,
        pricePerLitre: (j['price_per_litre'] as num?)?.toDouble() ?? 0,
        totalCost: (j['total_cost'] as num?)?.toDouble() ?? 0,
        loggedAt: (j['logged_at'] ?? '').toString(),
      );
}

class VehicleDocument {
  final String id;
  final String docType;
  final String? docNumber;
  final String expiryDate;
  final int daysLeft;
  final String status; // expired | due_soon | valid

  const VehicleDocument({
    required this.id,
    required this.docType,
    this.docNumber,
    required this.expiryDate,
    required this.daysLeft,
    required this.status,
  });

  factory VehicleDocument.fromJson(Map<String, dynamic> j) => VehicleDocument(
        id: j['id'].toString(),
        docType: (j['doc_type'] ?? 'other').toString(),
        docNumber: j['doc_number']?.toString(),
        expiryDate: (j['expiry_date'] ?? '').toString(),
        daysLeft: (j['days_left'] as num?)?.toInt() ?? 0,
        status: (j['status'] ?? 'valid').toString(),
      );
}

class MaintenanceItem {
  final String id;
  final String category;
  final String title;
  final String? dueDate;
  final double? dueOdometerKm;
  final bool isDone;

  const MaintenanceItem({
    required this.id,
    required this.category,
    required this.title,
    this.dueDate,
    this.dueOdometerKm,
    required this.isDone,
  });

  factory MaintenanceItem.fromJson(Map<String, dynamic> j) => MaintenanceItem(
        id: j['id'].toString(),
        category: (j['category'] ?? 'custom').toString(),
        title: (j['title'] ?? '').toString(),
        dueDate: j['due_date']?.toString(),
        dueOdometerKm: (j['due_odometer_km'] as num?)?.toDouble(),
        isDone: j['is_done'] == true,
      );
}

class DrivingRiskInfo {
  final String level;
  final int overspeedEvents;
  final int harshBrakingEvents;
  final int suddenAccelEvents;
  final String messageEn;
  final String messageTa;
  final String disclaimerEn;
  final String disclaimerTa;

  const DrivingRiskInfo({
    required this.level,
    required this.overspeedEvents,
    required this.harshBrakingEvents,
    required this.suddenAccelEvents,
    required this.messageEn,
    required this.messageTa,
    required this.disclaimerEn,
    required this.disclaimerTa,
  });

  factory DrivingRiskInfo.fromJson(Map<String, dynamic> j) => DrivingRiskInfo(
        level: (j['level'] ?? 'low').toString(),
        overspeedEvents: (j['overspeed_events'] as num?)?.toInt() ?? 0,
        harshBrakingEvents: (j['harsh_braking_events'] as num?)?.toInt() ?? 0,
        suddenAccelEvents: (j['sudden_accel_events'] as num?)?.toInt() ?? 0,
        messageEn: (j['message_en'] ?? '').toString(),
        messageTa: (j['message_ta'] ?? '').toString(),
        disclaimerEn: (j['disclaimer_en'] ?? '').toString(),
        disclaimerTa: (j['disclaimer_ta'] ?? '').toString(),
      );
}

class SupportTicket {
  final String id;
  final String subject;
  final String message;
  final String status;
  final String createdAt;

  const SupportTicket({
    required this.id,
    required this.subject,
    required this.message,
    required this.status,
    required this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> j) => SupportTicket(
        id: j['id'].toString(),
        subject: (j['subject'] ?? '').toString(),
        message: (j['message'] ?? '').toString(),
        status: (j['status'] ?? 'open').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
      );
}

class EngineCommandItem {
  final String id;
  final String action;
  final String status;
  final String? refusalReason;
  final String? trackerReply;
  final bool isSimulation;
  final String requestedAt;

  const EngineCommandItem({
    required this.id,
    required this.action,
    required this.status,
    this.refusalReason,
    this.trackerReply,
    required this.isSimulation,
    required this.requestedAt,
  });

  factory EngineCommandItem.fromJson(Map<String, dynamic> j) => EngineCommandItem(
        id: j['id'].toString(),
        action: (j['action'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        refusalReason: j['refusal_reason']?.toString(),
        trackerReply: j['tracker_reply']?.toString(),
        isSimulation: j['is_simulation'] == true,
        requestedAt: (j['requested_at'] ?? '').toString(),
      );
}
