import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config/app_config.dart';
import '../models/phase_models.dart';
import '../models/vehicle_models.dart';
import 'api_client.dart';

/// Main app state controller driving real Supabase Auth and Phase 1 FastAPI calls.
class AppController extends ChangeNotifier {
  final ApiClient api;
  Timer? _pollTimer;

  bool _authReady = false;
  bool _isAuthenticated = false;
  String? _accessToken;
  String? _userEmail;
  String? _userName;

  bool _loading = false;
  bool _isOffline = false;
  String? _errorMessage;

  List<Vehicle> _vehicles = [];
  String? _selectedVehicleId;
  VehicleLiveState? _liveState;
  Map<String, VehicleLiveState> _liveStatesByVehicle = {};
  TodaySummary? _todaySummary;
  List<TripRecord> _trips = [];
  List<GeofenceItem> _selectedGeofences = [];

  AppController({ApiClient? apiClient}) : api = apiClient ?? ApiClient() {
    api.tokenGetter = () => _accessToken;
    api.onUnauthorized = () {
      _isAuthenticated = false;
      _accessToken = null;
      _stopPolling();
      notifyListeners();
    };
  }

  bool get authReady => _authReady;
  bool get isAuthenticated => _isAuthenticated;
  String? get userEmail => _userEmail;
  String? get userName => _userName;
  bool get loading => _loading;
  bool get isOffline => _isOffline;
  String? get errorMessage => _errorMessage;
  List<Vehicle> get vehicles => List.unmodifiable(_vehicles);
  VehicleLiveState? get liveState => _liveState;
  Map<String, VehicleLiveState> get liveStatesByVehicle =>
      Map.unmodifiable(_liveStatesByVehicle);
  TodaySummary? get todaySummary => _todaySummary;
  List<TripRecord> get trips => List.unmodifiable(_trips);
  List<GeofenceItem> get selectedGeofences => List.unmodifiable(_selectedGeofences);

  Vehicle? get selectedVehicle {
    if (_vehicles.isEmpty) return null;
    for (final v in _vehicles) {
      if (v.id == _selectedVehicleId) return v;
    }
    return _vehicles.first;
  }

  Future<void> initialize() async {
    if (AppConfig.isSupabaseConfigured) {
      try {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabaseAnonKey,
        );
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null) {
          _applySession(session);
          await refreshAll();
          _startPolling();
        }
        Supabase.instance.client.auth.onAuthStateChange.listen((data) {
          final s = data.session;
          if (s != null) {
            _applySession(s);
            refreshAll();
            _startPolling();
          } else {
            _clearSession();
          }
          notifyListeners();
        });
      } catch (e) {
        _errorMessage = e.toString();
      }
    }
    _authReady = true;
    notifyListeners();
  }

  void _applySession(Session session) {
    _isAuthenticated = true;
    _accessToken = session.accessToken;
    _userEmail = session.user.email;
    _userName = session.user.userMetadata?['full_name']?.toString();
  }

  void _clearSession() {
    _isAuthenticated = false;
    _accessToken = null;
    _userEmail = null;
    _userName = null;
    _vehicles = [];
    _selectedVehicleId = null;
    _liveState = null;
    _liveStatesByVehicle = {};
    _todaySummary = null;
    _trips = [];
    _selectedGeofences = [];
    _stopPolling();
  }

  Future<String?> signIn(String email, String password) async {
    if (!AppConfig.isSupabaseConfigured) {
      return 'Supabase is not configured yet.';
    }
    try {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (res.session != null) {
        _applySession(res.session!);
        notifyListeners();
        await refreshAll();
        _startPolling();
      }
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> signUp(String fullName, String email, String password) async {
    if (!AppConfig.isSupabaseConfigured) {
      return 'Supabase is not configured yet.';
    }
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim()},
      );
      if (res.session != null) {
        _applySession(res.session!);
        notifyListeners();
        await refreshAll();
        _startPolling();
        return null;
      }
      return 'Account created. Please check your email to verify, then sign in.';
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> signOut() async {
    if (AppConfig.isSupabaseConfigured) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
    }
    _clearSession();
    notifyListeners();
  }

  void _startPolling() {
    _stopPolling();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_isAuthenticated && selectedVehicle != null) {
        refreshLiveOnly();
      }
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> selectVehicle(String vehicleId) async {
    if (_selectedVehicleId == vehicleId) return;
    _selectedVehicleId = vehicleId;
    _liveState = null;
    _todaySummary = null;
    _trips = [];
    _selectedGeofences = [];
    notifyListeners();
    await refreshVehicleDetails();
  }

  Future<void> refreshAll() async {
    if (!_isAuthenticated) return;
    _loading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = await api.get('/api/vehicles/');
      final list = (data['vehicles'] as List? ?? [])
          .map((e) => Vehicle.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      _vehicles = list;
      final validIds = list.map((v) => v.id).toSet();
      _liveStatesByVehicle.removeWhere((id, _) => !validIds.contains(id));
      _isOffline = false;
      if (_vehicles.isNotEmpty) {
        if (_selectedVehicleId == null || !_vehicles.any((v) => v.id == _selectedVehicleId)) {
          _selectedVehicleId = _vehicles.first.id;
        }
        await refreshVehicleDetails(silent: true);
        await refreshAllLiveStates(notify: false);
      } else {
        _liveState = null;
        _liveStatesByVehicle = {};
        _todaySummary = null;
        _trips = [];
      }
    } on ApiException catch (e) {
      _isOffline = e.kind == ApiExceptionKind.network || e.kind == ApiExceptionKind.timeout;
      _errorMessage = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshVehicleDetails({bool silent = false}) async {
    final v = selectedVehicle;
    if (v == null || !_isAuthenticated) return;
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      final liveJson = await api.get('/api/vehicles/${v.id}/live');
      final summaryJson = await api.get('/api/vehicles/${v.id}/summary');
      final tripsJson = await api.get('/api/vehicles/${v.id}/trips');

      final liveParsed = VehicleLiveState.fromJson(Map<String, dynamic>.from(liveJson as Map));
      _liveState = liveParsed;
      _liveStatesByVehicle[v.id] = liveParsed;
      _todaySummary = TodaySummary.fromJson(Map<String, dynamic>.from(summaryJson as Map));
      _trips = (tripsJson['trips'] as List? ?? [])
          .map((e) => TripRecord.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      try {
        final gfJson = await api.get('/api/vehicles/${v.id}/geofences');
        _selectedGeofences = ((gfJson['geofences'] as List?) ?? [])
            .map((e) => GeofenceItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        // Keep previously loaded zones if geofences endpoint fails temporarily.
      }
      _isOffline = false;
      _errorMessage = null;
    } on ApiException catch (e) {
      _isOffline = e.kind == ApiExceptionKind.network || e.kind == ApiExceptionKind.timeout;
      _errorMessage = e.message;
    } finally {
      if (!silent) _loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshLiveOnly() async {
    final v = selectedVehicle;
    if (v == null || !_isAuthenticated) return;
    try {
      final liveJson = await api.get('/api/vehicles/${v.id}/live');
      final liveParsed = VehicleLiveState.fromJson(Map<String, dynamic>.from(liveJson as Map));
      _liveState = liveParsed;
      _liveStatesByVehicle[v.id] = liveParsed;
      _isOffline = false;
      notifyListeners();
    } on ApiException catch (e) {
      if (e.kind == ApiExceptionKind.network || e.kind == ApiExceptionKind.timeout) {
        _isOffline = true;
        notifyListeners();
      }
    }
  }

  /// Refreshes live state for every linked vehicle owned by the logged-in user.
  /// Unlinked cars are skipped so they never receive fake positions.
  Future<void> refreshAllLiveStates({bool notify = true}) async {
    if (!_isAuthenticated) return;
    final linkedVehicles = _vehicles.where((v) => v.isLinked).toList();
    if (linkedVehicles.isEmpty) {
      if (notify) notifyListeners();
      return;
    }

    bool anyNetworkError = false;
    final results = await Future.wait(
      linkedVehicles.map((v) async {
        try {
          final liveJson = await api.get('/api/vehicles/${v.id}/live');
          final state = VehicleLiveState.fromJson(Map<String, dynamic>.from(liveJson as Map));
          return MapEntry(v.id, state);
        } on ApiException catch (e) {
          if (e.kind == ApiExceptionKind.network || e.kind == ApiExceptionKind.timeout) {
            anyNetworkError = true;
          }
          return null;
        } catch (_) {
          return null;
        }
      }),
    );

    final updated = Map<String, VehicleLiveState>.from(_liveStatesByVehicle);
    bool updatedAny = false;
    for (final entry in results) {
      if (entry != null) {
        updated[entry.key] = entry.value;
        if (selectedVehicle?.id == entry.key) {
          _liveState = entry.value;
        }
        updatedAny = true;
      }
    }
    _liveStatesByVehicle = updated;
    if (updatedAny) {
      _isOffline = false;
    } else if (anyNetworkError) {
      _isOffline = true;
    }
    if (notify) notifyListeners();
  }

  Future<String?> addVehicle({
    required String name,
    String? regNumber,
    String? city,
    double? mileageKmpl,
    String fuelType = 'petrol',
  }) async {
    try {
      final created = await api.post('/api/vehicles/', body: {
        'name': name.trim(),
        if (regNumber != null && regNumber.trim().isNotEmpty) 'reg_number': regNumber.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (mileageKmpl != null && mileageKmpl > 0) 'mileage_kmpl': mileageKmpl,
        'fuel_type': fuelType,
      });
      final vehicle = Vehicle.fromJson(Map<String, dynamic>.from(created as Map));
      _vehicles = [..._vehicles, vehicle];
      _selectedVehicleId = vehicle.id;
      notifyListeners();
      await refreshVehicleDetails(silent: true);
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> updateVehicle(
    String vehicleId, {
    required String name,
    String? regNumber,
    String? city,
    double? mileageKmpl,
    String fuelType = 'petrol',
  }) async {
    try {
      final updated = await api.patch('/api/vehicles/$vehicleId', body: {
        'name': name.trim(),
        'reg_number': (regNumber != null && regNumber.trim().isNotEmpty) ? regNumber.trim() : null,
        'city': (city != null && city.trim().isNotEmpty) ? city.trim() : null,
        'mileage_kmpl': (mileageKmpl != null && mileageKmpl > 0) ? mileageKmpl : null,
        'fuel_type': fuelType,
      });
      final vehicle = Vehicle.fromJson(Map<String, dynamic>.from(updated as Map));
      _vehicles = _vehicles.map((v) => v.id == vehicleId ? vehicle : v).toList();
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> linkTracker(String vehicleId, String imei, String code) async {
    try {
      await api.post('/api/vehicles/$vehicleId/link-tracker', body: {
        'imei': imei.trim(),
        'activation_code': code.trim(),
      });
      await refreshAll();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> unlinkTracker(String vehicleId) async {
    try {
      await api.delete('/api/vehicles/$vehicleId/link-tracker');
      await refreshAll();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> deleteVehicle(String vehicleId) async {
    try {
      await api.delete('/api/vehicles/$vehicleId');
      await refreshAll();
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<List<LocationPoint>> fetchTripRoute(String vehicleId, String tripId) async {
    final res = await api.get('/api/vehicles/$vehicleId/trips/$tripId');
    return (res['points'] as List? ?? [])
        .map((e) => LocationPoint.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  void dispose() {
    _stopPolling();
    super.dispose();
  }
}
