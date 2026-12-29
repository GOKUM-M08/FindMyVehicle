import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../models/vehicle_models.dart';
import '../../services/app_controller.dart';
import '../../services/preferences_service.dart';
import '../../widgets/common_widgets.dart';

/// Redesigned Vehicle & Garage screen.
///
/// Crash fix: All modal bottom sheets are dedicated StatefulWidgets that:
///  - dispose their TextEditingControllers cleanly,
///  - lock the submit button while awaiting the API (no double-tap pop),
///  - use `safePop(context)` so `_history.isNotEmpty` can never trigger.
class VehicleScreen extends StatelessWidget {
  const VehicleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AuroraColors.of(context);
    final s = AppStrings(context.watch<AppPreferences>().isTamil);
    final ctrl = context.watch<AppController>();
    final live = ctrl.liveState;

    return RefreshIndicator(
      color: c.primary,
      onRefresh: ctrl.refreshAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.vehicleTitle, style: c.display(22)),
                    Text(s.vehicleSubtitle, style: c.body(12.5)),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primarySoft,
                  foregroundColor: c.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _openAddOrEditCarSheet(context, c, s, ctrl),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addCarBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (ctrl.isOffline) ...[
            OfflineBanner(
              text: s.offlineBanner,
              retryLabel: s.retry,
              onRetry: ctrl.refreshAll,
            ),
            const SizedBox(height: 12),
          ],
          if (ctrl.loading && ctrl.vehicles.isEmpty)
            LoadingStateView(label: s.loading)
          else if (ctrl.errorMessage != null && !ctrl.isOffline && ctrl.vehicles.isEmpty)
            ErrorStateCard(
              title: s.errorTitle,
              message: ctrl.errorMessage!,
              retryLabel: s.retry,
              onRetry: ctrl.refreshAll,
            )
          else if (ctrl.vehicles.isEmpty)
            EmptyStateCard(
              icon: Icons.directions_car_outlined,
              title: s.noCarTitle,
              body: s.noCarBody,
              accent: c.primary,
              actionLabel: s.addCarBtn,
              onAction: () => _openAddOrEditCarSheet(context, c, s, ctrl),
            )
          else ...[
            ...ctrl.vehicles.map((v) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _vehicleCard(context, c, s, ctrl, v),
                )),
            const SizedBox(height: 6),
            Text(s.healthSection, style: c.display(15)),
            const SizedBox(height: 10),
            AuroraCard(
              child: Column(
                children: [
                  _infoRow(
                    c,
                    Icons.water_drop_outlined,
                    s.fuelLevelLabel,
                    live?.fuelPct != null ? '${live!.fuelPct!.toStringAsFixed(0)}%' : s.notAvailable,
                  ),
                  Divider(color: c.border, height: 22),
                  _infoRow(
                    c,
                    Icons.battery_charging_full_rounded,
                    s.batteryLabel,
                    live?.batteryV != null ? '${live!.batteryV!.toStringAsFixed(1)} V' : s.notAvailable,
                  ),
                  Divider(color: c.border, height: 22),
                  _infoRow(c, Icons.build_outlined, s.faultCodesLabel, s.notAvailable),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(s.careSection, style: c.display(15)),
            const SizedBox(height: 10),
            AuroraCard(
              child: Column(
                children: [
                  _infoRow(c, Icons.description_outlined, s.docsLabel, s.phase3Label),
                  Divider(color: c.border, height: 22),
                  _infoRow(c, Icons.handyman_outlined, s.maintLabel, s.phase3Label),
                  Divider(color: c.border, height: 22),
                  _infoRow(c, Icons.power_settings_new_rounded, s.engineCutoffLabel, s.engineCutoffOff, accent: c.amber),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _vehicleCard(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle v,
  ) {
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
                        Flexible(
                          child: Text(
                            v.name,
                            style: c.display(16),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(s.active, style: c.body(9.5, weight: FontWeight.w700, color: c.primary)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      v.regNumber?.isNotEmpty == true
                          ? '${v.regNumber} • ${v.fuelType.toUpperCase()}'
                          : '${v.city ?? s.notAvailable} • ${v.fuelType.toUpperCase()}',
                      style: c.body(11.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: s.edit,
                icon: Icon(Icons.edit_outlined, color: c.textSecondary, size: 20),
                onPressed: () => _openAddOrEditCarSheet(context, c, s, ctrl, existing: v),
              ),
              IconButton(
                tooltip: s.delete,
                icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 20),
                onPressed: () => _confirmDelete(context, c, s, ctrl, v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: v.isLinked ? c.tealSoft : c.surfaceTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  v.isLinked ? Icons.gps_fixed_rounded : Icons.gps_off_rounded,
                  size: 16,
                  color: v.isLinked ? c.teal : c.textSecondary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    v.isLinked ? '${s.gpsTracker}: ${v.imei}' : '${s.gpsTracker}: ${s.notLinked}',
                    style: c.body(
                      12,
                      weight: FontWeight.w600,
                      color: v.isLinked ? c.teal : c.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!v.isLinked)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _openLinkTrackerSheet(context, c, s, ctrl, v),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: Text(s.linkTrackerBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _confirmUnlink(context, c, s, ctrl, v),
                icon: Icon(Icons.link_off_rounded, size: 18, color: c.textPrimary),
                label: Text(s.unlinkTrackerBtn, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(AuroraColors c, IconData icon, String label, String value, {Color? accent}) {
    return Row(
      children: [
        Icon(icon, size: 19, color: accent ?? c.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: c.body(13, weight: FontWeight.w600, color: c.textPrimary))),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            style: c.body(12, color: accent ?? c.textSecondary, weight: accent != null ? FontWeight.w700 : FontWeight.w500),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Future<void> _openAddOrEditCarSheet(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl, {
    Vehicle? existing,
  }) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _AddOrEditCarSheet(colors: c, strings: s, ctrl: ctrl, existing: existing),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.carSaved)));
    }
  }

  Future<void> _openLinkTrackerSheet(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle v,
  ) async {
    final linked = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _LinkTrackerSheet(colors: c, strings: s, ctrl: ctrl, vehicle: v),
    );
    if (linked == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.trackerLinked)));
    }
  }

  void _confirmDelete(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle v,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(s.confirmDeleteTitle, style: c.display(18)),
        content: Text(s.confirmDeleteBody, style: c.body(13.5)),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: () async {
              safePop(ctx);
              final err = await ctrl.deleteVehicle(v.id);
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              }
            },
            child: Text(s.delete),
          ),
        ],
      ),
    );
  }

  void _confirmUnlink(
    BuildContext context,
    AuroraColors c,
    AppStrings s,
    AppController ctrl,
    Vehicle v,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(s.confirmUnlinkTitle, style: c.display(18)),
        content: Text(s.confirmUnlinkBody, style: c.body(13.5)),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.amber,
              foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
            ),
            onPressed: () async {
              safePop(ctx);
              final err = await ctrl.unlinkTracker(v.id);
              if (err != null && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
              }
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

  const _AddOrEditCarSheet({
    required this.colors,
    required this.strings,
    required this.ctrl,
    this.existing,
  });

  @override
  State<_AddOrEditCarSheet> createState() => _AddOrEditCarSheetState();
}

class _AddOrEditCarSheetState extends State<_AddOrEditCarSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _regCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _mileageCtrl;
  late String _fuelType;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final v = widget.existing;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _regCtrl = TextEditingController(text: v?.regNumber ?? '');
    _cityCtrl = TextEditingController(text: v?.city ?? '');
    _mileageCtrl = TextEditingController(
      text: v?.mileageKmpl != null ? v!.mileageKmpl!.toString() : '',
    );
    _fuelType = v?.fuelType ?? 'petrol';
  }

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
    final mileageRaw = _mileageCtrl.text.trim();
    double? mileage;
    if (mileageRaw.isNotEmpty) {
      mileage = double.tryParse(mileageRaw);
      if (mileage == null || mileage <= 0) {
        setState(() => _error = s.invalidMileage);
        return;
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final err = widget.existing == null
        ? await widget.ctrl.addVehicle(
            name: name,
            regNumber: _regCtrl.text,
            city: _cityCtrl.text,
            mileageKmpl: mileage,
            fuelType: _fuelType,
          )
        : await widget.ctrl.updateVehicle(
            widget.existing!.id,
            name: name,
            regNumber: _regCtrl.text,
            city: _cityCtrl.text,
            mileageKmpl: mileage,
            fuelType: _fuelType,
          );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
    } else {
      safePop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final s = widget.strings;
    const fuelOptions = [
      ('petrol', 'Petrol'),
      ('diesel', 'Diesel'),
      ('cng', 'CNG'),
      ('ev', 'EV'),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.existing == null ? s.addCarBtn : s.editCarTitle, style: c.display(19)),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: s.carNameLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _regCtrl,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: s.regNumberLabel),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cityCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: s.cityLabel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _mileageCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: s.mileageLabel),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(s.fuelTypeLabel, style: c.body(12, weight: FontWeight.w600, color: c.textPrimary)),
            const SizedBox(height: 8),
            // Pill selector replaces nested popup dropdown (cleaner & zero nested route pop risk).
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: fuelOptions.map((opt) {
                final selected = _fuelType == opt.$1;
                return ChoiceChip(
                  label: Text(opt.$2),
                  selected: selected,
                  selectedColor: c.primarySoft,
                  labelStyle: c.body(
                    12.5,
                    weight: FontWeight.w700,
                    color: selected ? c.primary : c.textPrimary,
                  ),
                  side: BorderSide(color: selected ? c.primary : c.border),
                  onSelected: _submitting ? null : (_) => setState(() => _fuelType = opt.$1),
                );
              }).toList(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.dangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: c.body(12, color: c.danger, weight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(s.save, style: const TextStyle(fontWeight: FontWeight.w700)),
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

  const _LinkTrackerSheet({
    required this.colors,
    required this.strings,
    required this.ctrl,
    required this.vehicle,
  });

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

    setState(() {
      _submitting = true;
      _error = null;
    });

    final err = await widget.ctrl.linkTracker(widget.vehicle.id, imei, code);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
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
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(s.linkTrackerBtn, style: c.display(19)),
            const SizedBox(height: 4),
            Text(s.linkHint, style: c.body(12.5)),
            const SizedBox(height: 14),
            TextField(
              controller: _imeiCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: s.imeiLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: s.activationCodeLabel),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.dangerSoft, borderRadius: BorderRadius.circular(12)),
                child: Text(_error!, style: c.body(12, color: c.danger, weight: FontWeight.w600)),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(s.linkTrackerBtn, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
