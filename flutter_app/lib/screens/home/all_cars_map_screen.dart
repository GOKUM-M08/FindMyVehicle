import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../core/utils/time_utils.dart';
import '../../models/vehicle_models.dart';
import '../../services/app_controller.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Shared status metadata helper for multi-car maps.
/// Maps `parked` to explicit "Stopped" wording so owners clearly see
/// moving / stopped / offline states.
(String, Color, Color) allCarsStatusMeta(String status, AuroraColors c, AppStrings s) {
  switch (status) {
    case 'moving':
      return (s.moving, c.teal, c.tealSoft);
    case 'idle':
      return (s.idle, c.amber, c.amberSoft);
    case 'parked':
      return (s.stoppedStatus, c.primary, c.primarySoft);
    case 'not_linked':
      return (s.notLinked, c.textSecondary, c.surfaceTint);
    default:
      return (s.offline, c.textSecondary, c.surfaceTint);
  }
}

/// Computes the combined (located, unlocated) partition for the logged-in
/// owner's vehicles. Vehicles without a tracker or without real coordinates
/// are NEVER given fake markers.
(List<(Vehicle, VehicleLiveState)>, List<Vehicle>) partitionVehiclesForMap(
  List<Vehicle> vehicles,
  Map<String, VehicleLiveState> liveStates,
) {
  final located = <(Vehicle, VehicleLiveState)>[];
  final unlocated = <Vehicle>[];
  for (final v in vehicles) {
    final live = liveStates[v.id];
    if (v.isLinked && live != null && live.hasCoordinates) {
      located.add((v, live));
    } else {
      unlocated.add(v);
    }
  }
  return (located, unlocated);
}

ColorFilter _darkOsmFilter() => const ColorFilter.matrix([
      -0.8, 0, 0, 0, 210,
      0, -0.8, 0, 0, 215,
      0, 0, -0.75, 0, 225,
      0, 0, 0, 1, 0,
    ]);

Widget _buildOsmAttribution(AuroraColors c, AppStrings s) {
  return Align(
    alignment: Alignment.bottomRight,
    child: Container(
      margin: const EdgeInsets.all(6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.border),
      ),
      child: Text(s.osmAttribution, style: c.body(9, weight: FontWeight.w500)),
    ),
  );
}

Widget _buildCarPinMarker({
  required Vehicle vehicle,
  required VehicleLiveState live,
  required AuroraColors colors,
  required AppStrings strings,
  required bool selected,
  VoidCallback? onTap,
}) {
  final (_, fg, _) = allCarsStatusMeta(live.status, colors, strings);
  final markerColor = selected ? colors.primary : fg;

  return GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 124),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: selected ? colors.primary : colors.surface.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? Colors.white : markerColor.withValues(alpha: 0.7),
              width: selected ? 1.8 : 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: colors.isDark ? 0.45 : 0.14),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected ? Colors.white : markerColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  vehicle.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: colors.body(
                    10.5,
                    weight: FontWeight.w700,
                    color: selected ? Colors.white : colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: selected ? 34 : 30,
          height: selected ? 34 : 30,
          decoration: BoxDecoration(
            color: markerColor,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: markerColor.withValues(alpha: 0.4),
                blurRadius: selected ? 14 : 9,
              ),
            ],
          ),
          child: Icon(
            Icons.directions_car_rounded,
            color: Colors.white,
            size: selected ? 18 : 15,
          ),
        ),
      ],
    ),
  );
}

CameraFit? _buildBoundsFit(List<LatLng> points, EdgeInsets padding) {
  if (points.length < 2) return null;
  final bounds = LatLngBounds.fromPoints(points);
  if (bounds.north == bounds.south && bounds.east == bounds.west) {
    return null;
  }
  return CameraFit.bounds(
    bounds: bounds,
    padding: padding,
    maxZoom: 15.5,
  );
}

/// Compact OpenStreetMap preview card for the Home screen showing all
/// owner cars that have a real location.
class AllCarsMapPreview extends StatefulWidget {
  final List<Vehicle> vehicles;
  final Map<String, VehicleLiveState> liveStates;
  final String? selectedVehicleId;
  final AuroraColors colors;
  final AppStrings strings;
  final double height;
  final VoidCallback onRefresh;
  final VoidCallback onViewFullMap;

  const AllCarsMapPreview({
    super.key,
    required this.vehicles,
    required this.liveStates,
    this.selectedVehicleId,
    required this.colors,
    required this.strings,
    this.height = 290,
    required this.onRefresh,
    required this.onViewFullMap,
  });

  @override
  State<AllCarsMapPreview> createState() => _AllCarsMapPreviewState();
}

class _AllCarsMapPreviewState extends State<AllCarsMapPreview> {
  final MapController _mapController = MapController();
  bool _mapReady = false;
  int _lastFittedCount = 0;

  @override
  void didUpdateWidget(covariant AllCarsMapPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final (located, _) = partitionVehiclesForMap(widget.vehicles, widget.liveStates);
    if (_mapReady && located.isNotEmpty && located.length != _lastFittedCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitAll(located));
    }
  }

  void _fitAll(List<(Vehicle, VehicleLiveState)> located) {
    if (!mounted || !_mapReady || located.isEmpty) return;
    _lastFittedCount = located.length;
    final pts = located.map((e) => LatLng(e.$2.latitude!, e.$2.longitude!)).toList();
    final fit = _buildBoundsFit(pts, const EdgeInsets.fromLTRB(44, 62, 44, 62));
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else {
      _mapController.move(pts.first, 14.5);
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    final (located, unlocated) = partitionVehiclesForMap(widget.vehicles, widget.liveStates);
    final pts = located.map((e) => LatLng(e.$2.latitude!, e.$2.longitude!)).toList();

    return Container(
      height: widget.height,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: c.border),
        boxShadow: c.softShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (located.isNotEmpty)
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: pts.first,
                  initialZoom: 14.5,
                  initialCameraFit: _buildBoundsFit(pts, const EdgeInsets.fromLTRB(44, 62, 44, 62)),
                  onMapReady: () {
                    _mapReady = true;
                    _lastFittedCount = located.length;
                  },
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom |
                        InteractiveFlag.drag |
                        InteractiveFlag.doubleTapZoom,
                  ),
                ),
                children: [
                  if (!VehicleMapCard.disableNetworkTilesForTest)
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.findmyvehicle.app',
                      maxZoom: 19,
                      tileBuilder: c.isDark
                          ? (context, tileWidget, tile) =>
                              ColorFiltered(colorFilter: _darkOsmFilter(), child: tileWidget)
                          : null,
                    )
                  else
                    ColoredBox(
                      color: c.mapBg,
                      child: CustomPaint(painter: _MapFallbackGridPainter(c)),
                    ),
                  MarkerLayer(
                    markers: located.map((entry) {
                      final (v, live) = entry;
                      return Marker(
                        point: LatLng(live.latitude!, live.longitude!),
                        width: 136,
                        height: 70,
                        alignment: Alignment.topCenter,
                        child: _buildCarPinMarker(
                          vehicle: v,
                          live: live,
                          colors: c,
                          strings: s,
                          selected: v.id == widget.selectedVehicleId,
                          onTap: widget.onViewFullMap,
                        ),
                      );
                    }).toList(),
                  ),
                  _buildOsmAttribution(c, s),
                ],
              )
            else
              _buildEmptyPreview(c, s),
            // Top bar overlay
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Row(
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
                        Text(
                          s.mapLiveTitle,
                          style: c.body(11, weight: FontWeight.w700, color: c.textPrimary),
                        ),
                        if (located.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${located.length}/${widget.vehicles.length}',
                              style: c.body(9.5, weight: FontWeight.w700, color: c.primary),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: c.surface.withValues(alpha: 0.94),
                    shape: CircleBorder(side: BorderSide(color: c.border)),
                    child: IconButton(
                      tooltip: s.refreshMap,
                      constraints: const BoxConstraints.tightFor(width: 38, height: 38),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.refresh_rounded, size: 19, color: c.primary),
                      onPressed: widget.onRefresh,
                    ),
                  ),
                ],
              ),
            ),
            // Bottom overlay: "View on map" button + optional unlocated pill
            Positioned(
              bottom: located.isNotEmpty ? 28 : 12,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  if (unlocated.isNotEmpty && located.isNotEmpty)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          '${unlocated.length} • ${s.noLocationYet}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: c.body(10.5, weight: FontWeight.w600, color: c.textSecondary),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Material(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(999),
                    elevation: 2,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: widget.onViewFullMap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.open_in_full_rounded, size: 15, color: Colors.white),
                            const SizedBox(width: 6),
                            Text(
                              s.viewOnMap,
                              style: c.body(11.5, weight: FontWeight.w700, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyPreview(AuroraColors c, AppStrings s) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _MapFallbackGridPainter(c)),
        Center(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.border, width: 2),
                  ),
                  child: Icon(Icons.location_searching_rounded, color: c.primary, size: 26),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    s.noLocationYet,
                    textAlign: TextAlign.center,
                    style: c.body(11.5, weight: FontWeight.w600, color: c.textPrimary),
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

/// Full-screen OpenStreetMap displaying ALL cars on the logged-in owner's
/// account. Trusted contacts never have access to these endpoints.
class AllCarsMapScreen extends StatefulWidget {
  final Duration refreshInterval;

  const AllCarsMapScreen({
    super.key,
    this.refreshInterval = const Duration(seconds: 10),
  });

  @override
  State<AllCarsMapScreen> createState() => _AllCarsMapScreenState();
}

class _AllCarsMapScreenState extends State<AllCarsMapScreen> {
  final MapController _mapController = MapController();
  Timer? _refreshTimer;
  String? _selectedCarId;
  bool _mapReady = false;
  bool _hasAutoFitted = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshNow();
    });
    _refreshTimer = Timer.periodic(widget.refreshInterval, (_) {
      if (mounted) _refreshNow();
    });
  }

  Future<void> _refreshNow() async {
    if (!mounted || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      await context.read<AppController>().refreshAllLiveStates();
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
        if (!_hasAutoFitted && _mapReady) {
          _fitToAllCars();
        }
      }
    }
  }

  void _fitToAllCars() {
    if (!mounted || !_mapReady) return;
    final ctrl = context.read<AppController>();
    final (located, _) = partitionVehiclesForMap(ctrl.vehicles, ctrl.liveStatesByVehicle);
    if (located.isEmpty) return;
    _hasAutoFitted = true;
    final pts = located.map((e) => LatLng(e.$2.latitude!, e.$2.longitude!)).toList();
    final fit = _buildBoundsFit(pts, const EdgeInsets.fromLTRB(56, 118, 56, 210));
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else {
      _mapController.move(pts.first, 15.0);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final prefs = context.watch<AppPreferences>();
    final s = AppStrings(prefs.isTamil);
    final ctrl = context.watch<AppController>();
    final states = Map<String, VehicleLiveState>.from(ctrl.liveStatesByVehicle);
    final selected = ctrl.selectedVehicle;
    if (selected != null && ctrl.liveState != null) {
      states.putIfAbsent(selected.id, () => ctrl.liveState!);
    }
    final (located, unlocated) = partitionVehiclesForMap(ctrl.vehicles, states);
    final pts = located.map((e) => LatLng(e.$2.latitude!, e.$2.longitude!)).toList();

    (Vehicle, VehicleLiveState)? selectedEntry;
    if (_selectedCarId != null) {
      for (final item in located) {
        if (item.$1.id == _selectedCarId) {
          selectedEntry = item;
          break;
        }
      }
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (located.isNotEmpty)
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: pts.first,
                initialZoom: 15.0,
                initialCameraFit: _buildBoundsFit(pts, const EdgeInsets.fromLTRB(56, 118, 56, 210)),
                onMapReady: () {
                  _mapReady = true;
                  _hasAutoFitted = true;
                },
                onTap: (_, _) {
                  if (_selectedCarId != null) {
                    setState(() => _selectedCarId = null);
                  }
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.pinchZoom |
                      InteractiveFlag.drag |
                      InteractiveFlag.doubleTapZoom,
                ),
              ),
              children: [
                if (!VehicleMapCard.disableNetworkTilesForTest)
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.findmyvehicle.app',
                    maxZoom: 19,
                    tileBuilder: c.isDark
                        ? (context, tileWidget, tile) =>
                            ColorFiltered(colorFilter: _darkOsmFilter(), child: tileWidget)
                        : null,
                  )
                else
                  ColoredBox(
                    color: c.mapBg,
                    child: CustomPaint(painter: _MapFallbackGridPainter(c)),
                  ),
                MarkerLayer(
                  markers: located.map((entry) {
                    final (v, live) = entry;
                    final isSelected = v.id == _selectedCarId;
                    return Marker(
                      point: LatLng(live.latitude!, live.longitude!),
                      width: 136,
                      height: 70,
                      alignment: Alignment.topCenter,
                      child: _buildCarPinMarker(
                        vehicle: v,
                        live: live,
                        colors: c,
                        strings: s,
                        selected: isSelected,
                        onTap: () => setState(() => _selectedCarId = v.id),
                      ),
                    );
                  }).toList(),
                ),
                SafeArea(
                  top: false,
                  child: _buildOsmAttribution(c, s),
                ),
              ],
            )
          else
            _buildNoLocationsState(c, s),

          // Top floating header bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Material(
                          color: c.surface.withValues(alpha: 0.96),
                          shape: CircleBorder(side: BorderSide(color: c.border)),
                          elevation: 1,
                          child: IconButton(
                            tooltip: s.cancel,
                            icon: Icon(Icons.arrow_back_rounded, color: c.textPrimary),
                            onPressed: () => safePop(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: c.surface.withValues(alpha: 0.96),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: c.border),
                              boxShadow: c.softShadow,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.allCarsMapTitle,
                                    style: c.display(15),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.primarySoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    s.carsOnMapCount(located.length),
                                    style: c.body(10.5, weight: FontWeight.w700, color: c.primary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: c.surface.withValues(alpha: 0.96),
                          shape: CircleBorder(side: BorderSide(color: c.border)),
                          elevation: 1,
                          child: IconButton(
                            tooltip: s.refreshMap,
                            icon: _refreshing
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: c.primary,
                                    ),
                                  )
                                : Icon(Icons.refresh_rounded, color: c.primary),
                            onPressed: _refreshNow,
                          ),
                        ),
                      ],
                    ),
                    if (ctrl.isOffline) ...[
                      const SizedBox(height: 8),
                      OfflineBanner(
                        text: s.offlineBanner,
                        retryLabel: s.retry,
                        onRetry: _refreshNow,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Fit-all floating button when cars exist
          if (located.isNotEmpty)
            Positioned(
              right: 14,
              bottom: selectedEntry != null
                  ? 235
                  : (unlocated.isNotEmpty ? 150 : 48),
              child: Material(
                color: c.surface.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(999),
                elevation: 2,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _fitToAllCars,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.fit_screen_rounded, size: 17, color: c.primary),
                        const SizedBox(width: 5),
                        Text(
                          s.fitAllCars,
                          style: c.body(11.5, weight: FontWeight.w700, color: c.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Bottom card: either tapped car details OR list of cars with "No location yet"
          Positioned(
            left: 14,
            right: 14,
            bottom: 28,
            child: SafeArea(
              top: false,
              child: selectedEntry != null
                  ? _buildSelectedCarCard(context, c, s, ctrl, selectedEntry.$1, selectedEntry.$2)
                  : (unlocated.isNotEmpty
                      ? _buildUnlocatedListCard(c, s, unlocated)
                      : const SizedBox.shrink()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoLocationsState(AuroraColors c, AppStrings s) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _MapFallbackGridPainter(c)),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: c.border),
                boxShadow: c.softShadow,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.location_off_rounded, color: c.primary, size: 28),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.noCarsWithLocationTitle,
                    textAlign: TextAlign.center,
                    style: c.display(16),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.noCarsWithLocationBody,
                    textAlign: TextAlign.center,
                    style: c.body(12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
        SafeArea(top: false, child: _buildOsmAttribution(c, s)),
      ],
    );
  }

  Widget _buildSelectedCarCard(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle vehicle,
    VehicleLiveState live,
  ) {
    final (statusLabel, fg, bg) = allCarsStatusMeta(live.status, c, s);
    final regText = (vehicle.regNumber != null && vehicle.regNumber!.trim().isNotEmpty)
        ? vehicle.regNumber!.trim()
        : s.notAvailable;
    final speedText = (live.isLive && live.speedKmh != null)
        ? '${live.speedKmh!.toStringAsFixed(0)} km/h'
        : s.notAvailable;
    final updatedText = formatRelativeTime(live.fixTime, isTamil: s.isTamil);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.border),
        boxShadow: c.softShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusPill(label: statusLabel, fg: fg, bg: bg, pulsing: live.isLive),
              const Spacer(),
              IconButton(
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.close_rounded, size: 19, color: c.textSecondary),
                onPressed: () => setState(() => _selectedCarId = null),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            vehicle.name,
            style: c.display(17),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _detailBox(c, s.regNoShort, regText, Icons.badge_outlined)),
              const SizedBox(width: 8),
              Expanded(child: _detailBox(c, s.speed, speedText, Icons.speed_rounded)),
              const SizedBox(width: 8),
              Expanded(child: _detailBox(c, s.lastUpdated, updatedText, Icons.schedule_rounded)),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              onPressed: () async {
                await ctrl.selectVehicle(vehicle.id);
                if (context.mounted) safePop(context);
              },
              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: Text(s.setActiveCar, style: c.body(13, weight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailBox(AuroraColors c, String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: c.surfaceTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: c.textSecondary),
              const SizedBox(width: 3),
              Flexible(
                child: Text(label, style: c.body(9.5), maxLines: 1, overflow: TextOverflow.ellipsis),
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

  Widget _buildUnlocatedListCard(AuroraColors c, AppStrings s, List<Vehicle> unlocated) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 132),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
        boxShadow: c.softShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.noLocationCarsTitle,
            style: c.body(11, weight: FontWeight.w700, color: c.textSecondary),
          ),
          const SizedBox(height: 6),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: unlocated.length,
              separatorBuilder: (_, _) => Divider(height: 10, color: c.border),
              itemBuilder: (_, idx) {
                final v = unlocated[idx];
                return Row(
                  children: [
                    Icon(Icons.location_off_outlined, size: 15, color: c.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        v.name,
                        style: c.body(12.5, weight: FontWeight.w700, color: c.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      s.noLocationYet,
                      style: c.body(11, weight: FontWeight.w600, color: c.textSecondary),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MapFallbackGridPainter extends CustomPainter {
  final AuroraColors c;
  _MapFallbackGridPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = c.mapBg);

    final road = Paint()
      ..color = c.mapRoad
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke;

    canvas.drawLine(Offset(0, size.height * 0.35), Offset(size.width, size.height * 0.25), road);
    canvas.drawLine(Offset(0, size.height * 0.7), Offset(size.width, size.height * 0.62), road);
    canvas.drawLine(Offset(size.width * 0.3, 0), Offset(size.width * 0.42, size.height), road);
    canvas.drawLine(Offset(size.width * 0.72, 0), Offset(size.width * 0.66, size.height), road);
  }

  @override
  bool shouldRepaint(covariant _MapFallbackGridPainter oldDelegate) =>
      oldDelegate.c.isDark != c.isDark;
}
