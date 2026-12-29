import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../models/phase_models.dart';
import '../../models/vehicle_models.dart';
import '../../services/app_controller.dart';
import '../../services/phase_api.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';
import 'ownership_panels.dart';

/// Production Vehicle screen with 4 working sub-sections:
/// Garage | Fuel | Docs | Care (plus hidden-in-release Phase 5 Engine Control).
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key});

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  int _section = 0; // 0: Garage, 1: Fuel, 2: Docs, 3: Care
  String? _loadedVehicleId;
  FuelPriceInfo? _fuelPrice;
  FuelEstimateInfo? _fuelEstimate;
  List<FuelLogItem> _fuelLogs = [];
  List<VehicleDocument> _docs = [];
  List<MaintenanceItem> _reminders = [];
  bool _engineEnabled = false;
  bool _engineSim = false;
  List<EngineCommandItem> _engineCmds = [];

  Future<void> _loadOwnership(AppController ctrl) async {
    final vid = ctrl.selectedVehicle?.id;
    if (vid == null) return;
    final api = PhaseApi(ctrl.api);
    try {
      final fp = await api.getFuelPrice(vid);
      final fe = await api.getFuelEstimate(vid);
      final fl = await api.listFuelLogs(vid);
      final docs = await api.listDocuments(vid);
      final rem = await api.listMaintenance(vid);
      final eng = await api.getEngineStatus(vid);
      if (!mounted) return;
      setState(() {
        _loadedVehicleId = vid;
        _fuelPrice = fp;
        _fuelEstimate = fe;
        _fuelLogs = fl;
        _docs = docs;
        _reminders = rem;
        _engineEnabled = eng['enabled'] == true;
        _engineSim = eng['simulation'] == true;
        _engineCmds = ((eng['commands'] as List?) ?? [])
            .map((e) => EngineCommandItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      });
    } catch (_) {
      // Keep UI functional with current loaded data; errors show via ctrl banner.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);
    final ctrl = context.watch<AppController>();
    final vid = ctrl.selectedVehicle?.id;

    if (vid != null && vid != _loadedVehicleId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadOwnership(ctrl);
      });
    }

    final tabs = s.isTamil ? ['கார்கள்', 'எரிபொருள்', 'ஆவணம்', 'சர்வீஸ்'] : ['Garage', 'Fuel', 'Docs', 'Care'];

    return RefreshIndicator(
      color: c.primary,
      onRefresh: () async {
        await ctrl.refreshAll();
        await _loadOwnership(ctrl);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              Expanded(child: Text(s.vehicleTitle, style: c.display(22))),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primarySoft,
                  foregroundColor: c.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _openAddOrEditCarSheet(context, c, s, ctrl),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addCarBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 4 section chips
          Row(
            children: List.generate(tabs.length, (i) {
              final sel = _section == i;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < tabs.length - 1 ? 6 : 0),
                  child: Material(
                    color: sel ? c.primary : c.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: sel ? c.primary : c.border),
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
                          style: c.body(11.5, weight: FontWeight.w700, color: sel ? (c.isDark ? const Color(0xFF0A0F1A) : Colors.white) : c.textPrimary),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 14),
          if (ctrl.vehicles.isEmpty)
            EmptyStateCard(
              icon: Icons.directions_car_outlined,
              title: s.noCarTitle,
              body: s.noCarBody,
              accent: c.primary,
              actionLabel: s.addCarBtn,
              onAction: () => _openAddOrEditCarSheet(context, c, s, ctrl),
            )
          else if (_section == 0)
            _buildGarage(context, c, s, ctrl)
          else if (_section == 1 && vid != null)
            FuelOwnershipPanel(
              c: c,
              s: s,
              ctrl: ctrl,
              vehicleId: vid,
              fuelPrice: _fuelPrice,
              fuelEstimate: _fuelEstimate,
              fuelLogs: _fuelLogs,
              onReload: () => _loadOwnership(ctrl),
            )
          else if (_section == 2 && vid != null)
            _buildDocs(context, c, s, ctrl, vid)
          else if (vid != null)
            _buildCare(context, c, s, ctrl, vid),
        ],
      ),
    );
  }

  Widget _buildGarage(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl) {
    final live = ctrl.liveState;
    final vid = ctrl.selectedVehicle?.id;
    return Column(
      children: [
        ...ctrl.vehicles.map((v) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _vehicleCard(context, c, s, ctrl, v),
            )),
        if (vid != null) ...[
          ParkingPinCard(c: c, s: s, vehicleId: vid),
          const SizedBox(height: 12),
        ],
        AuroraCard(
          child: Column(
            children: [
              _infoRow(c, Icons.water_drop_outlined, s.fuelLevelLabel, live?.fuelPct != null ? '${live!.fuelPct!.toStringAsFixed(0)}%' : s.notAvailable),
              Divider(color: c.border, height: 22),
              _infoRow(c, Icons.battery_charging_full_rounded, s.batteryLabel, live?.batteryV != null ? '${live!.batteryV!.toStringAsFixed(1)} V' : s.notAvailable),
              Divider(color: c.border, height: 22),
              _infoRow(c, Icons.build_outlined, s.faultCodesLabel, s.notAvailable),
            ],
          ),
        ),
        if (vid != null) ...[
          const SizedBox(height: 12),
          EngineControlPanel(
            c: c,
            s: s,
            ctrl: ctrl,
            vehicleId: vid,
            enabled: _engineEnabled,
            simulation: _engineSim,
            commands: _engineCmds,
            onReload: () => _loadOwnership(ctrl),
          ),
        ],
      ],
    );
  }

  Widget _buildDocs(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _openAddDocSheet(context, c, s, ctrl, vid),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(s.isTamil ? 'ஆவணம் சேர் (RC/FC/Insurance/PUC)' : 'Add document', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 12),
        if (_docs.isEmpty)
          EmptyStateCard(
            icon: Icons.description_outlined,
            title: s.isTamil ? 'ஆவணங்கள் இல்லை' : 'No documents yet',
            body: s.isTamil ? 'Insurance, PUC, RC, FC காலாவதி தேதிகளைச் சேர்க்கவும்.' : 'Add Insurance, PUC, RC, or FC expiry dates for renewal reminders.',
            accent: c.primary,
          )
        else
          ..._docs.map((d) {
            final color = d.status == 'expired' ? c.danger : (d.status == 'due_soon' ? c.amber : c.teal);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AuroraCard(
                child: Row(
                  children: [
                    Icon(Icons.verified_outlined, color: color, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.docType.toUpperCase(), style: c.display(14.5)),
                          Text('${d.expiryDate} • ${d.daysLeft < 0 ? "Expired" : "${d.daysLeft} days left"}', style: c.body(12, color: color, weight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 19),
                      onPressed: () async {
                        await PhaseApi(ctrl.api).deleteDocument(vid, d.id);
                        _loadOwnership(ctrl);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildCare(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _openAddReminderSheet(context, c, s, ctrl, vid),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(s.isTamil ? 'பராமரிப்பு நினைவூட்டல்' : 'Add service reminder', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 12),
        if (_reminders.isEmpty)
          EmptyStateCard(
            icon: Icons.handyman_outlined,
            title: s.isTamil ? 'நினைவூட்டல்கள் இல்லை' : 'No reminders yet',
            body: s.isTamil ? 'சர்வீஸ், ஆயில், டயர் மாற்ற தேதிகளைச் சேர்க்கவும்.' : 'Track service, oil changes, tyre checks, and custom tasks.',
            accent: c.primary,
          )
        else
          ..._reminders.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AuroraCard(
                  child: Row(
                    children: [
                      Checkbox(
                        value: r.isDone,
                        onChanged: (v) async {
                          await PhaseApi(ctrl.api).toggleMaintenance(vid, r.id, v == true);
                          _loadOwnership(ctrl);
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.title, style: c.display(14.5)),
                            Text('${r.category.toUpperCase()} • ${r.dueDate ?? s.notAvailable}', style: c.body(11.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 19),
                        onPressed: () async {
                          await PhaseApi(ctrl.api).deleteMaintenance(vid, r.id);
                          _loadOwnership(ctrl);
                        },
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  Widget _vehicleCard(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, Vehicle v) {
    final isSelected = ctrl.selectedVehicle?.id == v.id;
    return AuroraCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      borderColor: isSelected ? c.primary : c.border,
      borderWidth: isSelected ? 1.6 : 1,
      onTap: () => ctrl.selectVehicle(v.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CarBadgeArtwork(colors: c, height: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(v.name, style: c.display(16), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        if (isSelected) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(999)),
                            child: Text(s.active, style: c.body(9.5, weight: FontWeight.w700, color: c.primary)),
                          ),
                        ],
                      ],
                    ),
                    Text(v.regNumber?.isNotEmpty == true ? '${v.regNumber} • ${v.fuelType.toUpperCase()}' : '${v.city ?? s.notAvailable} • ${v.fuelType.toUpperCase()}', style: c.body(11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              IconButton(tooltip: s.edit, icon: Icon(Icons.edit_outlined, color: c.textSecondary, size: 20), onPressed: () => _openAddOrEditCarSheet(context, c, s, ctrl, existing: v)),
              IconButton(tooltip: s.delete, icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 20), onPressed: () => _confirmDelete(context, c, s, ctrl, v)),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(color: v.isLinked ? c.tealSoft : c.surfaceTint, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Icon(v.isLinked ? Icons.gps_fixed_rounded : Icons.gps_off_rounded, size: 16, color: v.isLinked ? c.teal : c.textSecondary),
                const SizedBox(width: 7),
                Expanded(child: Text(v.isLinked ? '${s.gpsTracker}: ${v.imei}' : '${s.gpsTracker}: ${s.notLinked}', style: c.body(12, weight: FontWeight.w600, color: v.isLinked ? c.teal : c.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: !v.isLinked
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: () => _openLinkTrackerSheet(context, c, s, ctrl, v),
                    icon: const Icon(Icons.add_link_rounded, size: 18),
                    label: Text(s.linkTrackerBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
                  )
                : OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(side: BorderSide(color: c.border), padding: const EdgeInsets.symmetric(vertical: 11), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: () => _confirmUnlink(context, c, s, ctrl, v),
                    icon: Icon(Icons.link_off_rounded, size: 18, color: c.textPrimary),
                    label: Text(s.unlinkTrackerBtn, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(AuroraColors c, IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 19, color: c.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: c.body(13, weight: FontWeight.w600, color: c.textPrimary))),
        Text(value, style: c.body(12)),
      ],
    );
  }

  void _openAddDocSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    String docType = 'insurance';
    final numCtrl = TextEditingController();
    final dateCtrl = TextEditingController();
    bool saving = false;
    String? err;
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.isTamil ? 'ஆவணம் சேர்' : 'Add document', style: c.display(18)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: ['insurance', 'puc', 'rc', 'fc'].map((t) => ChoiceChip(label: Text(t.toUpperCase()), selected: docType == t, onSelected: (_) => setM(() => docType = t))).toList(),
                ),
                const SizedBox(height: 10),
                TextField(controller: numCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'ஆவண எண் (விருப்பம்)' : 'Document number (optional)')),
                const SizedBox(height: 10),
                TextField(controller: dateCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'காலாவதி தேதி (YYYY-MM-DD)' : 'Expiry date (YYYY-MM-DD)')),
                if (err != null) ...[const SizedBox(height: 8), Text(err!, style: c.body(12, color: c.danger))],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final dt = dateCtrl.text.trim();
                            if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dt)) {
                              setM(() => err = 'Use YYYY-MM-DD format.');
                              return;
                            }
                            setM(() => saving = true);
                            try {
                              await PhaseApi(ctrl.api).createDocument(vid, {'doc_type': docType, 'doc_number': numCtrl.text.trim(), 'expiry_date': dt});
                              if (ctx.mounted) safePop(ctx);
                              _loadOwnership(ctrl);
                            } catch (e) {
                              if (ctx.mounted) setM(() { saving = false; err = e.toString(); });
                            }
                          },
                    child: Text(s.save),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openAddReminderSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, String vid) {
    String cat = 'service';
    final titleCtrl = TextEditingController();
    final dateCtrl = TextEditingController();
    bool saving = false;
    String? err;
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setM) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.isTamil ? 'பராமரிப்பு நினைவூட்டல்' : 'Add maintenance reminder', style: c.display(18)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: ['service', 'oil', 'tyres', 'custom'].map((t) => ChoiceChip(label: Text(t.toUpperCase()), selected: cat == t, onSelected: (_) => setM(() => cat = t))).toList(),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'தலைப்பு' : 'Title')),
                const SizedBox(height: 10),
                TextField(controller: dateCtrl, decoration: InputDecoration(labelText: s.isTamil ? 'தேதி (YYYY-MM-DD)' : 'Due date (YYYY-MM-DD, optional)')),
                if (err != null) ...[const SizedBox(height: 8), Text(err!, style: c.body(12, color: c.danger))],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (titleCtrl.text.trim().isEmpty) {
                              setM(() => err = 'Enter a title.');
                              return;
                            }
                            setM(() => saving = true);
                            try {
                              await PhaseApi(ctrl.api).createMaintenance(vid, {
                                'category': cat,
                                'title': titleCtrl.text.trim(),
                                if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateCtrl.text.trim())) 'due_date': dateCtrl.text.trim(),
                              });
                              if (ctx.mounted) safePop(ctx);
                              _loadOwnership(ctrl);
                            } catch (e) {
                              if (ctx.mounted) setM(() { saving = false; err = e.toString(); });
                            }
                          },
                    child: Text(s.save),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openAddOrEditCarSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, {Vehicle? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _AddOrEditCarSheet(colors: c, strings: s, ctrl: ctrl, existing: existing),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.carSaved)));
    }
  }

  Future<void> _openLinkTrackerSheet(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, Vehicle v) async {
    final linked = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (_) => _LinkTrackerSheet(colors: c, strings: s, ctrl: ctrl, vehicle: v),
    );
    if (linked == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.trackerLinked)));
    }
  }

  void _confirmDelete(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, Vehicle v) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(s.confirmDeleteTitle, style: c.display(18)),
        content: Text(s.confirmDeleteBody, style: c.body(13.5)),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: () async {
              safePop(ctx);
              await ctrl.deleteVehicle(v.id);
            },
            child: Text(s.delete),
          ),
        ],
      ),
    );
  }

  void _confirmUnlink(BuildContext context, AuroraColors c, AppStrings s, AppController ctrl, Vehicle v) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(s.confirmUnlinkTitle, style: c.display(18)),
        content: Text(s.confirmUnlinkBody, style: c.body(13.5)),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.amber, foregroundColor: Colors.white),
            onPressed: () async {
              safePop(ctx);
              await ctrl.unlinkTracker(v.id);
            },
            child: Text(s.unlinkTrackerBtn),
          ),
        ],
      ),
    );
  }
}

class _AddOrEditCarSheet extends StatefulWidget {
  final AuroraColors colors;
  final AppStrings strings;
  final AppController ctrl;
  final Vehicle? existing;
  const _AddOrEditCarSheet({required this.colors, required this.strings, required this.ctrl, this.existing});

  @override
  State<_AddOrEditCarSheet> createState() => _AddOrEditCarSheetState();
}

class _AddOrEditCarSheetState extends State<_AddOrEditCarSheet> {
  late final TextEditingController _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _regCtrl = TextEditingController(text: widget.existing?.regNumber ?? '');
  late final TextEditingController _cityCtrl = TextEditingController(text: widget.existing?.city ?? '');
  late final TextEditingController _mileageCtrl = TextEditingController(text: widget.existing?.mileageKmpl?.toString() ?? '');
  late String _fuelType = widget.existing?.fuelType ?? 'petrol';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _regCtrl.dispose();
    _cityCtrl.dispose();
    _mileageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final s = widget.strings;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = s.emptyCarName);
      return;
    }
    double? mileage;
    if (_mileageCtrl.text.trim().isNotEmpty) {
      mileage = double.tryParse(_mileageCtrl.text.trim());
      if (mileage == null || mileage <= 0) {
        setState(() => _error = s.invalidMileage);
        return;
      }
    }
    setState(() { _submitting = true; _error = null; });
    final err = widget.existing == null
        ? await widget.ctrl.addVehicle(name: name, regNumber: _regCtrl.text, city: _cityCtrl.text, mileageKmpl: mileage, fuelType: _fuelType)
        : await widget.ctrl.updateVehicle(widget.existing!.id, name: name, regNumber: _regCtrl.text, city: _cityCtrl.text, mileageKmpl: mileage, fuelType: _fuelType);
    if (!mounted) return;
    if (err != null) {
      setState(() { _submitting = false; _error = err; });
    } else {
      safePop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    const fuelOptions = [('petrol', 'Petrol'), ('diesel', 'Diesel'), ('cng', 'CNG'), ('ev', 'EV')];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text(widget.existing == null ? s.addCarBtn : s.editCarTitle, style: c.display(19)),
            const SizedBox(height: 14),
            TextField(controller: _nameCtrl, decoration: InputDecoration(labelText: s.carNameLabel)),
            const SizedBox(height: 10),
            TextField(controller: _regCtrl, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: s.regNumberLabel)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _cityCtrl, decoration: InputDecoration(labelText: s.cityLabel))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _mileageCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.mileageLabel))),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: fuelOptions.map((opt) {
                final sel = _fuelType == opt.$1;
                return ChoiceChip(
                  label: Text(opt.$2),
                  selected: sel,
                  selectedColor: c.primarySoft,
                  onSelected: _submitting ? null : (_) => setState(() => _fuelType = opt.$1),
                );
              }).toList(),
            ),
            if (_error != null) ...[const SizedBox(height: 10), Text(_error!, style: c.body(12, color: c.danger, weight: FontWeight.w600))],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: _submitting ? null : _submit,
                child: _submitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(s.save, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkTrackerSheet extends StatefulWidget {
  final AuroraColors colors;
  final AppStrings strings;
  final AppController ctrl;
  final Vehicle vehicle;
  const _LinkTrackerSheet({required this.colors, required this.strings, required this.ctrl, required this.vehicle});

  @override
  State<_LinkTrackerSheet> createState() => _LinkTrackerSheetState();
}

class _LinkTrackerSheetState extends State<_LinkTrackerSheet> {
  final _imeiCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _imeiCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final s = widget.strings;
    final imei = _imeiCtrl.text.replaceAll(RegExp(r'\s+'), '');
    final code = _codeCtrl.text.trim();
    if (!RegExp(r'^\d{8,20}$').hasMatch(imei)) {
      setState(() => _error = s.invalidImei);
      return;
    }
    if (code.isEmpty) {
      setState(() => _error = s.emptyCode);
      return;
    }
    setState(() { _submitting = true; _error = null; });
    final err = await widget.ctrl.linkTracker(widget.vehicle.id, imei, code);
    if (!mounted) return;
    if (err != null) {
      setState(() { _submitting = false; _error = err; });
    } else {
      safePop(context, true);
    }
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
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text(s.linkTrackerBtn, style: c.display(19)),
            const SizedBox(height: 4),
            Text(s.linkHint, style: c.body(12.5)),
            const SizedBox(height: 14),
            TextField(controller: _imeiCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: s.imeiLabel)),
            const SizedBox(height: 10),
            TextField(controller: _codeCtrl, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: s.activationCodeLabel)),
            if (_error != null) ...[const SizedBox(height: 10), Text(_error!, style: c.body(12, color: c.danger, weight: FontWeight.w600))],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: _submitting ? null : _submit,
                child: _submitting ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(s.linkTrackerBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
