import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/spacecraft/models/component_models.dart';
import 'package:orbital_simulation_dashboard/ui/designer/architecture_diagram_widget.dart';
import 'package:orbital_simulation_dashboard/ui/designer/assembly_3d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/designer/budget_panels.dart';
import 'package:orbital_simulation_dashboard/ui/designer/fit_checks_panel.dart';
import 'package:orbital_simulation_dashboard/ui/designer/interfaces_panel.dart';
import 'package:orbital_simulation_dashboard/ui/designer/issue_register_panel.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';

/// Spacecraft Tab: Component library BOM table + Mass, Volume, Power/Energy,
/// Data, and RF budgets with shared live configuration and Reset to defaults.
class SpacecraftTab extends ConsumerWidget {
  const SpacecraftTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfgAsync = ref.watch(spacecraftConfigProvider);

    return cfgAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text(
          'Component library error: $err',
          style: const TextStyle(color: Colors.redAccent),
        ),
      ),
      data: (cfg) => ListView(
        key: const Key('spacecraft-main-list'),
        padding: const EdgeInsets.all(12),
        children: [
          _SpacecraftHeaderBar(cfg: cfg),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 1060) {
                return const Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: SizedBox(height: 460, child: Assembly3DWidget()),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          flex: 4,
                          child: FitChecksPanel(),
                        ),
                      ],
                    ),
                    SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: MassBudgetPanel()),
                        SizedBox(width: 12),
                        Expanded(child: VolumeBudgetPanel()),
                        SizedBox(width: 12),
                        Expanded(child: PowerBudgetPanel()),
                      ],
                    ),
                    SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: DataBudgetPanel()),
                        SizedBox(width: 12),
                        Expanded(child: RfBudgetPanel()),
                      ],
                    ),
                  ],
                );
              }
              return const Column(
                children: [
                  SizedBox(height: 420, child: Assembly3DWidget()),
                  SizedBox(height: 12),
                  FitChecksPanel(),
                  SizedBox(height: 12),
                  MassBudgetPanel(),
                  SizedBox(height: 12),
                  VolumeBudgetPanel(),
                  SizedBox(height: 12),
                  PowerBudgetPanel(),
                  SizedBox(height: 12),
                  DataBudgetPanel(),
                  SizedBox(height: 12),
                  RfBudgetPanel(),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          const ArchitectureDiagramWidget(),
          const SizedBox(height: 12),
          const InterfacesPanel(),
          const SizedBox(height: 12),
          const IssueRegisterPanel(),
          const SizedBox(height: 12),
          _ComponentLibraryCard(cfg: cfg),
        ],
      ),
    );
  }
}

class _SpacecraftHeaderBar extends ConsumerWidget {
  const _SpacecraftHeaderBar({required this.cfg});

  final SpacecraftConfig cfg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NCDTL-1 1U SPACECRAFT DESIGNER & BUDGETS',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: Color(0xFFF8FAFC),
                ),
              ),
              Text(
                'Adopted Flight Camera: XCAM C3D (L04) • C11 KissCAM kept in L02 Fixture • Unknown values stay null',
                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<SpacecraftCameraPreset>(
                segments: const [
                  ButtonSegment<SpacecraftCameraPreset>(
                    value: SpacecraftCameraPreset.flightC3d,
                    label: Text('Flight (XCAM C3D)', key: Key('preset-flight-c3d')),
                  ),
                  ButtonSegment<SpacecraftCameraPreset>(
                    value: SpacecraftCameraPreset.l02Fixture,
                    label: Text('L02 Fixture (C11)', key: Key('preset-l02-fixture')),
                  ),
                ],
                selected: <SpacecraftCameraPreset>{cfg.cameraPreset},
                onSelectionChanged: (sel) => ref
                    .read(spacecraftConfigProvider.notifier)
                    .setCameraPreset(sel.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11)),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('reset-spacecraft-btn'),
                onPressed: () => resetAllSpacecraftAndBudgets(ref),
                icon: const Icon(Icons.restart_alt, size: 16),
                label: const Text('Reset to defaults'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComponentLibraryCard extends ConsumerWidget {
  const _ComponentLibraryCard({required this.cfg});

  final SpacecraftConfig cfg;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          const Row(
            children: [
              Icon(Icons.inventory_2_outlined, size: 16, color: Color(0xFF38BDF8)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'COMPONENT LIBRARY & INSTANCE BOM (C01..C11, C3D, AUX)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 32,
              dataRowMaxHeight: 40,
              columnSpacing: 16,
              columns: const [
                DataColumn(label: Text('ID')),
                DataColumn(label: Text('Qty')),
                DataColumn(label: Text('Component')),
                DataColumn(label: Text('Subsystem')),
                DataColumn(label: Text('Unit Mass')),
                DataColumn(label: Text('Dimensions (mm)')),
                DataColumn(label: Text('Avg Power')),
                DataColumn(label: Text('Instances')),
              ],
              rows: cfg.components.map((c) {
                final massText = c.massG.includedInParent
                    ? '0 g (in ${c.parentId})'
                    : (c.massG.value == null
                        ? 'NULL (${c.massG.status.wireName})'
                        : '${c.massG.value!.toStringAsFixed(1)} g (${c.massG.status.wireName})');
                final dimText = c.dimensionsMm.isComplete
                    ? '${c.dimensionsMm.x}×${c.dimensionsMm.y}×${c.dimensionsMm.z}'
                    : 'NULL (${c.dimensionsMm.status.wireName})';
                final pwrText = c.power.avgW != null
                    ? '${c.power.avgW} W'
                    : 'NULL (${c.power.status.wireName})';
                return DataRow(
                  cells: [
                    DataCell(Text(c.componentId, style: _monoBold)),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove, size: 14),
                            constraints: const BoxConstraints.tightFor(
                              width: 24,
                              height: 24,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: c.quantity > 0
                                ? () => ref
                                    .read(spacecraftConfigProvider.notifier)
                                    .setComponentQuantity(
                                      c.componentId,
                                      c.quantity - 1,
                                    )
                                : null,
                          ),
                          Text('${c.quantity}', style: _monoBold),
                          IconButton(
                            icon: const Icon(Icons.add, size: 14),
                            constraints: const BoxConstraints.tightFor(
                              width: 24,
                              height: 24,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: c.quantity < 8
                                ? () => ref
                                    .read(spacecraftConfigProvider.notifier)
                                    .setComponentQuantity(
                                      c.componentId,
                                      c.quantity + 1,
                                    )
                                : null,
                          ),
                        ],
                      ),
                    ),
                    DataCell(Text(c.name, style: const TextStyle(fontSize: 11))),
                    DataCell(Text(c.subsystem, style: const TextStyle(fontSize: 11))),
                    DataCell(
                      Text(
                        massText,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: c.massG.isMissing
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        dimText,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: !c.dimensionsMm.isComplete &&
                                  c.dimensionsMm.status !=
                                      DataStatus.includedInParent
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                    DataCell(Text(pwrText, style: _mono)),
                    DataCell(
                      Text(
                        c.instanceIds.isEmpty ? 'none' : c.instanceIds.join(', '),
                        style: _mono,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

const TextStyle _mono = TextStyle(fontFamily: 'monospace', fontSize: 11);
const TextStyle _monoBold = TextStyle(
  fontFamily: 'monospace',
  fontSize: 11,
  fontWeight: FontWeight.w700,
);
