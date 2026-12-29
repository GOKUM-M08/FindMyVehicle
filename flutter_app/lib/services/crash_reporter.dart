// Crash reporting hook for Flutter (PII-safe, zero fake DSN).
// Set SENTRY_DSN via --dart-define when a real project DSN is available.
import 'package:flutter/foundation.dart';

class CrashReporter {
  static const String _dsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');

  static bool get isConfigured => _dsn.isNotEmpty;

  static void recordError(Object error, StackTrace? stack, {String context = ''}) {
    final safeContext = context.isEmpty ? '' : '[$context] ';
    if (kDebugMode) {
      debugPrint('CrashReporter $safeContext${error.runtimeType}: $error');
    }
    // When sentry_flutter / Crashlytics is connected with a real DSN,
    // forward sanitized events here (see BLOCKERS.md B-06).
  }
}
