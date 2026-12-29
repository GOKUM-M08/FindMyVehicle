/// Shared freshness and time formatting utilities.
/// Freshness rule reused from Find My Bus (30s skew, 60s live window).
bool isLiveTimestamp(String? ts) {
  if (ts == null || ts.trim().isEmpty) return false;
  try {
    final parsed = DateTime.parse(ts).toUtc();
    final diffSeconds = DateTime.now().toUtc().difference(parsed).inSeconds;
    return diffSeconds >= -30 && diffSeconds < 60;
  } catch (_) {
    return false;
  }
}

String formatRelativeTime(String? iso, {required bool isTamil}) {
  if (iso == null || iso.trim().isEmpty) {
    return isTamil ? 'கிடைக்கவில்லை' : 'Not available';
  }
  try {
    final dt = DateTime.parse(iso).toUtc();
    final diff = DateTime.now().toUtc().difference(dt);
    if (diff.inSeconds < 10) return isTamil ? 'இப்போதுதான்' : 'Just now';
    if (diff.inSeconds < 60) {
      return isTamil ? '${diff.inSeconds} வி. முன்' : '${diff.inSeconds}s ago';
    }
    if (diff.inMinutes < 60) {
      return isTamil ? '${diff.inMinutes} நி. முன்' : '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return isTamil ? '${diff.inHours} ம. முன்' : '${diff.inHours}h ago';
    }
    return isTamil ? '${diff.inDays} நா. முன்' : '${diff.inDays}d ago';
  } catch (_) {
    return isTamil ? 'கிடைக்கவில்லை' : 'Not available';
  }
}

String formatDuration(int seconds, {required bool isTamil}) {
  if (seconds <= 0) return isTamil ? '0 நிமிடம்' : '0 min';
  final mins = seconds ~/ 60;
  final hrs = mins ~/ 60;
  final remMins = mins % 60;
  if (hrs > 0) {
    return isTamil ? '$hrs ம. $remMins நி.' : '${hrs}h ${remMins}m';
  }
  if (mins > 0) {
    return isTamil ? '$mins நி.' : '$mins min';
  }
  return isTamil ? '$seconds வி.' : '$seconds sec';
}
