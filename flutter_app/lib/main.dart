import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/theme/aurora_theme.dart';
import 'screens/auth/auth_screen.dart';
import 'screens/main_shell.dart';
import 'services/app_controller.dart';
import 'services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android portrait mobile app only.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final prefs = AppPreferences();
  await prefs.load();

  final controller = AppController();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppPreferences>.value(value: prefs),
        ChangeNotifierProvider<AppController>.value(value: controller..initialize()),
      ],
      child: const FindMyVehicleApp(),
    ),
  );
}

class FindMyVehicleApp extends StatelessWidget {
  const FindMyVehicleApp({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<AppPreferences>();
    final ctrl = context.watch<AppController>();

    return MaterialApp(
      title: 'Find My Vehicle',
      debugShowCheckedModeBanner: false,
      theme: AuroraTheme.build(false),
      darkTheme: AuroraTheme.build(true),
      themeMode: prefs.isDark ? ThemeMode.dark : ThemeMode.light,
      home: !ctrl.authReady
          ? const _SplashScreen()
          : (ctrl.isAuthenticated ? const MainShell() : const AuthScreen()),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/app_logo_transparent.png',
              width: 108,
              height: 108,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 16),
            Text('Find My Vehicle', style: c.display(20)),
            const SizedBox(height: 20),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: c.primary),
            ),
          ],
        ),
      ),
    );
  }
}
