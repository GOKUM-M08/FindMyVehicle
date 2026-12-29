import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/l10n/app_strings.dart';
import '../core/theme/aurora_theme.dart';
import '../services/preferences_service.dart';
import 'home/home_screen.dart';
import 'profile/profile_screen.dart';
import 'safety/safety_screen.dart';
import 'trips/trips_screen.dart';
import 'vehicle/vehicle_screen.dart';

/// Main 5-tab portrait mobile shell: Home, Trips, Safety, Vehicle, Profile.
/// Assistant opens from the Voice button on Home (keeps bottom bar spacious).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _goToTab(int idx) {
    if (idx < 0 || idx > 4) return;
    setState(() => _index = idx);
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);

    final pages = [
      HomeScreen(onNavigateTab: _goToTab),
      const TripsScreen(),
      const SafetyScreen(),
      const VehicleScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _index, children: pages),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            height: 66,
            selectedIndex: _index,
            onDestinationSelected: _goToTab,
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home_rounded),
                label: s.navHome,
              ),
              NavigationDestination(
                icon: const Icon(Icons.route_outlined),
                selectedIcon: const Icon(Icons.route_rounded),
                label: s.navTrips,
              ),
              NavigationDestination(
                icon: const Icon(Icons.shield_outlined),
                selectedIcon: const Icon(Icons.shield_rounded),
                label: s.navSafety,
              ),
              NavigationDestination(
                icon: const Icon(Icons.directions_car_outlined),
                selectedIcon: const Icon(Icons.directions_car_rounded),
                label: s.navVehicle,
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline_rounded),
                selectedIcon: const Icon(Icons.person_rounded),
                label: s.navProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
