import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../core/utils/time_utils.dart';
import '../../models/phase_models.dart';
import '../../services/app_controller.dart';
import '../../services/phase_api.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Formats a geofence radius cleanly as metres (< 1 km) or kilometres (>= 1 km).
String formatZoneRadius(int meters, {bool isTamil = false}) {
  if (meters >= 1000) {
    final km = meters / 1000.0;
    final label = (km % 1 == 0) ? km.toStringAsFixed(0) : km.toStringAsFixed(1);
    return isTamil ? '$label கிமீ' : '$label km';
  }
  return '$meters m';
}

double _zoomForZoneRadius(double radiusMeters) {
  if (radiusMeters <= 400) return 15.0;
  if (radiusMeters <= 1000) return 13.8;
  if (radiusMeters <= 2500) return 12.6;
  if (radiusMeters <= 6000) return 11.4;
  if (radiusMeters <= 12000) return 10.4;
  return 9.6;
}

/// Production Phase 2 Safety Screen — real Alerts, Geofences (flutter_map),
/// Rules (Overspeed, Night-Guard, Theft, Tamper), and Trusted Family Contacts
/// (strict snapshot-only privacy — never live tracking or trip history).
class SafetyScreen extends StatefulWidget {
  const SafetyScreen({super.key});

  @override
  State<SafetyScreen> createState() => _SafetyScreenState();
}

class _SafetyScreenState extends State<SafetyScreen> {
  int _section = 0; // 0: Alerts, 1: Geofences, 2: Rules, 3: Family
  bool _loading = false;
  String? _error;
  String? _loadedForVehicleId;

  List<AlertItem> _alerts = [];
  List<GeofenceItem> _geofences = [];
  AlertPrefs _prefs = const AlertPrefs();
  List<TrustedContact> _contacts = [];
  List<Map<String, dynamic>> _invites = [];
  List<AlertItem> _sharedAlerts = [];

  Future<void> _loadAll(AppController ctrl) async {
    final vid = ctrl.selectedVehicle?.id;
    final api = PhaseApi(ctrl.api);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _invites = await api.listMyInvites();
      _sharedAlerts = await api.listSharedAlerts();
      if (vid != null) {
        _alerts = await api.listAlerts(vid);
        _geofences = await api.listGeofences(vid);
        _prefs = await api.getAlertPrefs(vid);
        _contacts = await api.listContacts(vid);
        _loadedForVehicleId = vid;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);
    final ctrl = context.watch<AppController>();
    final vid = ctrl.selectedVehicle?.id;

    if (vid != null && vid != _loadedForVehicleId && !_loading && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadAll(ctrl);
      });
    }

    final tabs = s.isTamil
        ? ['எச்சரிக்கை', 'எல்லைகள்', 'விதிகள்', 'குடும்பம்']
        : ['Alerts', 'Zones', 'Rules', 'Family'];

    return RefreshIndicator(
      color: c.primary,
      onRefresh: () => _loadAll(ctrl),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text(s.safetyTitle, style: c.display(22)),
          const SizedBox(height: 12),
          // Section selector chips
          Row(
            children: List.generate(tabs.length, (i) {
              final selected = _section == i;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < tabs.length - 1 ? 6 : 0),
                  child: Material(
                    color: selected ? c.primary : c.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: selected ? c.primary : c.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _section = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Text(
                          tabs[i],
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: c.body(
                            11.5,
                            weight: FontWeight.w700,
                            color: selected ? (c.isDark ? const Color(0xFF0A0F1A) : Colors.white) : c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),
          if (_loading)
            LoadingStateView(label: s.loading)
          else if (_error != null)
            ErrorStateCard(
              title: s.errorTitle,
              message: _error!,
              retryLabel: s.retry,
              onRetry: () => _loadAll(ctrl),
            )
          else if (_section == 0)
            _buildAlertsSection(c, s, ctrl)
          else if (_section == 1)
            _buildGeofencesSection(context, c, s, ctrl)
          else if (_section == 2)
            _buildRulesSection(c, s, ctrl)
          else
            _buildFamilySection(context, c, s, ctrl),
        ],
      ),
    );
  }

  Widget _buildAlertsSection(AuroraColors c, AppStrings s, AppController ctrl) {
    final vid = ctrl.selectedVehicle?.id;
    final unread = _alerts.where((a) => !a.isRead).length;
    if (vid == null) {
      return EmptyStateCard(icon: Icons.directions_car_outlined, title: s.noCarTitle, body: s.noCarBody, accent: c.primary);
    }
    if (_alerts.isEmpty) {
      return EmptyStateCard(
        icon: Icons.notifications_none_rounded,
        title: s.isTamil ? 'எச்சரிக்கைகள் இல்லை' : 'All clear',
        body: s.isTamil ? 'எல்லை, திருட்டு அல்லது வேக எச்சரிக்கைகள் இங்கே தோன்றும்.' : 'Geofence, theft, tamper, and overspeed alerts appear here.',
        accent: c.teal,
      );
    }
    return Column(
      children: [
        if (unread > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  await PhaseApi(ctrl.api).markAllAlertsRead(vid);
                  _loadAll(ctrl);
                },
                icon: const Icon(Icons.done_all_rounded, size: 17),
                label: Text(s.isTamil ? 'அனைத்தும் படித்தவை' : 'Mark all read ($unread)'),
              ),
            ),
          ),
        ..._alerts.map((a) {
          final color = a.severity == 'critical' ? c.danger : (a.severity == 'warning' ? c.amber : c.primary);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AuroraCard(
              borderColor: a.isRead ? c.border : color.withValues(alpha: 0.45),
              onTap: a.isRead
                  ? null
                  : () async {
                      await PhaseApi(ctrl.api).markAlertRead(vid, a.id);
                      _loadAll(ctrl);
                    },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: color, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.isTamil ? a.titleTa : a.titleEn, style: c.display(14.5)),
                        const SizedBox(height: 2),
                        Text(s.isTamil ? a.bodyTa : a.bodyEn, style: c.body(12)),
                        const SizedBox(height: 4),
                        Text(formatRelativeTime(a.createdAt, isTamil: s.isTamil), style: c.body(10.5)),
                      ],
                    ),
                  ),
                  if (!a.isRead) Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildGeofencesSection(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    final vid = ctrl.selectedVehicle?.id;
    if (vid == null) {
      return EmptyStateCard(icon: Icons.directions_car_outlined, title: s.noCarTitle, body: s.noCarBody, accent: c.primary);
    }
    final circles = _geofences
        .where((g) => g.isActive)
        .map((g) => CircleMarker(
              point: LatLng(g.centerLat, g.centerLon),
              radius: g.radiusM.toDouble(),
              useRadiusInMeter: true,
              color: c.primary.withValues(alpha: 0.14),
              borderColor: c.primary,
              borderStrokeWidth: 2,
            ))
        .toList();

    return Column(
      children: [
        VehicleMapCard(
          liveState: ctrl.liveState,
          circles: circles,
          fallbackCenter: const LatLng(13.0827, 80.2707),
          zoom: 13,
          colors: c,
          strings: s,
          height: 220,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _openAddGeofenceSheet(context, c, s, ctrl, vid),
            icon: const Icon(Icons.add_location_alt_outlined, size: 19),
            label: Text(s.isTamil ? 'புதிய பாதுகாப்பு எல்லை' : 'Add safe zone', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 12),
        ..._geofences.map((g) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AuroraCard(
                child: Row(
                  children: [
                    Icon(Icons.radar_rounded, color: c.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.name, style: c.display(15)),
                          Text('${formatZoneRadius(g.radiusM, isTamil: s.isTamil)} • ${g.alertOnEnter ? "Enter" : ""}${g.alertOnEnter && g.alertOnExit ? " & " : ""}${g.alertOnExit ? "Exit" : ""}', style: c.body(12)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 20),
                      onPressed: () async {
                        await PhaseApi(ctrl.api).deleteGeofence(vid, g.id);
                        _loadAll(ctrl);
                      },
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _buildRulesSection(AuroraColors c, AppStrings s, AppController ctrl) {
    final vid = ctrl.selectedVehicle?.id;
    if (vid == null) {
      return EmptyStateCard(icon: Icons.directions_car_outlined, title: s.noCarTitle, body: s.noCarBody, accent: c.primary);
    }

    Future<void> save(Map<String, dynamic> patch) async {
      final updated = await PhaseApi(ctrl.api).updateAlertPrefs(vid, patch);
      if (mounted) setState(() => _prefs = updated);
    }

    return Column(
      children: [
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.isTamil ? 'திருட்டு / எதிர்பாராத நகர்வு' : 'Unexpected movement (theft)', style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary)),
                value: _prefs.theftAlertEnabled,
                onChanged: (v) => save({'theft_alert_enabled': v}),
              ),
              Divider(color: c.border, height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.isTamil ? 'இரவு காவல் (23:00–05:00)' : 'Night-Guard (11 PM – 5 AM IST)', style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary)),
                value: _prefs.nightGuardEnabled,
                onChanged: (v) => save({'night_guard_enabled': v}),
              ),
              Divider(color: c.border, height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.isTamil ? 'மின் துண்டிப்பு / டாம்பர்' : 'Power-cut / tamper alerts', style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary)),
                subtitle: Text(s.isTamil ? 'டிராக்கர் அனுப்பினால் மட்டுமே' : 'Fires only if tracker sends power status', style: c.body(11)),
                value: _prefs.tamperAlertEnabled,
                onChanged: (v) => save({'tamper_alert_enabled': v}),
              ),
              Divider(color: c.border, height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.isTamil ? 'அதிவேக எச்சரிக்கை' : 'Overspeed alerts', style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary)),
                value: _prefs.overspeedEnabled,
                onChanged: (v) => save({'overspeed_enabled': v}),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [50, 60, 80, 100].map((lim) {
                  final sel = _prefs.overspeedLimitKmh.round() == lim;
                  return ChoiceChip(
                    label: Text('$lim km/h'),
                    selected: sel,
                    selectedColor: c.primarySoft,
                    onSelected: (_) => save({'overspeed_limit_kmh': lim.toDouble()}),
                  );
                }).toList(),
              ),
              Divider(color: c.border, height: 22),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.isTamil ? 'திடீர் பிரேக் / வேக உயர்வு (GPS)' : 'Harsh brake & accel (GPS estimate)', style: c.body(13.5, weight: FontWeight.w700, color: c.textPrimary)),
                value: _prefs.drivingAlertsEnabled,
                onChanged: (v) => save({'driving_alerts_enabled': v}),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFamilySection(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    final vid = ctrl.selectedVehicle?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuroraCard(
          color: c.tealSoft.withValues(alpha: c.isDark ? 0.6 : 0.85),
          borderColor: c.teal.withValues(alpha: 0.3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_rounded, color: c.teal, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(s.safetyPrivacyNote, style: c.body(12, weight: FontWeight.w600, color: c.textPrimary))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (vid != null) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => _openInviteContactSheet(context, c, s, ctrl, vid),
              icon: const Icon(Icons.person_add_outlined, size: 19),
              label: Text(s.isTamil ? 'குடும்ப உறுப்பினரை அழைக்க' : 'Invite trusted contact', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 12),
          ..._contacts.map((ct) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AuroraCard(
                  child: Row(
                    children: [
                      Icon(Icons.person_outline_rounded, color: c.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ct.contactName?.isNotEmpty == true ? ct.contactName! : ct.contactEmail, style: c.display(14.5)),
                            Text('${ct.contactEmail} • ${ct.status}', style: c.body(11.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: c.danger, size: 20),
                        onPressed: () async {
                          await PhaseApi(ctrl.api).revokeContact(vid, ct.id);
                          _loadAll(ctrl);
                        },
                      ),
                    ],
                  ),
                ),
              )),
        ],
        if (_invites.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(s.isTamil ? 'எனக்கு வந்த அழைப்புகள்' : 'Invites for me', style: c.display(14.5)),
          const SizedBox(height: 8),
          ..._invites.map((inv) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AuroraCard(
                  child: Row(
                    children: [
                      Expanded(child: Text('${inv['status']}', style: c.body(13, color: c.textPrimary))),
                      if (inv['status'] == 'pending') ...[
                        TextButton(
                          onPressed: () async {
                            await PhaseApi(ctrl.api).respondInvite(inv['id'].toString(), 'decline');
                            _loadAll(ctrl);
                          },
                          child: Text(s.isTamil ? 'மறு' : 'Decline'),
                        ),
                        FilledButton(
                          onPressed: () async {
                            await PhaseApi(ctrl.api).respondInvite(inv['id'].toString(), 'accept');
                            _loadAll(ctrl);
                          },
                          child: Text(s.isTamil ? 'ஏற்க' : 'Accept'),
                        ),
                      ],
                    ],
                  ),
                ),
              )),
        ],
        if (_sharedAlerts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(s.isTamil ? 'பகிரப்பட்ட எச்சரிக்கைகள் (இடப் புகைப்படம் மட்டும்)' : 'Shared alerts (snapshot only)', style: c.display(14.5)),
          const SizedBox(height: 8),
          ..._sharedAlerts.map((a) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AuroraCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.isTamil ? a.titleTa : a.titleEn, style: c.display(14)),
                      Text(s.isTamil ? a.bodyTa : a.bodyEn, style: c.body(12)),
                      if (a.lat != null && a.lon != null)
                        Text('${a.lat!.toStringAsFixed(4)}, ${a.lon!.toStringAsFixed(4)}', style: c.body(11, color: c.teal, weight: FontWeight.w700)),
                    ],
                  ),
                ),
              )),
        ],
      ],
    );
  }

  void _openAddGeofenceSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    final start = ctrl.liveState?.hasCoordinates == true
        ? LatLng(ctrl.liveState!.latitude!, ctrl.liveState!.longitude!)
        : const LatLng(13.0827, 80.2707);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _AddGeofenceSheet(
        colors: c,
        strings: s,
        initialCenter: start,
        onCreate: (payload) async {
          await PhaseApi(ctrl.api).createGeofence(vid, payload);
          if (mounted) _loadAll(ctrl);
        },
      ),
    );
  }

  void _openInviteContactSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _InviteContactSheet(
        colors: c,
        strings: s,
        onInvite: (payload) async {
          await PhaseApi(ctrl.api).inviteContact(vid, payload);
          if (mounted) _loadAll(ctrl);
        },
      ),
    );
  }
}

class _AddGeofenceSheet extends StatefulWidget {
  final AuroraColors colors;
  final AppStrings strings;
  final LatLng initialCenter;
  final Future<void> Function(Map<String, dynamic>) onCreate;

  const _AddGeofenceSheet({
    required this.colors,
    required this.strings,
    required this.initialCenter,
    required this.onCreate,
  });

  @override
  State<_AddGeofenceSheet> createState() => _AddGeofenceSheetState();
}

class _AddGeofenceSheetState extends State<_AddGeofenceSheet> {
  static const double _minRadius = 50;
  static const double _maxRadius = 20000;

  final _nameCtrl = TextEditingController();
  final _radiusCtrl = TextEditingController(text: '300');
  final MapController _previewController = MapController();
  late LatLng _center = widget.initialCenter;
  double _radius = 300;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _radiusCtrl.dispose();
    _previewController.dispose();
    super.dispose();
  }

  void _setRadius(double meters, {bool updateText = true}) {
    final clamped = meters.clamp(_minRadius, _maxRadius);
    setState(() {
      _radius = clamped;
      _error = null;
      if (updateText) {
        _radiusCtrl.text = clamped.round().toString();
      }
    });
    try {
      _previewController.move(_center, _zoomForZoneRadius(clamped));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.isTamil ? 'பாதுகாப்பு எல்லை சேர்க்க' : 'Add safe zone', style: c.display(18)),
            const SizedBox(height: 10),
            TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'எல்லை பெயர் (எ.கா. வீடு)' : 'Zone name (e.g. Home)')),
            const SizedBox(height: 10),
            VehicleMapCard(
              liveState: null,
              fallbackCenter: _center,
              mapController: _previewController,
              zoom: _zoomForZoneRadius(_radius),
              height: 180,
              colors: c,
              strings: s,
              onTapMap: (pt) => setState(() => _center = pt),
              circles: [
                CircleMarker(
                  point: _center,
                  radius: _radius,
                  useRadiusInMeter: true,
                  color: c.primary.withValues(alpha: 0.16),
                  borderColor: c.primary,
                  borderStrokeWidth: 2,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${s.isTamil ? "ஆரம்" : "Radius"}: ${formatZoneRadius(_radius.round(), isTamil: s.isTamil)}',
                    style: c.body(13, weight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
                SizedBox(
                  width: 118,
                  child: TextField(
                    controller: _radiusCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: s.isTamil ? 'மீட்டர்' : 'Meters',
                      hintText: '50–20000',
                    ),
                    onChanged: (val) {
                      final parsed = int.tryParse(val);
                      if (parsed != null && parsed >= _minRadius && parsed <= _maxRadius) {
                        _setRadius(parsed.toDouble(), updateText: false);
                      }
                    },
                  ),
                ),
              ],
            ),
            Slider(
              min: _minRadius,
              max: _maxRadius,
              divisions: 399,
              value: _radius,
              onChanged: (v) => _setRadius(v),
            ),
            Wrap(
              spacing: 6,
              children: [300, 1000, 5000, 10000, 20000].map((m) {
                final sel = _radius.round() == m;
                return ChoiceChip(
                  label: Text(formatZoneRadius(m, isTamil: s.isTamil)),
                  selected: sel,
                  selectedColor: c.primarySoft,
                  onSelected: (_) => _setRadius(m.toDouble()),
                );
              }).toList(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: c.body(12, color: c.danger)),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving
                    ? null
                    : () async {
                        if (_nameCtrl.text.trim().isEmpty) {
                          setState(() => _error = s.isTamil ? 'எல்லை பெயரை உள்ளிடவும்.' : 'Enter a zone name.');
                          return;
                        }
                        final typed = int.tryParse(_radiusCtrl.text.trim());
                        if (typed == null || typed < _minRadius || typed > _maxRadius) {
                          setState(() => _error = s.isTamil
                              ? 'ஆரம் 50 முதல் 20000 மீட்டர் (20 கிமீ) வரை இருக்க வேண்டும்.'
                              : 'Radius must be between 50 m and 20,000 m (20 km).');
                          return;
                        }
                        setState(() => _saving = true);
                        try {
                          await widget.onCreate({
                            'name': _nameCtrl.text.trim(),
                            'center_lat': _center.latitude,
                            'center_lon': _center.longitude,
                            'radius_m': typed,
                            'alert_on_enter': true,
                            'alert_on_exit': true,
                          });
                          if (context.mounted) safePop(context);
                        } catch (e) {
                          if (mounted) setState(() { _saving = false; _error = e.toString(); });
                        }
                      },
                child: Text(s.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InviteContactSheet extends StatefulWidget {
  final AuroraColors colors;
  final AppStrings strings;
  final Future<void> Function(Map<String, dynamic>) onInvite;

  const _InviteContactSheet({required this.colors, required this.strings, required this.onInvite});

  @override
  State<_InviteContactSheet> createState() => _InviteContactSheetState();
}

class _InviteContactSheetState extends State<_InviteContactSheet> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.isTamil ? 'குடும்ப உறுப்பினரை அழைக்க' : 'Invite trusted contact', style: c.display(18)),
            const SizedBox(height: 6),
            Text(s.safetyPrivacyNote, style: c.body(11.5)),
            const SizedBox(height: 12),
            TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: s.fullNameLabel)),
            const SizedBox(height: 10),
            TextField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: s.emailLabel)),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: c.body(12, color: c.danger)),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final email = _emailCtrl.text.trim();
                        if (!email.contains('@')) {
                          setState(() => _error = s.invalidEmail);
                          return;
                        }
                        setState(() => _saving = true);
                        try {
                          await widget.onInvite({
                            'contact_name': _nameCtrl.text.trim(),
                            'contact_email': email,
                            'alert_types': ['theft', 'geofence_exit', 'tamper', 'night_guard'],
                          });
                          if (context.mounted) safePop(context);
                        } catch (e) {
                          if (mounted) setState(() { _saving = false; _error = e.toString(); });
                        }
                      },
                child: Text(s.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
