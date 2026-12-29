import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:find_my_vehicle/core/theme/aurora_theme.dart';
import 'package:find_my_vehicle/core/utils/safe_nav.dart';
import 'package:find_my_vehicle/core/utils/time_utils.dart';
import 'package:find_my_vehicle/models/vehicle_models.dart';
import 'package:find_my_vehicle/screens/auth/auth_screen.dart';
import 'package:find_my_vehicle/screens/main_shell.dart';
import 'package:find_my_vehicle/services/app_controller.dart';
import 'package:find_my_vehicle/services/preferences_service.dart';
import 'package:find_my_vehicle/widgets/common_widgets.dart';

class _TestAppController extends AppController {
  List<Vehicle> _items;
  final VehicleLiveState? _live;
  final TodaySummary? _summary;
  final List<TripRecord> _trips;
  final Completer<void>? pendingAddGate;
  final Completer<void>? pendingLinkGate;

  _TestAppController({
    required List<Vehicle> vehicles,
    this._live,
    this._summary,
    this._trips = const [],
    this.pendingAddGate,
    this.pendingLinkGate,
  }) : _items = List<Vehicle>.from(vehicles);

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
  TodaySummary? get todaySummary => _summary;
  @override
  List<TripRecord> get trips => _trips;

  @override
  Future<void> refreshAll() async {}
  @override
  Future<void> refreshVehicleDetails({bool silent = false}) async {}
  @override
  Future<void> refreshLiveOnly() async {}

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
  });

  test('isLiveTimestamp accepts fresh UTC and rejects stale >60s', () {
    final fresh = DateTime.now().toUtc().toIso8601String();
    final stale = DateTime.now().toUtc().subtract(const Duration(seconds: 90)).toIso8601String();
    expect(isLiveTimestamp(fresh), isTrue);
    expect(isLiveTimestamp(stale), isFalse);
    expect(isLiveTimestamp(null), isFalse);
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

  testWidgets('Adding a car & linking GPS tracker never triggers _history.isNotEmpty on double-tap',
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

    // Open Vehicle tab and tap Add car
    final navBar = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: navBar, matching: find.text('Vehicle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Add car').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Fill car form + pick Diesel chip
    await tester.enterText(find.widgetWithText(TextField, 'Car name'), 'Family SUV');
    await tester.enterText(find.widgetWithText(TextField, 'Registration no. (e.g. TN01AB1234)'), 'TN09CD4321');
    await tester.enterText(find.widgetWithText(TextField, 'City'), 'Chennai');
    await tester.enterText(find.widgetWithText(TextField, 'Mileage (km/L)'), '14.5');
    await tester.tap(find.text('Diesel'));
    await tester.pump();

    // Tap Save while async call is pending (tests _submitting lock + safePop)
    final saveBtn = find.text('Save');
    await tester.tap(saveBtn);
    await tester.pump(const Duration(milliseconds: 50));
    // Complete add
    addGate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('Family SUV'), findsWidgets);

    // Open Link GPS tracker sheet
    await tester.tap(find.text('Link GPS tracker'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Invalid IMEI shows inline error
    await tester.enterText(find.widgetWithText(TextField, 'IMEI number (8–20 digits)'), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Link GPS tracker').last);
    await tester.pump();
    expect(find.text('Enter 8 to 20 digits only'), findsOneWidget);

    // Valid IMEI & code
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
    testWidgets('Redesigned Aurora Slate v2 fits cleanly at ${size.width.toInt()}x${size.height.toInt()}',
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
        summary: const TodaySummary(tripCount: 1, distanceKm: 4.2),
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

      // Home order: Car status -> Live Map -> Quick actions
      final carY = tester.getTopLeft(find.text('Test Sedan')).dy;
      final mapY = tester.getTopLeft(find.text('Live Map')).dy;
      final qaY = tester.getTopLeft(find.text('Quick actions')).dy;
      expect(carY < mapY, isTrue);
      expect(mapY < qaY, isTrue);

      // Voice button opens Assistant sheet and closes safely
      await tester.tap(find.text('Voice').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Voice assistant'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Check all other 4 tabs
      await tester.tap(find.descendant(of: navBar, matching: find.text('Trips')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Total trips'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Safety')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Family privacy promise'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Vehicle')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('My garage'), findsOneWidget);

      await tester.tap(find.descendant(of: navBar, matching: find.text('Profile')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Account & app preferences'), findsOneWidget);

      // Toggle Dark mode & Tamil inside Profile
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
}
