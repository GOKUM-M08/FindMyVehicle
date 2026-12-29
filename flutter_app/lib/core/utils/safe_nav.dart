import 'package:flutter/material.dart';

/// Safely pops a modal sheet, dialog, or pushed route without ever throwing
/// Flutter's `_history.isNotEmpty` assertion (for example on double-taps,
/// swipe-dismiss races, or auth state changes during an async call).
void safePop(BuildContext context, [Object? result]) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  if (route != null && !route.isCurrent) return;
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop(result);
  }
}
