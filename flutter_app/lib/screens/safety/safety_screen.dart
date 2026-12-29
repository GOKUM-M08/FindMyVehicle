import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Redesigned Safety Hub — honest Phase 2 status + clear family privacy promise.
class SafetyScreen extends StatelessWidget {
  const SafetyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);

    final features = [
      (Icons.radar_rounded, s.geofenceLabel, s.geofenceDesc, s.phase2Label, c.primary, c.primarySoft),
      (Icons.directions_run_rounded, s.theftAlertLabel, s.theftAlertDesc, s.phase2Label, c.amber, c.amberSoft),
      (Icons.group_outlined, s.trustedContactsLabel, s.trustedContactsDesc, s.phase2Label, c.teal, c.tealSoft),
      (Icons.record_voice_over_outlined, s.voiceAlertLabel, s.voiceAlertDesc, s.phase2Label, c.primary, c.primarySoft),
      (Icons.sensors_off_rounded, s.tamperAlertLabel, s.tamperAlertDesc, s.needsVerification, c.danger, c.dangerSoft),
      (Icons.speed_rounded, s.drivingLabel, s.drivingDesc, s.needsVerification, c.amber, c.amberSoft),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Text(s.safetyTitle, style: c.display(22)),
        const SizedBox(height: 2),
        Text(s.safetySubtitle, style: c.body(12.5)),
        const SizedBox(height: 14),
        // Hero overview banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: c.isDark
                  ? [const Color(0xFF1A223C), const Color(0xFF102A30)]
                  : [const Color(0xFFECEEFF), const Color(0xFFE5F7F4)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.shield_outlined, color: c.primary, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.safetyHeroTitle, style: c.display(16.5)),
                    const SizedBox(height: 4),
                    Text(s.safetyHeroBody, style: c.body(12, color: c.textPrimary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Strict privacy promise card
        AuroraCard(
          color: c.tealSoft.withValues(alpha: c.isDark ? 0.65 : 0.85),
          borderColor: c.teal.withValues(alpha: 0.3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_rounded, color: c.teal, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.safetyPrivacyTitle, style: c.display(14, color: c.textPrimary)),
                    const SizedBox(height: 4),
                    Text(s.safetyPrivacyNote, style: c.body(12, color: c.textPrimary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...features.map((item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AuroraCard(
                padding: const EdgeInsets.all(14),
                radius: 20,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: item.$6,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(item.$1, color: item.$5, size: 21),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$2,
                            style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(item.$3, style: c.body(11.5)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.surfaceTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        item.$4,
                        style: c.body(10, weight: FontWeight.w700, color: c.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }
}
