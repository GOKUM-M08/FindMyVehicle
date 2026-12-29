import '../models/phase_models.dart';
import 'api_client.dart';

/// Typed API methods for Phases 2–5 endpoints.
class PhaseApi {
  final ApiClient api;
  const PhaseApi(this.api);

  // --- Phase 2: Safety ---
  Future<List<GeofenceItem>> listGeofences(String vid) async {
    final res = await api.get('/api/vehicles/$vid/geofences');
    return ((res['geofences'] as List?) ?? [])
        .map((e) => GeofenceItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createGeofence(String vid, Map<String, dynamic> body) async {
    await api.post('/api/vehicles/$vid/geofences', body: body);
  }

  Future<void> deleteGeofence(String vid, String gid) async {
    await api.delete('/api/vehicles/$vid/geofences/$gid');
  }

  Future<AlertPrefs> getAlertPrefs(String vid) async {
    final res = await api.get('/api/vehicles/$vid/alert-preferences');
    return AlertPrefs.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<AlertPrefs> updateAlertPrefs(String vid, Map<String, dynamic> body) async {
    final res = await api.put('/api/vehicles/$vid/alert-preferences', body: body);
    return AlertPrefs.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<List<AlertItem>> listAlerts(String vid) async {
    final res = await api.get('/api/vehicles/$vid/alerts');
    return ((res['alerts'] as List?) ?? [])
        .map((e) => AlertItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> markAlertRead(String vid, String aid) async {
    await api.post('/api/vehicles/$vid/alerts/$aid/read');
  }

  Future<void> markAllAlertsRead(String vid) async {
    await api.post('/api/vehicles/$vid/alerts/read-all');
  }

  Future<List<TrustedContact>> listContacts(String vid) async {
    final res = await api.get('/api/vehicles/$vid/contacts');
    return ((res['contacts'] as List?) ?? [])
        .map((e) => TrustedContact.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> inviteContact(String vid, Map<String, dynamic> body) async {
    await api.post('/api/vehicles/$vid/contacts', body: body);
  }

  Future<void> revokeContact(String vid, String cid) async {
    await api.delete('/api/vehicles/$vid/contacts/$cid');
  }

  Future<List<Map<String, dynamic>>> listMyInvites() async {
    final res = await api.get('/api/contacts/invites');
    return ((res['invites'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> respondInvite(String cid, String decision) async {
    await api.post('/api/contacts/invites/$cid/respond', body: {'decision': decision});
  }

  Future<List<AlertItem>> listSharedAlerts() async {
    final res = await api.get('/api/contacts/alerts');
    return ((res['alerts'] as List?) ?? [])
        .map((e) => AlertItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // --- Phase 3: Ownership ---
  Future<FuelPriceInfo> getFuelPrice(String vid) async {
    final res = await api.get('/api/vehicles/$vid/fuel-price');
    return FuelPriceInfo.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<FuelEstimateInfo> getFuelEstimate(String vid) async {
    final res = await api.get('/api/vehicles/$vid/fuel-estimate');
    return FuelEstimateInfo.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<List<FuelLogItem>> listFuelLogs(String vid) async {
    final res = await api.get('/api/vehicles/$vid/fuel-logs');
    return ((res['logs'] as List?) ?? [])
        .map((e) => FuelLogItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createFuelLog(String vid, Map<String, dynamic> body) async {
    await api.post('/api/vehicles/$vid/fuel-logs', body: body);
  }

  Future<void> deleteFuelLog(String vid, String logId) async {
    await api.delete('/api/vehicles/$vid/fuel-logs/$logId');
  }

  Future<List<VehicleDocument>> listDocuments(String vid) async {
    final res = await api.get('/api/vehicles/$vid/documents');
    return ((res['documents'] as List?) ?? [])
        .map((e) => VehicleDocument.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createDocument(String vid, Map<String, dynamic> body) async {
    await api.post('/api/vehicles/$vid/documents', body: body);
  }

  Future<void> deleteDocument(String vid, String docId) async {
    await api.delete('/api/vehicles/$vid/documents/$docId');
  }

  Future<List<MaintenanceItem>> listMaintenance(String vid) async {
    final res = await api.get('/api/vehicles/$vid/maintenance');
    return ((res['reminders'] as List?) ?? [])
        .map((e) => MaintenanceItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createMaintenance(String vid, Map<String, dynamic> body) async {
    await api.post('/api/vehicles/$vid/maintenance', body: body);
  }

  Future<void> toggleMaintenance(String vid, String remId, bool done) async {
    await api.patch('/api/vehicles/$vid/maintenance/$remId', body: {'is_done': done});
  }

  Future<void> deleteMaintenance(String vid, String remId) async {
    await api.delete('/api/vehicles/$vid/maintenance/$remId');
  }

  // --- Phase 4: Smart, Support & Account ---
  Future<Map<String, dynamic>> getAssistantSummary(String vid) async {
    final res = await api.get('/api/vehicles/$vid/assistant-summary');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<DrivingRiskInfo> getDrivingRisk(String vid) async {
    final res = await api.get('/api/vehicles/$vid/driving-risk');
    return DrivingRiskInfo.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<List<Map<String, dynamic>>> getFaqs() async {
    final res = await api.get('/api/support/faq');
    return ((res['faqs'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<List<SupportTicket>> listTickets() async {
    final res = await api.get('/api/support/tickets');
    return ((res['tickets'] as List?) ?? [])
        .map((e) => SupportTicket.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> createTicket({String? vehicleId, required String subject, required String message}) async {
    await api.post('/api/support/tickets', body: {
      'vehicle_id': ?vehicleId,
      'subject': subject,
      'message': message,
    });
  }

  Future<Map<String, dynamic>> exportAccount() async {
    final res = await api.get('/api/account/export');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> deleteAccount() async {
    await api.delete('/api/account', body: {'confirm_text': 'DELETE'});
  }

  // --- Phase 5: Engine control ---
  Future<Map<String, dynamic>> getEngineStatus(String vid) async {
    final res = await api.get('/api/vehicles/$vid/engine/status');
    return Map<String, dynamic>.from(res as Map);
  }

  Future<EngineCommandItem> sendEngineAction(String vid, String action) async {
    final res = await api.post(
      '/api/vehicles/$vid/engine/$action',
      body: {'confirmed': true, 'password_reverified': true},
    );
    return EngineCommandItem.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
