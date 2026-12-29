import 'package:flutter/material.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';

/// Opened from the Voice button on Home (Phase 4 full voice engine connects later).
void showAssistantSheet(BuildContext context, AppStrings strings) {
  final c = AuroraColors.of(context);
  showModalBottomSheet(
    context: context,
    backgroundColor: c.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [c.primarySoft, c.tealSoft],
                ),
                border: Border.all(color: c.primary.withValues(alpha: 0.35), width: 2),
              ),
              child: Icon(Icons.mic_rounded, size: 34, color: c.primary),
            ),
            const SizedBox(height: 16),
            Text(strings.assistantTitle, style: c.display(20)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: c.tealSoft,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                strings.isTamil ? 'கட்டம் 4' : 'Phase 4',
                style: c.body(11, weight: FontWeight.w700, color: c.teal),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              strings.assistantBody,
              textAlign: TextAlign.center,
              style: c.body(13.5),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => safePop(ctx),
                child: Text(strings.ok, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
