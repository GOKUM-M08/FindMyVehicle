import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/aurora_theme.dart';
import '../../core/utils/safe_nav.dart';
import '../../models/phase_models.dart';
import '../../services/app_controller.dart';
import '../../services/phase_api.dart';
import '../../widgets/common_widgets.dart';

/// Phase 3 Fuel & Costs panel: daily city fuel price (with date/stale badge),
/// Estimate trip fuel cost, real owner fill-up logs & spend chart.
class FuelOwnershipPanel extends StatelessWidget {
  final AuroraColors c;
  final AppStrings s;
  final AppController ctrl;
  final String vehicleId;
  final FuelPriceInfo? fuelPrice;
  final FuelEstimateInfo? fuelEstimate;
  final List<FuelLogItem> fuelLogs;
  final VoidCallback onReload;

  const FuelOwnershipPanel({
    super.key,
    required this.c,
    required this.s,
    required this.ctrl,
    required this.vehicleId,
    required this.fuelPrice,
    required this.fuelEstimate,
    required this.fuelLogs,
    required this.onReload,
  });

  @override
  Widget build(BuildContext context) {
    final totalSpent = fuelLogs.fold<double>(0, (acc, f) => acc + f.totalCost);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Daily fuel price (fetched by backend only — never scraped or faked)
        AuroraCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.local_gas_station_rounded, color: c.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.isTamil ? 'இன்றைய எரிபொருள் விலை' : 'City fuel price',
                      style: c.display(15),
                    ),
                  ),
                  if (fuelPrice?.isStale == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: c.amberSoft, borderRadius: BorderRadius.circular(999)),
                      child: Text(s.isTamil ? 'பழையது' : 'Last saved', style: c.body(10, color: c.amber, weight: FontWeight.w700)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (fuelPrice == null || !fuelPrice!.available)
                Text(s.notAvailable, style: c.body(13))
              else ...[
                Row(
                  children: [
                    Expanded(child: _miniPrice(c, s.isTamil ? 'பெட்ரோல்' : 'Petrol', fuelPrice!.petrolPrice)),
                    const SizedBox(width: 10),
                    Expanded(child: _miniPrice(c, s.isTamil ? 'டீசல்' : 'Diesel', fuelPrice!.dieselPrice)),
                  ],
                ),
                const SizedBox(height: 6),
                Text('${fuelPrice!.city ?? ''} • ${fuelPrice!.priceDate ?? ''}', style: c.body(11)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Trip fuel cost ESTIMATE
        AuroraCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s.fuelCost} (${s.isTamil ? "மதிப்பீடு" : "Estimate"})', style: c.display(14.5)),
                    const SizedBox(height: 3),
                    Text(
                      (fuelEstimate?.available == true && fuelEstimate?.todayEstimateInr != null)
                          ? '₹${fuelEstimate!.todayEstimateInr!.toStringAsFixed(0)} (${fuelEstimate!.todayDistanceKm.toStringAsFixed(1)} km)'
                          : s.notAvailable,
                      style: c.body(13, weight: FontWeight.w700, color: c.teal),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: c.tealSoft, borderRadius: BorderRadius.circular(999)),
                child: Text(s.isTamil ? 'மதிப்பீடு' : 'Estimate', style: c.body(10, color: c.teal, weight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Real fuel spend bar chart (only shown when real logs exist)
        if (fuelLogs.isNotEmpty) ...[
          AuroraCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s.isTamil ? "மொத்த செலவு" : "Logged fuel spend"}: ₹${totalSpent.toStringAsFixed(0)}',
                  style: c.display(14.5),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 120,
                  child: BarChart(
                    BarChartData(
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      barGroups: List.generate(
                        fuelLogs.take(6).length,
                        (i) => BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: fuelLogs[i].totalCost,
                              color: c.primary,
                              width: 18,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.isDark ? const Color(0xFF0A0F1A) : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => _openAddFuelLog(context),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(s.isTamil ? 'எரிபொருள் பதிவு சேர்' : 'Log fuel fill-up', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 12),
        ...fuelLogs.map((log) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AuroraCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.local_gas_station_outlined, color: c.teal, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('₹${log.totalCost.toStringAsFixed(0)} • ${log.litres.toStringAsFixed(1)} L', style: c.display(14)),
                          Text('${log.fuelType.toUpperCase()} • ₹${log.pricePerLitre}/L', style: c.body(11.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: c.danger, size: 19),
                      onPressed: () async {
                        await PhaseApi(ctrl.api).deleteFuelLog(vehicleId, log.id);
                        onReload();
                      },
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _miniPrice(AuroraColors c, String label, double? value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.surfaceTint, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: c.body(11)),
          const SizedBox(height: 2),
          Text(value != null ? '₹${value.toStringAsFixed(2)}' : s.notAvailable, style: c.display(16)),
        ],
      ),
    );
  }

  void _openAddFuelLog(BuildContext context) {
    final litresCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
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
                Text(s.isTamil ? 'எரிபொருள் பதிவு' : 'Log fuel fill-up', style: c.display(18)),
                const SizedBox(height: 12),
                TextField(controller: litresCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.isTamil ? 'லிட்டர்' : 'Litres')),
                const SizedBox(height: 10),
                TextField(controller: priceCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.isTamil ? 'லிட்டர் விலை (₹)' : 'Price per litre (₹)')),
                if (err != null) ...[const SizedBox(height: 8), Text(err!, style: c.body(12, color: c.danger))],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final l = double.tryParse(litresCtrl.text.trim());
                            final p = double.tryParse(priceCtrl.text.trim());
                            if (l == null || l <= 0 || p == null || p <= 0) {
                              setM(() => err = 'Enter valid positive numbers.');
                              return;
                            }
                            setM(() => saving = true);
                            try {
                              await PhaseApi(ctrl.api).createFuelLog(vehicleId, {
                                'fuel_type': ctrl.selectedVehicle?.fuelType ?? 'petrol',
                                'litres': l,
                                'price_per_litre': p,
                              });
                              if (ctx.mounted) safePop(ctx);
                              onReload();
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
}

/// Extra creative feature: local Parking Pin Note (e.g. "B2 - Pillar 14").
class ParkingPinCard extends StatefulWidget {
  final AuroraColors c;
  final AppStrings s;
  final String vehicleId;
  const ParkingPinCard({super.key, required this.c, required this.s, required this.vehicleId});

  @override
  State<ParkingPinCard> createState() => _ParkingPinCardState();
}

class _ParkingPinCardState extends State<ParkingPinCard> {
  String _note = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getString('fmv_parking_note_${widget.vehicleId}') ?? '';
      if (mounted) setState(() => _note = val);
    } catch (_) {}
  }

  Future<void> _edit() async {
    final ctrl = TextEditingController(text: _note);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: widget.c.surface,
        title: Text(widget.s.isTamil ? 'பார்க்கிங் குறிப்பு' : 'Parking pin note', style: widget.c.display(17)),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            hintText: widget.s.isTamil ? 'எ.கா. B2 - தூண் 14' : 'e.g. Mall B2 - Pillar 14',
          ),
        ),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(widget.s.cancel)),
          FilledButton(onPressed: () => safePop(ctx, ctrl.text.trim()), child: Text(widget.s.save)),
        ],
      ),
    );
    ctrl.dispose();
    if (res != null) {
      setState(() => _note = res);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fmv_parking_note_${widget.vehicleId}', res);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return AuroraCard(
      onTap: _edit,
      child: Row(
        children: [
          Icon(Icons.local_parking_rounded, color: c.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.s.isTamil ? 'பார்க்கிங் குறிப்பு' : 'Parking spot note', style: c.body(12.5, weight: FontWeight.w700, color: c.textPrimary)),
                Text(_note.isEmpty ? (widget.s.isTamil ? 'சேர்க்க தட்டவும்' : 'Tap to save floor/pillar') : _note, style: c.body(12)),
              ],
            ),
          ),
          Icon(Icons.edit_outlined, size: 18, color: c.textSecondary),
        ],
      ),
    );
  }
}

/// Phase 5 Engine Control card — HIDDEN in release builds unless backend
/// explicitly reports `enabled: true` after real bench-relay testing.
class EngineControlPanel extends StatelessWidget {
  final AuroraColors c;
  final AppStrings s;
  final AppController ctrl;
  final String vehicleId;
  final bool enabled;
  final bool simulation;
  final List<EngineCommandItem> commands;
  final VoidCallback onReload;

  const EngineControlPanel({
    super.key,
    required this.c,
    required this.s,
    required this.ctrl,
    required this.vehicleId,
    required this.enabled,
    required this.simulation,
    required this.commands,
    required this.onReload,
  });

  @override
  Widget build(BuildContext context) {
    // Release builds hide engine control completely until relay is verified.
    if (kReleaseMode && !enabled) {
      return const SizedBox.shrink();
    }
    return AuroraCard(
      borderColor: c.amber.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.power_settings_new_rounded, color: c.amber, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(s.engineCutoffLabel, style: c.display(14.5))),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            enabled
                ? (simulation ? 'Simulation mode only — relay not fitted.' : 'Safety interlock active: speed 0 & ignition OFF required.')
                : 'Switched OFF until a relay is fitted and bench-tested.',
            style: c.body(12),
          ),
          if (enabled) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
                    onPressed: () => _confirmAction(context, 'cutoff'),
                    child: const Text('Cut-off'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _confirmAction(context, 'restore'),
                    child: const Text('Restore'),
                  ),
                ),
              ],
            ),
          ],
          if (commands.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Last: ${commands.first.action} → ${commands.first.status}', style: c.body(11.5)),
          ],
        ],
      ),
    );
  }

  void _confirmAction(BuildContext context, String action) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text(action == 'cutoff' ? 'Confirm engine cut-off' : 'Restore engine', style: c.display(17)),
        content: Text(
          action == 'cutoff'
              ? 'Allowed only when fresh data shows speed 0 and ignition OFF. Blocks next start only.'
              : 'Send restore command and log this action?',
          style: c.body(13),
        ),
        actions: [
          TextButton(onPressed: () => safePop(ctx), child: Text(s.cancel)),
          FilledButton(
            onPressed: () async {
              safePop(ctx);
              try {
                await PhaseApi(ctrl.api).sendEngineAction(vehicleId, action);
                onReload();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
            child: Text(s.ok),
          ),
        ],
      ),
    );
  }
}
