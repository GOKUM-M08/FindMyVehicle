import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../core/utils/time_utils.dart';
import '../../models/vehicle_models.dart';
import '../../services/app_controller.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';
import '../assistant/assistant_sheet.dart';

/// Aurora Slate v2 Home screen (Android portrait, 360–430dp).
///
/// Visual hierarchy optimized for first-time car owners:
///   1. Clean header + Voice button (opens Assistant)
///   2. Hero Car Status Card (status pill, live speed, ignition, updated time, car artwork)
///   3. Large Live Map Card (290px) with floating refresh & coordinate pills
///   4. Quick Actions strip (5 large circular tap targets)
///   5. Today at a glance (2×2 KPI grid — honest "Not available" / "Estimate" labels)
class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final prefs = context.watch<AppPreferences>();
    final s = AppStrings(prefs.isTamil);
    final ctrl = context.watch<AppController>();
    final vehicle = ctrl.selectedVehicle;

    return RefreshIndicator(
      color: c.primary,
      onRefresh: ctrl.refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _buildHeader(context, c, s, ctrl),
          const SizedBox(height: 14),
          if (ctrl.isOffline) ...[
            OfflineBanner(
              text: s.offlineBanner,
              retryLabel: s.retry,
              onRetry: ctrl.refreshAll,
            ),
            const SizedBox(height: 12),
          ],
          if (ctrl.loading && vehicle == null)
            LoadingStateView(label: s.loading)
          else if (ctrl.errorMessage != null && !ctrl.isOffline && vehicle == null)
            ErrorStateCard(
              title: s.errorTitle,
              message: ctrl.errorMessage!,
              retryLabel: s.retry,
              onRetry: ctrl.refreshAll,
            )
          else if (vehicle == null)
            EmptyStateCard(
              icon: Icons.directions_car_outlined,
              title: s.noCarTitle,
              body: s.noCarBody,
              accent: c.primary,
              actionLabel: s.addCarBtn,
              onAction: () => onNavigateTab(3),
            )
          else ...[
            // 1. CAR STATUS FIRST
            _buildCarStatusHero(context, c, s, ctrl, vehicle),
            const SizedBox(height: 14),
            // 2. LARGE LIVE MAP
            _buildHeroMap(context, c, s, ctrl),
            const SizedBox(height: 18),
            // 3. QUICK ACTIONS
            Text(s.quickActions, style: c.display(15)),
            const SizedBox(height: 10),
            _buildQuickActions(context, c, s, ctrl),
            const SizedBox(height: 18),
            // 4. TODAY AT A GLANCE
            Text(s.overviewTitle, style: c.display(15)),
            const SizedBox(height: 10),
            _buildSummaryGrid(c, s, ctrl.todaySummary),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
  ) {
    final name = ctrl.userName?.trim();
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (name != null && name.isNotEmpty) ? '${s.greetingMorning}, $name' : s.greetingMorning,
                style: c.body(12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(s.appName, style: c.display(22)),
            ],
          ),
        ),
        Material(
          color: c.primarySoft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showAssistantSheet(context, s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mic_rounded, size: 18, color: c.primary),
                  const SizedBox(width: 5),
                  Text(s.voiceBtn, style: c.body(12.5, weight: FontWeight.w700, color: c.primary)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCarStatusHero(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle vehicle,
  ) {
    final live = ctrl.liveState;
    final statusKey = !vehicle.isLinked ? 'not_linked' : (live?.status ?? 'offline');
    final (label, fg, bg) = statusMeta(statusKey, c, s);
    final isLive = live?.isLive == true;
    final speedText = (isLive && live?.speedKmh != null)
        ? '${live!.speedKmh!.toStringAsFixed(0)} km/h'
        : s.notAvailable;
    final ignText = live?.ignition == null
        ? s.notAvailable
        : (live!.ignition! ? s.ignitionOn : s.ignitionOff);
    final updatedText = formatRelativeTime(live?.fixTime, isTamil: s.isTamil);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: c.isDark
              ? [const Color(0xFF19223B), const Color(0xFF0F242D)]
              : [const Color(0xFFECEEFF), const Color(0xFFE7F9F5)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: c.border),
        boxShadow: c.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(label: label, fg: fg, bg: bg, pulsing: isLive),
              const Spacer(),
              if (ctrl.vehicles.length > 1)
                Material(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _showCarPicker(context, c, s, ctrl),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(s.switchCar, style: c.body(11, weight: FontWeight.w700, color: c.primary)),
                          const SizedBox(width: 2),
                          Icon(Icons.expand_more_rounded, size: 15, color: c.primary),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.name, style: c.display(19), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(
                      vehicle.regNumber?.isNotEmpty == true
                          ? '${vehicle.regNumber} • ${s.gpsTracker}'
                          : s.gpsTracker,
                      style: c.body(12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              CarBadgeArtwork(colors: c, height: 48),
            ],
          ),
          if (!vehicle.isLinked) ...[
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onNavigateTab(3),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: c.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add_link_rounded, size: 16, color: c.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.linkNowHint,
                        style: c.body(11.5, weight: FontWeight.w600, color: c.primary),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: c.primary),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _statTile(c, s.speed, speedText, Icons.speed_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _statTile(c, s.ignition, ignText, Icons.key_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _statTile(c, s.lastUpdated, updatedText, Icons.schedule_rounded)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statTile(AuroraColors c, String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: c.isDark ? 0.85 : 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: c.textSecondary),
              const SizedBox(width: 3),
              Expanded(
                child: Text(label, style: c.body(10), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: c.body(11.5, weight: FontWeight.w700, color: c.textPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildHeroMap(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
  ) {
    final live = ctrl.liveState;
    final hasFix = live?.hasCoordinates == true;

    return VehicleMapCard(
      liveState: live,
      colors: c,
      strings: s,
      height: 290,
      topOverlay: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: c.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: c.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.map_rounded, size: 14, color: c.primary),
                const SizedBox(width: 5),
                Text(s.mapLiveTitle, style: c.body(11, weight: FontWeight.w700, color: c.textPrimary)),
              ],
            ),
          ),
          const Spacer(),
          if (hasFix) ...[
            Material(
              color: c.surface.withValues(alpha: 0.94),
              shape: CircleBorder(side: BorderSide(color: c.border)),
              child: IconButton(
                tooltip: s.isTamil ? 'இடத்தைப் பகிர்' : 'Share location',
                constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.share_location_rounded, size: 18, color: c.teal),
                onPressed: () {
                  final lat = live!.latitude!.toStringAsFixed(5);
                  final lon = live.longitude!.toStringAsFixed(5);
                  final name = ctrl.selectedVehicle?.name ?? s.appName;
                  SharePlus.instance.share(
                    ShareParams(
                      text: '$name location snapshot: $lat, $lon (https://www.openstreetmap.org/?mlat=$lat&mlon=$lon#map=16/$lat/$lon)',
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
          ],
          Material(
            color: c.surface.withValues(alpha: 0.94),
            shape: CircleBorder(side: BorderSide(color: c.border)),
            child: IconButton(
              tooltip: s.refreshMap,
              constraints: const BoxConstraints.tightFor(width: 38, height: 38),
              padding: EdgeInsets.zero,
              icon: Icon(Icons.refresh_rounded, size: 19, color: c.primary),
              onPressed: ctrl.refreshLiveOnly,
            ),
          ),
        ],
      ),
      bottomOverlay: hasFix
          ? Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: c.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Text(
                  '${s.coordsLabel}: ${live!.latitude!.toStringAsFixed(4)}, ${live.longitude!.toStringAsFixed(4)}',
                  style: c.body(11, weight: FontWeight.w600, color: c.textPrimary),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildQuickActions(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
  ) {
    final actions = [
      (Icons.my_location_rounded, s.qaLocate, c.primary, c.primarySoft, () => ctrl.refreshLiveOnly()),
      (Icons.route_rounded, s.qaTrips, c.teal, c.tealSoft, () => onNavigateTab(1)),
      (Icons.shield_outlined, s.qaSafety, c.amber, c.amberSoft, () => onNavigateTab(2)),
      (Icons.directions_car_outlined, s.qaVehicle, c.primary, c.primarySoft, () => onNavigateTab(3)),
      (Icons.mic_rounded, s.qaVoice, c.teal, c.tealSoft, () => showAssistantSheet(context, s)),
    ];

    return Row(
      children: actions.map((item) {
        return Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: item.$5,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.border),
                      boxShadow: c.softShadow,
                    ),
                    child: Icon(item.$1, color: item.$3, size: 22),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: c.body(11, weight: FontWeight.w600, color: c.textPrimary),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSummaryGrid(AuroraColors c, AppStrings s, TodaySummary? summary) {
    final tripsText = summary == null
        ? s.notAvailable
        : s.tripsCountValue(summary.tripCount, summary.distanceKm);
    final fuelText = summary?.fuelCostEstimate != null
        ? '₹${summary!.fuelCostEstimate!.toStringAsFixed(0)}'
        : s.notAvailable;
    final alertsText = summary?.alertsCount != null
        ? '${summary!.alertsCount}'
        : s.notAvailable;
    final renewalText = (summary?.nextRenewal != null && summary!.nextRenewal!.isNotEmpty)
        ? summary.nextRenewal!
        : s.notAvailable;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                c,
                icon: Icons.route_rounded,
                title: s.todaysTrips,
                value: tripsText,
                note: s.liveStatus,
                accent: c.primary,
                onTap: () => onNavigateTab(1),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                c,
                icon: Icons.local_gas_station_rounded,
                title: s.fuelCost,
                value: fuelText,
                note: s.isTamil ? 'மதிப்பீடு' : 'Estimate',
                accent: c.teal,
                onTap: () => onNavigateTab(3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _kpiCard(
                c,
                icon: Icons.notifications_none_rounded,
                title: s.alerts,
                value: alertsText,
                note: s.isTamil ? 'படிக்காதவை' : 'Unread',
                accent: c.amber,
                onTap: () => onNavigateTab(2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _kpiCard(
                c,
                icon: Icons.event_available_rounded,
                title: s.nextRenewal,
                value: renewalText,
                note: s.isTamil ? 'ஆவணம்' : 'Renewal',
                accent: c.primary,
                onTap: () => onNavigateTab(3),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _kpiCard(
    AuroraColors c, {
    required IconData icon,
    required String title,
    required String value,
    required String note,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return AuroraCard(
      padding: const EdgeInsets.all(14),
      radius: 20,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(height: 10),
          Text(title, style: c.body(11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          Text(value, style: c.display(14.5), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            note,
            style: c.body(10, color: accent, weight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _showCarPicker(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Text(s.vehicleTitle, style: c.display(18)),
              const SizedBox(height: 10),
              ...ctrl.vehicles.map((v) {
                final selected = ctrl.selectedVehicle?.id == v.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    tileColor: selected ? c.primarySoft : null,
                    leading: Icon(
                      Icons.directions_car_rounded,
                      color: selected ? c.primary : c.textSecondary,
                    ),
                    title: Text(v.name, style: c.body(14, weight: FontWeight.w700, color: c.textPrimary)),
                    subtitle: Text(v.regNumber ?? s.gpsTracker, style: c.body(12)),
                    trailing: selected ? Icon(Icons.check_circle_rounded, color: c.primary) : null,
                    onTap: () {
                      ctrl.selectVehicle(v.id);
                      safePop(ctx);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
