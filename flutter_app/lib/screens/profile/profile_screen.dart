import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/config/app_config.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../services/app_controller.dart';
import '../../services/phase_api.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Production Profile & Settings: Light/Dark, Tamil/English, Help & Support
/// tickets (no 24/7 claim), Privacy Policy, Export My Data, and Delete Account.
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
        // Owner card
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
                    Text(ctrl.userName?.isNotEmpty == true ? ctrl.userName! : s.appName, style: c.display(17), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(ctrl.userEmail?.isNotEmpty == true ? ctrl.userEmail! : s.notAvailable, style: c.body(12), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(12)),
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
        // Appearance
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.appearance, style: c.display(14.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _segmentedTile(c, icon: Icons.light_mode_rounded, label: s.lightMode, selected: !prefs.isDark, onTap: () => prefs.setDarkMode(false))),
                  const SizedBox(width: 10),
                  Expanded(child: _segmentedTile(c, icon: Icons.dark_mode_rounded, label: s.darkMode, selected: prefs.isDark, onTap: () => prefs.setDarkMode(true))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Language
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.languageLabel, style: c.display(14.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _segmentedTile(c, label: s.englishOption, selected: !prefs.isTamil, onTap: () => prefs.setLanguage('en'))),
                  const SizedBox(width: 10),
                  Expanded(child: _segmentedTile(c, label: s.tamilOption, selected: prefs.isTamil, onTap: () => prefs.setLanguage('ta'))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Support, Privacy Policy & Data Controls
        AuroraCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.help_outline_rounded, color: c.primary),
                title: Text(s.isTamil ? 'உதவி & டிக்கெட் படிவம்' : 'Help & support tickets', style: c.body(13.5, weight: FontWeight.w600, color: c.textPrimary)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openSupportSheet(context, c, s, ctrl),
              ),
              Divider(color: c.border, height: 1),
              ListTile(
                leading: Icon(Icons.privacy_tip_outlined, color: c.teal),
                title: Text(s.isTamil ? 'தனியுரிமைக் கொள்கை' : 'Privacy policy', style: c.body(13.5, weight: FontWeight.w600, color: c.textPrimary)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openPrivacyDialog(context, c, s),
              ),
              Divider(color: c.border, height: 1),
              ListTile(
                leading: Icon(Icons.download_outlined, color: c.primary),
                title: Text(s.isTamil ? 'என் தரவைப் பதிவிறக்கு' : 'Export my data', style: c.body(13.5, weight: FontWeight.w600, color: c.textPrimary)),
                onTap: () => _exportData(context, s, ctrl),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Connection
        AuroraCard(
          child: Row(
            children: [
              Icon(Icons.cloud_outlined, color: ctrl.isOffline ? c.amber : c.teal, size: 19),
              const SizedBox(width: 8),
              Expanded(child: Text(AppConfig.backendUrl, style: c.body(11.5), overflow: TextOverflow.ellipsis)),
              StatusPill(
                label: ctrl.isOffline ? s.unreachableLabel : s.connectedLabel,
                fg: ctrl.isOffline ? c.amber : c.teal,
                bg: ctrl.isOffline ? c.amberSoft : c.tealSoft,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (ctrl.isAuthenticated) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.danger,
              side: BorderSide(color: c.danger.withValues(alpha: 0.45)),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _confirmSignOut(context, c, s, ctrl),
            icon: const Icon(Icons.logout_rounded, size: 19),
            label: Text(s.signOut, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _confirmDeleteAccount(context, c, s, ctrl),
            icon: Icon(Icons.delete_forever_outlined, color: c.danger, size: 18),
            label: Text(s.isTamil ? 'கணக்கை நிரந்தரமாக நீக்கு' : 'Delete account permanently', style: TextStyle(color: c.danger, fontSize: 12.5)),
          ),
        ],
      ],
    );
  }

  Widget _segmentedTile(AuroraColors c, {IconData? icon, required String label, required bool selected, required VoidCallback onTap}) {
    final fg = selected ? (c.isDark ? const Color(0xFF0A0F1A) : Colors.white) : c.textPrimary;
    return Material(
      color: selected ? c.primary : c.surfaceTint,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: selected ? c.primary : c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 17, color: fg), const SizedBox(width: 6)],
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: c.body(13, weight: FontWeight.w700, color: fg))),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportData(BuildContext context, AppStrings s, AppController ctrl) async {
    try {
      final data = await PhaseApi(ctrl.api).exportAccount();
      final pretty = const JsonEncoder.withIndent('  ').convert(data);
      await SharePlus.instance.share(ShareParams(text: pretty, subject: 'Find My Vehicle data export'));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  void _openSupportSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    final subjCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    bool sending = false;
    String? feedback;

    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.isTamil ? 'உதவி & டிக்கெட்' : 'Help & support ticket', style: c.display(18)),
                const SizedBox(height: 4),
                Text(
                  s.isTamil ? 'வழக்கமான பணி நேரத்தில் பதிலளிக்கப்படும் (24/7 சேவை வாக்குறுதி இல்லை).' : 'Reviewed during regular support hours (no 24/7 live support promise).',
                  style: c.body(12),
                ),
                const SizedBox(height: 12),
                TextField(controller: subjCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'தலைப்பு' : 'Subject')),
                const SizedBox(height: 10),
                TextField(controller: msgCtrl, maxLines: 3, decoration: InputDecoration(labelText: s.isTamil ? 'விவரம்' : 'Message')),
                if (feedback != null) ...[const SizedBox(height: 8), Text(feedback!, style: c.body(12, color: c.teal, weight: FontWeight.w600))],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: sending
                        ? null
                        : () async {
                            if (subjCtrl.text.trim().length < 3 || msgCtrl.text.trim().length < 5) {
                              setM(() => feedback = 'Enter a subject and message.');
                              return;
                            }
                            setM(() => sending = true);
                            try {
                              await PhaseApi(ctrl.api).createTicket(
                                vehicleId: ctrl.selectedVehicle?.id,
                                subject: subjCtrl.text.trim(),
                                message: msgCtrl.text.trim(),
                              );
                              if (ctx.mounted) safePop(ctx);
                            } catch (e) {
                              if (ctx.mounted) setM(() { sending = false; feedback = e.toString(); });
                            }
                          },
                    child: Text(s.isTamil ? 'அனுப்பு' : 'Submit ticket'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openPrivacyDialog(BuildContext context, AuroraColors c, AppStrings s) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(s.isTamil ? 'தனியுரிமைக் கொள்கை (சுருக்கம்)' : 'Privacy Policy (Summary)', style: c.display(17)),
        content: Text(
          s.isTamil
              ? 'உங்கள் இருப்பிடம் மற்றும் கார் தரவு உங்களுக்கு மட்டுமே சொந்தம். விளம்பரங்களுக்காக விற்கப்படுவதில்லை. குடும்பத்தினர் எச்சரிக்கை மற்றும் அதன் இடத்தை மட்டுமே பார்க்க முடியும். நீங்கள் எப்போது வேண்டுமானாலும் தரவைப் பதிவிறக்கலாம் அல்லது கணக்கை நீக்கலாம்.'
              : 'Your location and vehicle records belong only to you. We never sell data to advertisers. Trusted contacts see only alerts and the snapshot location in that alert. You can export your data or delete your account at any time.',
          style: c.body(13),
        ),
        actions: [FilledButton(onPressed: () => safePop(ctx), child: Text(s.ok))],
      ),
    );
  }

  void _confirmSignOut(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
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

  void _confirmDeleteAccount(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    final confirmCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(s.isTamil ? 'கணக்கை நீக்கவா?' : 'Delete account?', style: c.display(18)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.isTamil ? 'உறுதிப்படுத்த DELETE என தட்டச்சு செய்க.' : 'Type DELETE to permanently remove your account and cars.', style: c.body(13)),
            const SizedBox(height: 10),
            TextField(controller: confirmCtrl, decoration: const InputDecoration(hintText: 'DELETE')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: () async {
              if (confirmCtrl.text.trim().toUpperCase() != 'DELETE') return;
              safePop(ctx);
              try {
                await PhaseApi(ctrl.api).deleteAccount();
                await ctrl.signOut();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: Text(s.delete),
          ),
        ],
      ),
    );
  }
}
