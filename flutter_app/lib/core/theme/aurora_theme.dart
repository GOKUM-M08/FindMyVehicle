import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Aurora Slate v2 — clean, high-contrast, modern Indian car companion palette.
class AuroraColors {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceTint;
  final Color border;
  final Color primary;
  final Color primarySoft;
  final Color teal;
  final Color tealSoft;
  final Color amber;
  final Color amberSoft;
  final Color danger;
  final Color dangerSoft;
  final Color textPrimary;
  final Color textSecondary;
  final Color mapBg;
  final Color mapRoad;
  final Color mapPark;
  final Color mapWater;

  const AuroraColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceTint,
    required this.border,
    required this.primary,
    required this.primarySoft,
    required this.teal,
    required this.tealSoft,
    required this.amber,
    required this.amberSoft,
    required this.danger,
    required this.dangerSoft,
    required this.textPrimary,
    required this.textSecondary,
    required this.mapBg,
    required this.mapRoad,
    required this.mapPark,
    required this.mapWater,
  });

  static const light = AuroraColors(
    isDark: false,
    bg: Color(0xFFF4F6FB),
    surface: Colors.white,
    surfaceTint: Color(0xFFEEF2FF),
    border: Color(0xFFE2E8F2),
    primary: Color(0xFF3443D6),
    primarySoft: Color(0xFFEBEEFF),
    teal: Color(0xFF0B8A7F),
    tealSoft: Color(0xFFE3F6F3),
    amber: Color(0xFFC96A04),
    amberSoft: Color(0xFFFFF3DF),
    danger: Color(0xFFD91E45),
    dangerSoft: Color(0xFFFFEBEE),
    textPrimary: Color(0xFF0C1425),
    textSecondary: Color(0xFF5A677D),
    mapBg: Color(0xFFE6ECF7),
    mapRoad: Colors.white,
    mapPark: Color(0xFFD1EFE6),
    mapWater: Color(0xFFCEE1FD),
  );

  static const dark = AuroraColors(
    isDark: true,
    bg: Color(0xFF0A0F1A),
    surface: Color(0xFF131A29),
    surfaceTint: Color(0xFF1B2438),
    border: Color(0xFF25314B),
    primary: Color(0xFF818CF8),
    primarySoft: Color(0xFF20294C),
    teal: Color(0xFF2DD4BF),
    tealSoft: Color(0xFF102E33),
    amber: Color(0xFFFBBF24),
    amberSoft: Color(0xFF332812),
    danger: Color(0xFFFB7185),
    dangerSoft: Color(0xFF381924),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    mapBg: Color(0xFF0F1624),
    mapRoad: Color(0xFF22304A),
    mapPark: Color(0xFF112628),
    mapWater: Color(0xFF122240),
  );

  static AuroraColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  TextStyle display(double size, {FontWeight weight = FontWeight.w700, Color? color}) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color ?? textPrimary,
      letterSpacing: -0.4,
      height: 1.2,
    );
  }

  TextStyle body(double size, {FontWeight weight = FontWeight.w500, Color? color}) {
    return GoogleFonts.plusJakartaSans(
      fontSize: size,
      fontWeight: weight,
      color: color ?? textSecondary,
      height: 1.35,
    );
  }

  List<BoxShadow> get softShadow => isDark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF0C1425).withValues(alpha: 0.045),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ];
}

class AuroraTheme {
  static ThemeData build(bool isDark) {
    final c = isDark ? AuroraColors.dark : AuroraColors.light;
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: c.primary,
        brightness: brightness,
        primary: c.primary,
        secondary: c.teal,
        surface: c.surface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        elevation: 0,
        indicatorColor: c.primarySoft,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return c.body(11, weight: sel ? FontWeight.w700 : FontWeight.w500, color: sel ? c.primary : c.textSecondary);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return IconThemeData(color: sel ? c.primary : c.textSecondary, size: 22);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceTint.withValues(alpha: isDark ? 0.55 : 0.45),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c.primary, width: 1.6),
        ),
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
        bodyColor: c.textPrimary,
        displayColor: c.textPrimary,
      ),
    );
  }
}
