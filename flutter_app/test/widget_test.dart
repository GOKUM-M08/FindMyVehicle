import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:find_my_vehicle/core/theme/aurora_theme.dart';
import 'package:find_my_vehicle/core/utils/safe_nav.dart';
import 'package:find_my_vehicle/core/utils/time_utils.dart';
import 'package:find_my_vehicle/models/phase_models.dart';
import 'package:find_my_vehicle/models/vehicle_models.dart';
import 'package:find_my_vehicle/screens/auth/auth_screen.dart';
import 'package:find_my_vehicle/screens/home/all_cars_map_screen.dart';
import 'package:find_my_vehicle/screens/main_shell.dart';
import 'package:find_my_vehicle/screens/safety/safety_screen.dart';
import 'package:find_my_vehicle/services/app_controller.dart';
import 'package:find_my_vehicle/services/preferences_service.dart';
import 'package:find_my_vehicle/services/voice_intent_matcher.dart';
import 'package:find_my_vehicle/widgets/common_widgets.dart';

class _TestAppController extends AppController {
  List<Vehicle> _items;
  final VehicleLiveState? _live;
  final Map<String, VehicleLiveState> _liveByVehicle;
  final TodaySummary? _summary;
  final List<TripRecord> _trips;
  final List<GeofenceItem> _geofences;
  final Completer<void>? pendingAddGate;
  final Completer<void>? pendingLinkGate;
  int refreshAllLiveCount = 0;

  _TestAppController({
    required List<Vehicle> vehicles,
    this._live,
    Map<String, VehicleLiveState>? liveByVehicle,
    this._summary,
    this._trips = const [],
    this._geofences = const [],
    this.pendingAddGate,
    this.pendingLinkGate,
  })  : _items = List<Vehicle>.from(vehicles),
        _liveByVehicle = liveByVehicle ?? const {};

  @override
  bool get authReady => true;
  @override
  bool get isAuthenticated => true;
  @override
  String? get userEmail => 'owner@example.com';
  @override
  String? get userName => 'Karthik';
  @override
  List<Vehicle> get vehicles => List.unmodifiable(_items);
  @override
  Vehicle? get selectedVehicle => _items.isEmpty ? null : _items.first;
  @override
  VehicleLiveState? get liveState => _live;
  @override
  Map<String, VehicleLiveState> get liveStatesByVehicle =>
      Map<String, VehicleLiveState>.unmodifiable(_liveByVehicle);
  @override
  TodaySummary? get todaySummary => _summary;
  @override
  List<TripRecord> get trips => _trips;
  @override
  List<GeofenceItem> get selectedGeofences => _geofences;

  @override
  Future<void> refreshAll() async {}
  @override
  Future<void> refreshVehicleDetails({bool silent = false}) async {}
  @override
  Future<void> refreshLiveOnly() async {}
  @override
  Future<void> refreshAllLiveStates({bool notify = true}) async {
    refreshAllLiveCount += 1;
    if (notify) notifyListeners();
  }

  @override
  Future<String?> addVehicle({
    required String name,
    String? regNumber,
    String? city,
    double? mileageKmpl,
    String fuelType = 'petrol',
  }) async {
    if (pendingAddGate != null) await pendingAddGate!.future;
    _items = [
      ..._items,
      Vehicle(
        id: 'v-new-${_items.length + 1}',
        name: name,
        regNumber: regNumber,
        city: city,
        mileageKmpl: mileageKmpl,
        fuelType: fuelType,
      ),
    ];
    notifyListeners();
    return null;
  }

  @override
  Future<String?> linkTracker(String vehicleId, String imei, String code) async {
    if (pendingLinkGate != null) await pendingLinkGate!.future;
    _items = _items
        .map((v) => v.id == vehicleId
            ? Vehicle(
                id: v.id,
                name: v.name,
                regNumber: v.regNumber,
                city: v.city,
                mileageKmpl: v.mileageKmpl,
                fuelType: v.fuelType,
                imei: imei,
              )
            : v)
        .toList();
    notifyListeners();
    return null;
  }
}

Widget _wrap(Widget child, AppController controller, AppPreferences prefs) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppPreferences>.value(value: prefs),
      ChangeNotifierProvider<AppController>.value(value: controller),
    ],
    child: Consumer<AppPreferences>(
      builder: (_, p, _) => MaterialApp(
        theme: AuroraTheme.build(false),
        darkTheme: AuroraTheme.build(true),
        themeMode: p.isDark ? ThemeMode.dark : ThemeMode.light,
        home: child,
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    VehicleMapCard.disableNetworkTilesForTest = true;
    SharedPreferences.setMockInitialValues({});
  });

  test('isLiveTimestamp accepts fresh UTC and rejects stale >60s', () {
    final fresh = DateTime.now().toUtc().toIso8601String();
    final stale = DateTime.now().toUtc().subtract(const Duration(seconds: 90)).toIso8601String();
    expect(isLiveTimestamp(fresh), isTrue);
    expect(isLiveTimestamp(stale), isFalse);
    expect(isLiveTimestamp(null), isFalse);
  });

  test('voice intent matcher handles English, Tamil & Tanglish without paid AI', () {
    expect(matchCarVoiceIntent('Where is my car?').$1, CarVoiceIntent.location);
    expect(matchCarVoiceIntent('car enga irukku'), (CarVoiceIntent.location, 'ta'));
    expect(matchCarVoiceIntent('கடைசி பயணம் எவ்வளவு?'), (CarVoiceIntent.lastTrip, 'ta'));
    expect(matchCarVoiceIntent('petrol price today').$1, CarVoiceIntent.fuelPrice);
    expect(matchCarVoiceIntent('any theft alerts?').$1, CarVoiceIntent.alerts);
    expect(matchCarVoiceIntent('insurance renewal date').$1, CarVoiceIntent.renewal);

    final reply = buildVoiceReply(
      CarVoiceIntent.fuelPrice,
      {'petrol_price': 101.5, 'diesel_price': 93.2, 'fuel_price_date': '2026-12-29'},
      'en',
    );
    expect(reply, contains('101.5'));
  });

  testWidgets('safePop never throws when already at root route', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () {
                safePop(ctx);
                safePop(ctx);
              },
              child: const Text('Pop safely'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pop safely'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Adding a car & linking GPS tracker never triggers _history.isNotEmpty',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final addGate = Completer<void>();
    final linkGate = Completer<void>();
    final ctrl = _TestAppController(
      vehicles: const [],
      pendingAddGate: addGate,
      pendingLinkGate: linkGate,
    );
    final prefs = AppPreferences();

    await tester.pumpWidget(_wrap(const MainShell(), ctrl, prefs));
    await tester.pump(const Duration(milliseconds: 200));

    final navBar = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: navBar, matching: find.text('Vehicle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Add car').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.enterText(find.widgetWithText(TextField, 'Car name'), 'Family SUV');
    await tester.enterText(find.widgetWithText(TextField, 'Registration no. (e.g. TN01AB1234)'), 'TN09CD4321');
    await tester.enterText(find.widgetWithText(TextField, 'City'), 'Chennai');
    await tester.enterText(find.widgetWithText(TextField, 'Mileage (km/L)'), '14.5');
    await tester.tap(find.text('Diesel'));
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 50));
    addGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('Family SUV'), findsWidgets);

    await tester.tap(find.text('Link GPS tracker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.enterText(find.widgetWithText(TextField, 'IMEI number (8–20 digits)'), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Link GPS tracker').last);
    await tester.pump();
    expect(find.text('Enter 8 to 20 digits only'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'IMEI number (8–20 digits)'), '860000000000777');
    await tester.enterText(find.widgetWithText(TextField, 'Activation code'), 'FMV-TEST-7777');
    await tester.tap(find.widgetWithText(FilledButton, 'Link GPS tracker').last);
    await tester.pump(const Duration(milliseconds: 50));
    linkGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('860000000000777'), findsOneWidget);
  });

  for (final size in [const Size(360, 800), const Size(430, 932)]) {
    testWidgets('Full production UI fits cleanly at ${size.width.toInt()}x${size.height.toInt()}',
        (WidgetTester tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final ctrl = _TestAppController(
        vehicles: const [
          Vehicle(
            id: 'v-1',
            name: 'Test Sedan',
            regNumber: 'TN01AB1234',
            imei: '860000000000001',
            city: 'Chennai',
          ),
        ],
        live: VehicleLiveState(
          vehicleId: 'v-1',
          linked: true,
          isLive: true,
          status: 'moving',
          latitude: 13.0418,
          longitude: 80.2341,
          speedKmh: 34,
          ignition: true,
          fixTime: nowIso,
        ),
        summary: const TodaySummary(tripCount: 1, distanceKm: 4.2, alertsCount: 0),
        trips: [
          TripRecord(
            id: 't-1',
            vehicleId: 'v-1',
            startedAt: nowIso,
            endedAt: nowIso,
            isActive: false,
            distanceKm: 4.2,
            durationSec: 480,
            avgSpeedKmh: 31.5,
            maxSpeedKmh: 42.0,
          ),
        ],
      );
      final prefs = AppPreferences();

      await tester.pumpWidget(_wrap(const MainShell(), ctrl, prefs));
      await tester.pump(const Duration(milliseconds: 300));

      final navBar = find.byType(NavigationBar);
      expect(find.byType(NavigationDestination), findsNWidgets(5));

      final carY = tester.getTopLeft(find.text('Test Sedan').first).dy;
      final mapY = tester.getTopLeft(find.text('Live Map')).dy;
      final qaY = tester.getTopLeft(find.text('Quick actions')).dy;
      expect(carY < mapY, isTrue);
      expect(mapY < qaY, isTrue);
      expect(find.text('View on map'), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Trips')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Total trips'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Safety')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Zones'), findsOneWidget);
      expect(find.text('Family'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Vehicle')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Fuel'), findsOneWidget);
      expect(find.text('Docs'), findsOneWidget);
      expect(find.text('Care'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Profile')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Help & support tickets'), findsOneWidget);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('Export my data'), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(prefs.isDark, isTrue);

      await tester.tap(find.text('தமிழ்'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(prefs.isTamil, isTrue);
      expect(find.text('அமைப்புகள் & கணக்கு'), findsOneWidget);
    });
  }

  testWidgets('AuthScreen renders email & password login honestly', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_wrap(const AuthScreen(), AppController(), AppPreferences()));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  test('partitionVehiclesForMap gives no marker to unlinked or coordinate-less cars', () {
    const v1 = Vehicle(id: 'v1', name: 'Swift', imei: '860000000001111');
    const v2 = Vehicle(id: 'v2', name: 'Creta', imei: '860000000002222');
    const v3 = Vehicle(id: 'v3', name: 'Unlinked Car');
    final liveMap = <String, VehicleLiveState>{
      'v1': const VehicleLiveState(
        vehicleId: 'v1',
        linked: true,
        isLive: true,
        status: 'moving',
        latitude: 13.04,
        longitude: 80.23,
        speedKmh: 40,
      ),
      'v2': const VehicleLiveState(
        vehicleId: 'v2',
        linked: true,
        isLive: false,
        status: 'offline',
      ),
      // Even if a rogue live entry existed for an unlinked car, ignore it!
      'v3': const VehicleLiveState(
        vehicleId: 'v3',
        linked: false,
        isLive: true,
        status: 'moving',
        latitude: 12.97,
        longitude: 77.59,
      ),
    };

    final (located, unlocated) = partitionVehiclesForMap([v1, v2, v3], liveMap);
    expect(located.map((e) => e.$1.id).toList(), ['v1']);
    expect(unlocated.map((e) => e.id).toList(), ['v2', 'v3']);
  });

  testWidgets('AllCarsMapScreen shows markers, tap details, unlocated list, OSM attribution & stops refresh on close',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final ctrl = _TestAppController(
      vehicles: const [
        Vehicle(id: 'v1', name: 'City Sedan', regNumber: 'TN01AA1111', imei: '860000000001001'),
        Vehicle(id: 'v2', name: 'Highway SUV', regNumber: 'TN02BB2222', imei: '860000000002002'),
        Vehicle(id: 'v3', name: 'Spare Hatch'),
      ],
      liveByVehicle: {
        'v1': VehicleLiveState(
          vehicleId: 'v1',
          linked: true,
          isLive: true,
          status: 'moving',
          latitude: 13.0418,
          longitude: 80.2341,
          speedKmh: 48,
          fixTime: nowIso,
        ),
        'v2': VehicleLiveState(
          vehicleId: 'v2',
          linked: true,
          isLive: true,
          status: 'parked',
          latitude: 13.0827,
          longitude: 80.2707,
          speedKmh: 0,
          fixTime: nowIso,
        ),
      },
    );
    final prefs = AppPreferences();

    await tester.pumpWidget(
      _wrap(
        const AllCarsMapScreen(refreshInterval: Duration(milliseconds: 200)),
        ctrl,
        prefs,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('All cars map'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('City Sedan'), findsOneWidget);
    expect(find.text('Highway SUV'), findsOneWidget);
    expect(find.text('Spare Hatch'), findsOneWidget);
    expect(find.text('No location yet'), findsOneWidget);
    expect(find.text('2 on map'), findsOneWidget);

    // Tap marker to see reg number, status, speed & updated time
    await tester.tap(find.text('Highway SUV'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('TN02BB2222'), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    expect(find.text('0 km/h'), findsOneWidget);

    // Auto-refresh fires while open
    await tester.pump(const Duration(milliseconds: 450));
    final countBeforeClose = ctrl.refreshAllLiveCount;
    expect(countBeforeClose >= 2, isTrue);

    // Close / unmount screen -> auto-refresh MUST stop
    await tester.pumpWidget(_wrap(const SizedBox.shrink(), ctrl, prefs));
    await tester.pump(const Duration(milliseconds: 600));
    expect(ctrl.refreshAllLiveCount, equals(countBeforeClose));
  });

  testWidgets('AllCarsMapScreen works in Tamil & Dark mode and handles single car + View on map navigation',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final ctrl = _TestAppController(
      vehicles: const [
        Vehicle(id: 'v1', name: 'Solo Car', regNumber: 'TN07CC3333', imei: '860000000003003'),
      ],
      liveByVehicle: {
        'v1': VehicleLiveState(
          vehicleId: 'v1',
          linked: true,
          isLive: true,
          status: 'offline',
          latitude: 13.05,
          longitude: 80.25,
          fixTime: nowIso,
        ),
      },
    );
    final prefs = AppPreferences();
    await prefs.setDarkMode(true);
    await prefs.setLanguage('ta');

    await tester.pumpWidget(_wrap(const MainShell(), ctrl, prefs));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('வரைபடத்தில் பார்'), findsOneWidget);
    await tester.tap(find.text('வரைபடத்தில் பார்'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('அனைத்து கார்கள் வரைபடம்'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.text('Solo Car'), findsOneWidget);

    await tester.tap(find.text('Solo Car'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('TN07CC3333'), findsOneWidget);
    expect(find.text('ஆஃப்லைன்'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Pop screen cleanly to stop its auto-refresh timer
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('அனைத்து கார்கள் வரைபடம்'), findsNothing);
  });

  test('formatZoneRadius formats metres and kilometres up to 20 km cleanly', () {
    expect(formatZoneRadius(50), '50 m');
    expect(formatZoneRadius(300), '300 m');
    expect(formatZoneRadius(1000), '1 km');
    expect(formatZoneRadius(2500), '2.5 km');
    expect(formatZoneRadius(20000), '20 km');
    expect(formatZoneRadius(20000, isTamil: true), '20 கிமீ');
  });

  testWidgets('Home map shows all cars, selected car active zone circle & AuthScreen renders logo asset',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final ctrl = _TestAppController(
      vehicles: const [
        Vehicle(id: 'v1', name: 'Home Car', imei: '860000000001001'),
        Vehicle(id: 'v2', name: 'Office Car', imei: '860000000002002'),
      ],
      liveByVehicle: {
        'v1': VehicleLiveState(
          vehicleId: 'v1',
          linked: true,
          isLive: true,
          status: 'parked',
          latitude: 13.0418,
          longitude: 80.2341,
          speedKmh: 0,
          fixTime: nowIso,
        ),
        'v2': VehicleLiveState(
          vehicleId: 'v2',
          linked: true,
          isLive: true,
          status: 'moving',
          latitude: 13.0827,
          longitude: 80.2707,
          speedKmh: 35,
          fixTime: nowIso,
        ),
      },
      geofences: const [
        GeofenceItem(
          id: 'gf-active',
          name: 'Home Zone',
          centerLat: 13.0418,
          centerLon: 80.2341,
          radiusM: 5000,
          isActive: true,
          alertOnEnter: true,
          alertOnExit: true,
        ),
        GeofenceItem(
          id: 'gf-inactive',
          name: 'Disabled Zone',
          centerLat: 13.05,
          centerLon: 80.25,
          radiusM: 1000,
          isActive: false,
          alertOnEnter: true,
          alertOnExit: true,
        ),
      ],
    );

    await tester.pumpWidget(_wrap(const MainShell(), ctrl, AppPreferences()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Office Car'), findsOneWidget);
    expect(find.byType(OsmAttributionBadge), findsOneWidget);
    final circleLayer = tester.widget<CircleLayer>(find.byType(CircleLayer));
    expect(circleLayer.circles.length, 1);
    expect(circleLayer.circles.first.radius, 5000);
    expect(tester.takeException(), isNull);

    // Login screen displays the cleaned transparent logo image asset
    await tester.pumpWidget(_wrap(const AuthScreen(), AppController(), AppPreferences()));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
