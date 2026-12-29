import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/time_utils.dart';
import '../../models/vehicle_models.dart';
import '../../services/app_controller.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

class TripsScreen extends StatelessWidget {
  const TripsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);
    final ctrl = context.watch<AppController>();
    final trips = ctrl.trips;
    final totalKm = trips.fold<double>(0.0, (sum, t) => sum + t.distanceKm);

    return RefreshIndicator(
      color: c.primary,
      onRefresh: ctrl.refreshVehicleDetails,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(s.tripsTitle, style: c.display(22)),
          const SizedBox(height: 2),
          Text(s.tripsSubtitle, style: c.body(12.5)),
          const SizedBox(height: 14),
          if (ctrl.isOffline) ...[
            OfflineBanner(
              text: s.offlineBanner,
              retryLabel: s.retry,
              onRetry: ctrl.refreshVehicleDetails,
            ),
            const SizedBox(height: 12),
          ],
          if (ctrl.loading && trips.isEmpty)
            LoadingStateView(label: s.loading)
          else if (ctrl.errorMessage != null && !ctrl.isOffline && trips.isEmpty)
            ErrorStateCard(
              title: s.errorTitle,
              message: ctrl.errorMessage!,
              retryLabel: s.retry,
              onRetry: ctrl.refreshVehicleDetails,
            )
          else if (ctrl.selectedVehicle == null)
            EmptyStateCard(
              icon: Icons.directions_car_outlined,
              title: s.noCarTitle,
              body: s.noCarBody,
              accent: c.primary,
            )
          else if (trips.isEmpty)
            EmptyStateCard(
              icon: Icons.route_rounded,
              title: s.noTripsTitle,
              body: s.noTripsBody,
              accent: c.primary,
            )
          else ...[
            // Summary strip from real recorded trips
            Row(
              children: [
                Expanded(
                  child: AuroraCard(
                    padding: const EdgeInsets.all(14),
                    radius: 18,
                    color: c.primarySoft.withValues(alpha: c.isDark ? 0.55 : 0.7),
                    borderColor: c.primary.withValues(alpha: 0.2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.totalTrips, style: c.body(11, color: c.textPrimary)),
                        const SizedBox(height: 3),
                        Text('${trips.length}', style: c.display(22, color: c.primary)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AuroraCard(
                    padding: const EdgeInsets.all(14),
                    radius: 18,
                    color: c.tealSoft.withValues(alpha: c.isDark ? 0.55 : 0.7),
                    borderColor: c.teal.withValues(alpha: 0.2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.totalDistance, style: c.body(11, color: c.textPrimary)),
                        const SizedBox(height: 3),
                        Text('${totalKm.toStringAsFixed(1)} km', style: c.display(22, color: c.teal)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...trips.map((trip) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _tripCard(context, c, s, ctrl, trip),
                )),
          ],
        ],
      ),
    );
  }

  Widget _tripCard(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    TripRecord trip,
  ) {
    final badgeFg = trip.isActive ? c.teal : c.primary;
    final badgeBg = trip.isActive ? c.tealSoft : c.primarySoft;

    return AuroraCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _TripDetailScreen(
            vehicleId: ctrl.selectedVehicle!.id,
            trip: trip,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(
                label: trip.isActive ? s.tripActive : s.tripCompleted,
                fg: badgeFg,
                bg: badgeBg,
                pulsing: trip.isActive,
              ),
              const Spacer(),
              Text(formatRelativeTime(trip.startedAt, isTamil: s.isTamil), style: c.body(11.5)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _metric(c, s.distance, '${trip.distanceKm.toStringAsFixed(2)} km')),
              Expanded(child: _metric(c, s.duration, formatDuration(trip.durationSec, isTamil: s.isTamil))),
              Expanded(
                child: _metric(
                  c,
                  s.avgSpeed,
                  trip.avgSpeedKmh != null ? '${trip.avgSpeedKmh!.toStringAsFixed(0)} km/h' : s.notAvailable,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.map_outlined, size: 14, color: c.primary),
              const SizedBox(width: 5),
              Text(s.tapForRoute, style: c.body(11.5, weight: FontWeight.w600, color: c.primary)),
              const Spacer(),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.textSecondary),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(AuroraColors c, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: c.body(10.5)),
        const SizedBox(height: 2),
        Text(value, style: c.display(14.5), maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

class _TripDetailScreen extends StatefulWidget {
  final String vehicleId;
  final TripRecord trip;
  const _TripDetailScreen({required this.vehicleId, required this.trip});

  @override
  State<_TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<_TripDetailScreen> {
  List<LocationPoint>? _points;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final pts = await context.read<AppController>().fetchTripRoute(
            widget.vehicleId,
            widget.trip.id,
          );
      if (mounted) setState(() => _points = pts);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);
    final t = widget.trip;

    return Scaffold(
      appBar: AppBar(title: Text(s.tripsTitle, style: c.display(18))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          if (_error != null)
            ErrorStateCard(
              title: s.errorTitle,
              message: _error!,
              retryLabel: s.retry,
              onRetry: _load,
            )
          else
            VehicleMapCard(
              liveState: null,
              routePoints: _points,
              colors: c,
              strings: s,
              height: 290,
            ),
          const SizedBox(height: 16),
          AuroraCard(
            child: Column(
              children: [
                _row(c, s.distance, '${t.distanceKm.toStringAsFixed(2)} km'),
                Divider(color: c.border, height: 22),
                _row(c, s.duration, formatDuration(t.durationSec, isTamil: s.isTamil)),
                Divider(color: c.border, height: 22),
                _row(c, s.avgSpeed, t.avgSpeedKmh != null ? '${t.avgSpeedKmh!.toStringAsFixed(1)} km/h' : s.notAvailable),
                Divider(color: c.border, height: 22),
                _row(c, s.maxSpeed, t.maxSpeedKmh != null ? '${t.maxSpeedKmh!.toStringAsFixed(1)} km/h' : s.notAvailable),
                Divider(color: c.border, height: 22),
                _row(c, s.routePoints, _points == null ? s.loading : '${_points!.length}'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(AuroraColors c, String label, String value) {
    return Row(
      children: [
        Expanded(child: Text(label, style: c.body(13))),
        Text(value, style: c.display(14.5)),
      ],
    );
  }
}
