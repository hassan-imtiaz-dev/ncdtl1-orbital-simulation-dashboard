import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/budgets/data_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/power_energy_budget.dart';
import 'package:orbital_simulation_dashboard/budgets/rf_budget.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';

/// Shared color mapping: NEVER green when incomplete, assumed, or in deficit.
Color budgetStatusColor(String statusLabel) {
  final upper = statusLabel.toUpperCase();
  if (upper.contains('DEFICIT')) return const Color(0xFFEF4444);
  if (upper.contains('INCOMPLETE') || upper.contains('WARNING')) {
    return const Color(0xFFF59E0B);
  }
  return const Color(0xFF22C55E);
}

Widget budgetStatusBadge(String label) {
  final color = budgetStatusColor(label);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.75)),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    ),
  );
}

Widget budgetCardShell({
  required String title,
  required IconData icon,
  required String statusLabel,
  required Widget child,
  Widget? trailing,
}) {
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF0F172A),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFF1E293B)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: const Color(0xFF38BDF8)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: Color(0xFFE2E8F0),
                ),
              ),
            ),
            if (trailing != null) ...[
              trailing,
              const SizedBox(width: 8),
            ],
            budgetStatusBadge(statusLabel),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

Widget warningBannerList(List<String> warnings, {bool severe = false}) {
  if (warnings.isEmpty) return const SizedBox.shrink();
  final border = severe ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: border.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border.withValues(alpha: 0.55)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: warnings
          .map(
            (w) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $w',
                style: TextStyle(fontSize: 11, color: border.withValues(alpha: 0.95)),
              ),
            ),
          )
          .toList(),
    ),
  );
}

Widget kvMetric(String label, String value, {Color? valueColor}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: valueColor ?? const Color(0xFFF8FAFC),
          ),
        ),
      ],
    ),
  );
}

// -----------------------------------------------------------------------------
// 1. Mass Budget Panel
// -----------------------------------------------------------------------------
class MassBudgetPanel extends ConsumerStatefulWidget {
  const MassBudgetPanel({super.key});

  @override
  ConsumerState<MassBudgetPanel> createState() => _MassBudgetPanelState();
}

class _MassBudgetPanelState extends ConsumerState<MassBudgetPanel> {
  bool _useKg = false;

  String _fmtMass(double g) => _useKg
      ? '${(g / 1000.0).toStringAsFixed(4)} kg'
      : '${g.toStringAsFixed(1)} g';

  @override
  Widget build(BuildContext context) {
    final mass = ref.watch(massBudgetProvider);
    final cfg = ref.watch(spacecraftConfigProvider).asData?.value;
    if (mass == null || cfg == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final wheels = cfg.byId('C06');
    final wheelQty = wheels?.quantity ?? 0;

    return budgetCardShell(
      title: 'MASS BUDGET (L02 s23-s24)',
      icon: Icons.scale_outlined,
      statusLabel: mass.statusLabel,
      trailing: SegmentedButton<bool>(
        segments: const [
          ButtonSegment<bool>(value: false, label: Text('g')),
          ButtonSegment<bool>(value: true, label: Text('kg')),
        ],
        selected: <bool>{_useKg},
        onSelectionChanged: (s) => setState(() => _useKg = s.first),
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          kvMetric('Target Allocation', _fmtMass(mass.targetMassG)),
          kvMetric('10% Mass Reserve', _fmtMass(mass.reserveMassG)),
          kvMetric('Known Mass Total', _fmtMass(mass.knownMassG)),
          kvMetric(
            'Remaining Before Reserve',
            _fmtMass(mass.remainingBeforeReserveG),
          ),
          kvMetric(
            'Reserve-Adjusted Balance',
            _fmtMass(mass.reserveAdjustedBalanceG),
            valueColor: mass.isDeficit
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B),
          ),
          const Divider(height: 16, color: Color(0xFF1E293B)),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'C06 Reaction Wheels (60 g each)',
                  style: TextStyle(fontSize: 11, color: Color(0xFFE2E8F0)),
                ),
              ),
              IconButton(
                key: const Key('wheel-dec'),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: wheelQty > 0
                    ? () => ref
                        .read(spacecraftConfigProvider.notifier)
                        .setComponentQuantity('C06', wheelQty - 1)
                    : null,
              ),
              Text(
                '$wheelQty',
                key: const Key('wheel-qty-text'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                key: const Key('wheel-inc'),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: wheelQty < 8
                    ? () => ref
                        .read(spacecraftConfigProvider.notifier)
                        .setComponentQuantity('C06', wheelQty + 1)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          warningBannerList(mass.warnings, severe: mass.isDeficit),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 2. Volume & Fit Budget Panel
// -----------------------------------------------------------------------------
class VolumeBudgetPanel extends ConsumerStatefulWidget {
  const VolumeBudgetPanel({super.key});

  @override
  ConsumerState<VolumeBudgetPanel> createState() => _VolumeBudgetPanelState();
}

class _VolumeBudgetPanelState extends ConsumerState<VolumeBudgetPanel> {
  bool _useCm3 = false;

  String _fmtVol(double mm3) => _useCm3
      ? '${(mm3 / 1000.0).toStringAsFixed(2)} cm³'
      : '${mm3.toStringAsFixed(0)} mm³';

  @override
  Widget build(BuildContext context) {
    final vol = ref.watch(volumeBudgetProvider);
    if (vol == null) return const Center(child: CircularProgressIndicator());

    return budgetCardShell(
      title: 'VOLUME BUDGET (1U ENVELOPE)',
      icon: Icons.view_in_ar_outlined,
      statusLabel: vol.statusLabel,
      trailing: SegmentedButton<bool>(
        segments: const [
          ButtonSegment<bool>(value: false, label: Text('mm³')),
          ButtonSegment<bool>(value: true, label: Text('cm³')),
        ],
        selected: <bool>{_useCm3},
        onSelectionChanged: (s) => setState(() => _useCm3 = s.first),
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          kvMetric('Reference Envelope (100×100×113.5 mm)', _fmtVol(vol.referenceEnvelopeMm3)),
          kvMetric('Known Component Sum', _fmtVol(vol.knownVolumeMm3)),
          kvMetric(
            'Fill Ratio',
            '${vol.fillPercent.toStringAsFixed(1)}%',
            valueColor: const Color(0xFFF59E0B),
          ),
          kvMetric('Remaining Envelope', _fmtVol(vol.remainingEnvelopeMm3)),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: vol.fillRatio.clamp(0.0, 1.0),
            color: budgetStatusColor(vol.statusLabel),
            backgroundColor: const Color(0xFF1E293B),
          ),
          const SizedBox(height: 8),
          warningBannerList(vol.warnings, severe: vol.isOverEnvelope),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 3. Power & Energy Budget Panel
// -----------------------------------------------------------------------------
class PowerBudgetPanel extends ConsumerStatefulWidget {
  const PowerBudgetPanel({super.key});

  @override
  ConsumerState<PowerBudgetPanel> createState() => _PowerBudgetPanelState();
}

class _PowerBudgetPanelState extends ConsumerState<PowerBudgetPanel> {
  bool _useKj = false;

  String _fmtEnergy(double wh) => _useKj
      ? '${(wh * 3.6).toStringAsFixed(3)} kJ'
      : '${wh.toStringAsFixed(4)} Wh';

  @override
  Widget build(BuildContext context) {
    final power = ref.watch(powerBudgetResultProvider);
    if (power == null) return const Center(child: CircularProgressIndicator());

    final inp = power.input;

    return budgetCardShell(
      title: 'POWER & ENERGY BALANCE (L02 s25)',
      icon: Icons.bolt_outlined,
      statusLabel: power.statusLabel,
      trailing: SegmentedButton<bool>(
        segments: const [
          ButtonSegment<bool>(value: false, label: Text('Wh')),
          ButtonSegment<bool>(value: true, label: Text('kJ')),
        ],
        selected: <bool>{_useKj},
        onSelectionChanged: (s) => setState(() => _useKj = s.first),
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<PowerBudgetMode>(
                segments: const [
                  ButtonSegment<PowerBudgetMode>(
                    value: PowerBudgetMode.fixture,
                    label: Text('Fixture (35.75m ecl)'),
                  ),
                  ButtonSegment<PowerBudgetMode>(
                    value: PowerBudgetMode.t01Orbit,
                    label: Text('T01 Orbit (~24.5m ecl)'),
                  ),
                ],
                selected: <PowerBudgetMode>{inp.mode},
                onSelectionChanged: (s) => ref
                    .read(powerBudgetInputProvider.notifier)
                    .update(inp.copyWith(mode: s.first)),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
                ),
              ),
              DropdownButton<BatteryVariant>(
                value: power.batteryVariant,
                isDense: true,
                items: BatteryVariant.values
                    .map(
                      (v) => DropdownMenuItem<BatteryVariant>(
                        value: v,
                        child: Text(
                          v.label,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    ref
                        .read(spacecraftConfigProvider.notifier)
                        .setBatteryVariant(v);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0A101D),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: const Text(
              'Note: T01 baseline (~24.55 min eclipse) yields ~+0.27 Wh surplus, whereas the L02 s25 fixture uses a worst-case 35.75 min eclipse (-0.237 Wh deficit).',
              style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
            ),
          ),
          const SizedBox(height: 8),
          _PowerNumericInputs(inp: inp),
          const SizedBox(height: 8),
          kvMetric('Orbit Period / Sunlit', '${inp.orbitalPeriodMin.toStringAsFixed(3)} min / ${power.sunlitMinutes.toStringAsFixed(3)} min'),
          kvMetric('Generated / Consumed', '${_fmtEnergy(power.generatedEnergyWh)} / ${_fmtEnergy(power.consumedEnergyWh)}'),
          kvMetric(
            'Net dE per Orbit',
            '${_fmtEnergy(power.netEnergyWhPerOrbit)}/orbit',
            valueColor: power.isDeficit
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B),
          ),
          kvMetric(
            'Eclipse DoD (${power.batteryVariant.capacityWh} Wh)',
            '${power.eclipseDepthOfDischargePct.toStringAsFixed(2)}%',
          ),
          kvMetric(
            'Known Component Sum (C05 only)',
            '${power.knownComponentPowerSumW.toStringAsFixed(2)} W (${power.missingPowerComponentIds.length} unresolved)',
          ),
          if (ref.watch(spacecraftConfigProvider).asData?.value.byId('C3D')?.quantity != null &&
              ref.watch(spacecraftConfigProvider).asData!.value.byId('C3D')!.quantity > 0)
            kvMetric(
              'C3D Capture Peak (+L02 1.83 W)',
              '+0.845 W (2.675 W peak)',
              valueColor: const Color(0xFFF59E0B),
            ),
          const SizedBox(height: 8),
          warningBannerList(power.warnings, severe: power.isDeficit),
        ],
      ),
    );
  }
}

class _PowerNumericInputs extends ConsumerWidget {
  const _PowerNumericInputs({required this.inp});

  final PowerBudgetInput inp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _inlineEditor(
          label: 'P_gen (W, derived)',
          value: inp.pGenW.toStringAsFixed(2),
          onSubmitted: (v) {
            final d = double.tryParse(v);
            if (d != null && d >= 0) {
              ref
                  .read(powerBudgetInputProvider.notifier)
                  .update(inp.copyWith(pGenW: d));
            }
          },
        ),
        _inlineEditor(
          label: 'P_load (W, D05-C)',
          value: inp.pLoadW.toStringAsFixed(2),
          onSubmitted: (v) {
            final d = double.tryParse(v);
            if (d != null && d >= 0) {
              ref
                  .read(powerBudgetInputProvider.notifier)
                  .update(inp.copyWith(pLoadW: d));
            }
          },
        ),
        if (inp.mode == PowerBudgetMode.fixture)
          _inlineEditor(
            label: 'Eclipse (min)',
            value: inp.eclipseDurationMin.toStringAsFixed(2),
            onSubmitted: (v) {
              final d = double.tryParse(v);
              if (d != null && d >= 0 && d <= inp.orbitalPeriodMin) {
                ref
                    .read(powerBudgetInputProvider.notifier)
                    .update(inp.copyWith(eclipseDurationMin: d));
              }
            },
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 4. Data Budget Panel
// -----------------------------------------------------------------------------
class DataBudgetPanel extends ConsumerStatefulWidget {
  const DataBudgetPanel({super.key});

  @override
  ConsumerState<DataBudgetPanel> createState() => _DataBudgetPanelState();
}

class _DataBudgetPanelState extends ConsumerState<DataBudgetPanel> {
  String _unit = 'B';

  String _fmtData(num bytes) {
    switch (_unit) {
      case 'KB':
        return '${(bytes / 1000.0).toStringAsFixed(2)} KB';
      case 'MB':
        return '${(bytes / 1000000.0).toStringAsFixed(4)} MB';
      default:
        return '${bytes.round()} B';
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(dataBudgetResultProvider);
    final inp = data.input;

    return budgetCardShell(
      title: 'DATA & DOWNLINK BUDGET (L02 s26)',
      icon: Icons.sd_storage_outlined,
      statusLabel: data.statusLabel,
      trailing: SegmentedButton<String>(
        segments: const [
          ButtonSegment<String>(value: 'B', label: Text('B')),
          ButtonSegment<String>(value: 'KB', label: Text('KB')),
          ButtonSegment<String>(value: 'MB', label: Text('MB')),
        ],
        selected: <String>{_unit},
        onSelectionChanged: (s) => setState(() => _unit = s.first),
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<DataBudgetMode>(
            segments: const [
              ButtonSegment<DataBudgetMode>(
                value: DataBudgetMode.fixture,
                label: Text('Fixture (300 s)'),
              ),
              ButtonSegment<DataBudgetMode>(
                value: DataBudgetMode.t01Passes,
                label: Text('T01 IST Passes'),
              ),
            ],
            selected: <DataBudgetMode>{inp.mode},
            onSelectionChanged: (s) => ref
                .read(dataBudgetInputProvider.notifier)
                .update(inp.copyWith(mode: s.first)),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _inlineEditor(
                label: 'Queued Images',
                value: '${inp.queuedImages}',
                onSubmitted: (v) {
                  final n = int.tryParse(v);
                  if (n != null && n >= 0) {
                    ref
                        .read(dataBudgetInputProvider.notifier)
                        .update(inp.copyWith(queuedImages: n));
                  }
                },
              ),
              _inlineEditor(
                label: 'Queued Msgs',
                value: '${inp.queuedMessages}',
                onSubmitted: (v) {
                  final n = int.tryParse(v);
                  if (n != null && n >= 0) {
                    ref
                        .read(dataBudgetInputProvider.notifier)
                        .update(inp.copyWith(queuedMessages: n));
                  }
                },
              ),
              _inlineEditor(
                label: 'Efficiency η',
                value: inp.protocolEfficiency.toStringAsFixed(2),
                onSubmitted: (v) {
                  final d = double.tryParse(v);
                  if (d != null && d > 0 && d <= 1.0) {
                    ref
                        .read(dataBudgetInputProvider.notifier)
                        .update(inp.copyWith(protocolEfficiency: d));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          kvMetric(
            'Raw Image (${inp.pixelsX}×${inp.pixelsY}×${inp.bytesPerPixel} B)',
            _fmtData(data.rawImageBytes),
          ),
          kvMetric(
            'Pass Capacity (${inp.bitrateBps} bit/s, ${inp.passDurationS.toStringAsFixed(1)} s)',
            _fmtData(data.passCapacityBytes),
          ),
          kvMetric(
            'Pass-Equivalents / Frame',
            '${data.passEquivalentsExact.toStringAsFixed(3)} -> ${data.passEquivalentsCeiling} passes (ceil)',
            valueColor: const Color(0xFFF59E0B),
          ),
          kvMetric(
            'Queued Total (${inp.queuedImages} img + ${inp.queuedMessages} msg)',
            '${_fmtData(data.queuedTotalBytes)} (${data.queuePassEquivalentsCeiling} passes)',
          ),
          if (data.dailyIstCapacityBytes != null)
            kvMetric(
              '24h IST Capacity (${data.dailyIstPassCount} passes)',
              _fmtData(data.dailyIstCapacityBytes!),
              valueColor: data.isDailyQueueDeficit
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF38BDF8),
            ),
          const SizedBox(height: 8),
          warningBannerList(data.warnings, severe: data.isDailyQueueDeficit),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. RF Link Budget Panel
// -----------------------------------------------------------------------------
class RfBudgetPanel extends ConsumerWidget {
  const RfBudgetPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rf = ref.watch(rfBudgetResultProvider);
    final inp = rf.input;

    return budgetCardShell(
      title: 'RF LINK BUDGET (L02 s27)',
      icon: Icons.cell_tower_outlined,
      statusLabel: rf.statusLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<RfBudgetMode>(
            segments: const [
              ButtonSegment<RfBudgetMode>(
                value: RfBudgetMode.fixture,
                label: Text('Fixture (1000 km)'),
              ),
              ButtonSegment<RfBudgetMode>(
                value: RfBudgetMode.t01IstPass,
                label: Text('T01 Live Range'),
              ),
            ],
            selected: <RfBudgetMode>{inp.mode},
            onSelectionChanged: (s) => ref
                .read(rfBudgetInputProvider.notifier)
                .update(inp.copyWith(mode: s.first)),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 10)),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _inlineEditor(
                label: 'Gr (dBi) ASSUMED',
                value: inp.groundGainDbi.toStringAsFixed(1),
                onSubmitted: (v) {
                  final d = double.tryParse(v);
                  if (d != null) {
                    ref
                        .read(rfBudgetInputProvider.notifier)
                        .update(inp.copyWith(groundGainDbi: d));
                  }
                },
              ),
              _inlineEditor(
                label: 'Losses (dB) ASSUMED',
                value: inp.otherLossesDb.toStringAsFixed(1),
                onSubmitted: (v) {
                  final d = double.tryParse(v);
                  if (d != null && d >= 0) {
                    ref
                        .read(rfBudgetInputProvider.notifier)
                        .update(inp.copyWith(otherLossesDb: d));
                  }
                },
              ),
              _inlineEditor(
                label: 'Rx Sens (dBm) ASSUMED',
                value: inp.rxSensitivityDbm.toStringAsFixed(1),
                onSubmitted: (v) {
                  final d = double.tryParse(v);
                  if (d != null) {
                    ref
                        .read(rfBudgetInputProvider.notifier)
                        .update(inp.copyWith(rxSensitivityDbm: d));
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          kvMetric('Frequency / Slant Range', '${inp.frequencyMhz.toStringAsFixed(1)} MHz / ${inp.slantRangeKm.toStringAsFixed(2)} km'),
          kvMetric('Free-Space Path Loss (L_FS)', '${rf.freeSpacePathLossDb.toStringAsFixed(2)} dB'),
          kvMetric('Received Power', '${rf.receivedPowerDbm.toStringAsFixed(2)} dBm'),
          kvMetric(
            'Link Margin',
            '${rf.linkMarginDb.toStringAsFixed(2)} dB',
            valueColor: rf.isDeficit
                ? const Color(0xFFEF4444)
                : const Color(0xFFF59E0B),
          ),
          if (rf.tcaBestMarginDb != null)
            kvMetric(
              'Best T01 IST Pass TCA Margin',
              '${rf.tcaBestMarginDb!.toStringAsFixed(2)} dB',
            ),
          const SizedBox(height: 8),
          warningBannerList(rf.warnings, severe: rf.isDeficit),
        ],
      ),
    );
  }
}

Widget _inlineEditor({
  required String label,
  required String value,
  required ValueChanged<String> onSubmitted,
}) {
  return SizedBox(
    width: 145,
    child: TextFormField(
      key: ValueKey('$label::$value'),
      initialValue: value,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 10),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
      ),
      onFieldSubmitted: onSubmitted,
    ),
  );
}
