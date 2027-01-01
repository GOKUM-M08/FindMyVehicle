import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';
import '../core/l10n/app_strings.dart';
import '../core/theme/aurora_theme.dart';
import '../models/vehicle_models.dart';

/// Clickable OpenStreetMap attribution pill following OSM Tile Usage Policy.
class OsmAttributionBadge extends StatelessWidget {
  final AuroraColors colors;

  const OsmAttributionBadge({super.key, required this.colors});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        launchUrl(
          Uri.parse('https://www.openstreetmap.org/copyright'),
          mode: LaunchMode.externalApplication,
        );
      },
      child: Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.border),
        ),
        child: Text(
          '© OpenStreetMap contributors',
          style: colors.body(9, weight: FontWeight.w500),
        ),
      ),
    );
  }
}

/// Soft rounded card built on Material so ink splashes always render cleanly.
class AuroraCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;

  const AuroraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: c.softShadow,
      ),
      child: Material(
        color: color ?? c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor ?? c.border, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
  }
}

class PulsingStatusDot extends StatefulWidget {
  final Color color;
  final double size;
  const PulsingStatusDot({super.key, required this.color, this.size = 8});

  @override
  State<PulsingStatusDot> createState() => _PulsingStatusDotState();
}

class _PulsingStatusDotState extends State<PulsingStatusDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) {
        final v = _controller.value;
        return SizedBox(
          width: widget.size * 2.2,
          height: widget.size * 2.2,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: widget.size * (1 + v * 1.25),
                height: widget.size * (1 + v * 1.25),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: (1 - v) * 0.42),
                ),
              ),
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Returns human-readable label, foreground, and soft background for a status.
(String, Color, Color) statusMeta(String status, AuroraColors c, AppStrings s) {
  switch (status) {
    case 'moving':
      return (s.moving, c.teal, c.tealSoft);
    case 'idle':
      return (s.idle, c.amber, c.amberSoft);
    case 'parked':
      return (s.parked, c.primary, c.primarySoft);
    case 'not_linked':
      return (s.notLinked, c.textSecondary, c.surfaceTint);
    default:
      return (s.offline, c.danger, c.dangerSoft);
  }
}

class StatusPill extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;
  final bool pulsing;

  const StatusPill({
    super.key,
    required this.label,
    required this.fg,
    required this.bg,
    this.pulsing = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulsing)
            PulsingStatusDot(color: fg, size: 6.5)
          else
            Icon(Icons.circle, size: 7.5, color: fg),
          const SizedBox(width: 5),
          Text(label, style: c.body(11, weight: FontWeight.w700, color: fg)),
        ],
      ),
    );
  }
}

class CarBadgeArtwork extends StatelessWidget {
  final AuroraColors colors;
  final double height;
  const CarBadgeArtwork({super.key, required this.colors, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: height * 2.05,
      child: CustomPaint(painter: _CarArtworkPainter(colors)),
    );
  }
}

class _CarArtworkPainter extends CustomPainter {
  final AuroraColors c;
  _CarArtworkPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.87), width: w * 0.84, height: h * 0.14),
      Paint()..color = Colors.black.withValues(alpha: c.isDark ? 0.35 : 0.10),
    );

    final body = Path()
      ..moveTo(w * 0.08, h * 0.68)
      ..quadraticBezierTo(w * 0.07, h * 0.50, w * 0.22, h * 0.45)
      ..lineTo(w * 0.35, h * 0.24)
      ..quadraticBezierTo(w * 0.52, h * 0.15, w * 0.70, h * 0.26)
      ..lineTo(w * 0.83, h * 0.44)
      ..quadraticBezierTo(w * 0.94, h * 0.48, w * 0.93, h * 0.68)
      ..lineTo(w * 0.90, h * 0.74)
      ..lineTo(w * 0.10, h * 0.74)
      ..close();

    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.primary, c.teal],
        ).createShader(Offset.zero & size),
    );

    final win = Path()
      ..moveTo(w * 0.28, h * 0.43)
      ..lineTo(w * 0.38, h * 0.28)
      ..quadraticBezierTo(w * 0.52, h * 0.21, w * 0.66, h * 0.30)
      ..lineTo(w * 0.75, h * 0.43)
      ..close();
    canvas.drawPath(
      win,
      Paint()..color = (c.isDark ? const Color(0xFF0A0F1A) : Colors.white).withValues(alpha: 0.78),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.84, h * 0.50, w * 0.065, h * 0.08),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.amber.shade200,
    );

    for (final cx in [w * 0.27, w * 0.73]) {
      canvas.drawCircle(Offset(cx, h * 0.74), h * 0.145, Paint()..color = const Color(0xFF1E293B));
      canvas.drawCircle(Offset(cx, h * 0.74), h * 0.072, Paint()..color = const Color(0xFFCBD5E1));
    }
  }

  @override
  bool shouldRepaint(covariant _CarArtworkPainter oldDelegate) =>
      oldDelegate.c.isDark != c.isDark;
}

/// Interactive OpenStreetMap card powered by flutter_map + latlong2.
/// Supports live vehicle marker, trip route polylines, geofence circles,
/// dark-mode tile tinting, and clean fallback when no GPS fix exists yet.
class VehicleMapCard extends StatelessWidget {
  @visibleForTesting
  static bool disableNetworkTilesForTest = false;

  final VehicleLiveState? liveState;
  final List<LocationPoint>? routePoints;
  final List<CircleMarker>? circles;
  final LatLng? fallbackCenter;
  final double zoom;
  final AuroraColors colors;
  final AppStrings strings;
  final double height;
  final Widget? topOverlay;
  final Widget? bottomOverlay;
  final void Function(LatLng point)? onTapMap;
  final MapController? mapController;

  const VehicleMapCard({
    super.key,
    required this.liveState,
    required this.colors,
    required this.strings,
    this.routePoints,
    this.circles,
    this.fallbackCenter,
    this.zoom = 15,
    this.height = 285,
    this.topOverlay,
    this.bottomOverlay,
    this.onTapMap,
    this.mapController,
  });

  @override
  Widget build(BuildContext context) {
    final hasFix = liveState?.hasCoordinates == true;
    final hasRoute = routePoints != null && routePoints!.isNotEmpty;
    final hasCircle = circles != null && circles!.isNotEmpty;
    final showInteractiveMap = hasFix || hasRoute || hasCircle || fallbackCenter != null;

    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: colors.border),
        boxShadow: colors.softShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showInteractiveMap)
              _buildFlutterMap(hasFix, hasRoute)
            else
              _buildWaitingForFix(),
            if (topOverlay != null)
              Positioned(top: 12, left: 12, right: 12, child: topOverlay!),
            if (bottomOverlay != null)
              Positioned(bottom: 12, left: 12, right: 12, child: bottomOverlay!),
          ],
        ),
      ),
    );
  }

  Widget _buildFlutterMap(bool hasFix, bool hasRoute) {
    final LatLng target;
    if (hasFix) {
      target = LatLng(liveState!.latitude!, liveState!.longitude!);
    } else if (hasRoute) {
      target = LatLng(routePoints!.last.latitude, routePoints!.last.longitude);
    } else if (circles != null && circles!.isNotEmpty) {
      target = circles!.first.point;
    } else {
      target = fallbackCenter!;
    }

    final polylinePoints =
        hasRoute ? routePoints!.map((p) => LatLng(p.latitude, p.longitude)).toList() : <LatLng>[];

    final map = FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: target,
        initialZoom: zoom,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag | InteractiveFlag.doubleTapZoom,
        ),
        onTap: onTapMap == null ? null : (_, point) => onTapMap!(point),
      ),
      children: [
        if (!disableNetworkTilesForTest)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.findmyvehicle.app',
            maxZoom: 19,
            tileBuilder: colors.isDark
                ? (context, tileWidget, tile) => ColorFiltered(
                      colorFilter: const ColorFilter.matrix([
                        -0.8, 0, 0, 0, 210,
                        0, -0.8, 0, 0, 215,
                        0, 0, -0.75, 0, 225,
                        0, 0, 0, 1, 0,
                      ]),
                      child: tileWidget,
                    )
                : null,
          )
        else
          ColoredBox(
            color: colors.mapBg,
            child: CustomPaint(painter: _CleanMapGridPainter(colors)),
          ),
        if (circles != null && circles!.isNotEmpty) CircleLayer(circles: circles!),
        if (polylinePoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: polylinePoints,
                color: colors.primary,
                strokeWidth: 4.5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (hasRoute)
              Marker(
                point: polylinePoints.first,
                width: 18,
                height: 18,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.teal,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                ),
              ),
            if (hasFix || hasRoute)
              Marker(
                point: target,
                width: 44,
                height: 44,
                child: Transform.rotate(
                  angle: ((liveState?.course ?? 0) * 3.14159265) / 180.0,
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: colors.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ),
          ],
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: OsmAttributionBadge(colors: colors),
        ),
      ],
    );

    return map;
  }

  Widget _buildWaitingForFix() {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _CleanMapGridPainter(colors)),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.border, width: 2),
                  ),
                  child: Icon(Icons.location_searching_rounded, color: colors.primary, size: 26),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    strings.waitingFirstFix,
                    textAlign: TextAlign.center,
                    style: colors.body(11.5, weight: FontWeight.w600, color: colors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CleanMapGridPainter extends CustomPainter {
  final AuroraColors c;
  _CleanMapGridPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = c.mapBg);

    final park = Paint()..color = c.mapPark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.06, size.height * 0.14, size.width * 0.25, size.height * 0.26),
        const Radius.circular(16),
      ),
      park,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.68, size.height * 0.56, size.width * 0.26, size.height * 0.28),
        const Radius.circular(16),
      ),
      park,
    );

    final water = Paint()
      ..color = c.mapWater
      ..strokeWidth = 22
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(-10, size.height * 0.86)
        ..quadraticBezierTo(size.width * 0.30, size.height * 0.66, size.width * 0.48, size.height * 0.98),
      water,
    );

    final thin = Paint()
      ..color = c.mapRoad.withValues(alpha: 0.72)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    for (var i = 1; i <= 5; i++) {
      final y = size.height * (i / 6);
      canvas.drawLine(Offset(0, y), Offset(size.width, y + (i.isEven ? -8 : 8)), thin);
    }
    for (var i = 1; i <= 5; i++) {
      final x = size.width * (i / 6);
      canvas.drawLine(Offset(x, 0), Offset(x + (i.isEven ? 10 : -10), size.height), thin);
    }

    final road = Paint()
      ..color = c.mapRoad
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height * 0.62)
        ..quadraticBezierTo(size.width * 0.42, size.height * 0.42, size.width, size.height * 0.24),
      road,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.20, 0)
        ..quadraticBezierTo(size.width * 0.48, size.height * 0.50, size.width * 0.78, size.height),
      road,
    );
  }

  @override
  bool shouldRepaint(covariant _CleanMapGridPainter oldDelegate) =>
      oldDelegate.c.isDark != c.isDark;
}

class OfflineBanner extends StatelessWidget {
  final String text;
  final String retryLabel;
  final VoidCallback onRetry;

  const OfflineBanner({
    super.key,
    required this.text,
    required this.retryLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: c.amberSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.amber.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: c.amber, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: c.body(12, weight: FontWeight.w600, color: c.textPrimary)),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text(retryLabel, style: TextStyle(color: c.amber, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Color accent;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.accent,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return AuroraCard(
      padding: const EdgeInsets.all(24),
      radius: 24,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: accent, size: 32),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: c.display(18)),
          const SizedBox(height: 6),
          Text(body, textAlign: TextAlign.center, style: c.body(13)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

class ErrorStateCard extends StatelessWidget {
  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  const ErrorStateCard({
    super.key,
    required this.title,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return AuroraCard(
      padding: const EdgeInsets.all(22),
      borderColor: c.danger.withValues(alpha: 0.35),
      color: c.dangerSoft.withValues(alpha: c.isDark ? 0.45 : 0.65),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, color: c.danger, size: 34),
          const SizedBox(height: 10),
          Text(title, textAlign: TextAlign.center, style: c.display(17, color: c.textPrimary)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: c.body(12.5, color: c.textPrimary)),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(retryLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class LoadingStateView extends StatelessWidget {
  final String label;
  const LoadingStateView({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: c.primary, strokeWidth: 3),
          const SizedBox(height: 14),
          Text(label, style: c.body(13, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
