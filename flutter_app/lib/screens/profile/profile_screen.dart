import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/config/app_config.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../services/app_controller.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Redesigned Profile & Settings — Light/Dark mode and Tamil/English live here.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  String _initials(String? name, String? email) {
    final source = (name != null && name.trim().isNotEmpty) ? name.trim() : (email ?? 'FMV');
    final parts = source.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return source.substring(0, source.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final prefs = context.watch<AppPreferences>();
    final s = AppStrings(prefs.isTamil);
    final ctrl = context.watch<AppController>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(s.profileTitle, style: c.display(22)),
        const SizedBox(height: 2),
        Text(s.profileSubtitle, style: c.body(12.5)),
        const SizedBox(height: 14),
        // Owner summary card
        AuroraCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: c.primary,
                child: Text(
                  _initials(ctrl.userName, ctrl.userEmail),
                  style: c.display(17, color: c.isDark ? const Color(0xFF0A0F1A) : Colors.white),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ctrl.userName?.isNotEmpty == true ? ctrl.userName! : s.appName,
                      style: c.display(17),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ctrl.userEmail?.isNotEmpty == true ? ctrl.userEmail! : s.notAvailable,
                      style: c.body(12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: c.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text('${ctrl.vehicles.length}', style: c.display(16, color: c.primary)),
                    Text(s.carsCountLabel, style: c.body(9.5, weight: FontWeight.w700, color: c.primary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Appearance (Light / Dark)
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.appearance, style: c.display(14.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _segmentedTile(
                      c,
                      icon: Icons.light_mode_rounded,
                      label: s.lightMode,
                      selected: !prefs.isDark,
                      onTap: () => prefs.setDarkMode(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _segmentedTile(
                      c,
                      icon: Icons.dark_mode_rounded,
                      label: s.darkMode,
                      selected: prefs.isDark,
                      onTap: () => prefs.setDarkMode(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Language (English / Tamil)
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.languageLabel, style: c.display(14.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _segmentedTile(
                      c,
                      label: s.englishOption,
                      selected: !prefs.isTamil,
                      onTap: () => prefs.setLanguage('en'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _segmentedTile(
                      c,
                      label: s.tamilOption,
                      selected: prefs.isTamil,
                      onTap: () => prefs.setLanguage('ta'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Connection & honest support info
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_outlined, color: ctrl.isOffline ? c.amber : c.teal, size: 19),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.connectionLabel,
                      style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary),
                    ),
                  ),
                  StatusPill(
                    label: ctrl.isOffline ? s.unreachableLabel : s.connectedLabel,
                    fg: ctrl.isOffline ? c.amber : c.teal,
                    bg: ctrl.isOffline ? c.amberSoft : c.tealSoft,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(AppConfig.backendUrl, style: c.body(11.5)),
              const SizedBox(height: 10),
              Text(s.phase1Note, style: c.body(12, color: c.primary, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(s.helpNote, style: c.body(12)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (ctrl.isAuthenticated)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.danger,
              side: BorderSide(color: c.danger.withValues(alpha: 0.45)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _confirmSignOut(context, c, s, ctrl),
            icon: const Icon(Icons.logout_rounded, size: 19),
            label: Text(s.signOut, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }

  Widget _segmentedTile(
    AuroraColors c, {
    IconData? icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final fg = selected ? (c.isDark ? const Color(0xFF0A0F1A) : Colors.white) : c.textPrimary;
    return Material(
      color: selected ? c.primary : c.surfaceTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? c.primary : c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: c.body(13, weight: FontWeight.w700, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmSignOut(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(s.confirmSignOutTitle, style: c.display(18)),
        content: Text(s.confirmSignOutBody, style: c.body(13.5)),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: () {
              safePop(ctx);
              ctrl.signOut();
            },
            child: Text(s.signOut),
          ),
        ],
      ),
    );
  }
}
