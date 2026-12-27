import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/export/file_saver.dart';
import 'package:orbital_simulation_dashboard/export/mission_ops_exporter.dart';
import 'package:orbital_simulation_dashboard/export/simulation_exporter.dart';
import 'package:orbital_simulation_dashboard/export/spacecraft_exporter.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_providers.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_simulator_tab.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_tab.dart';
import 'package:orbital_simulation_dashboard/ui/globe_3d/globe_3d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/map_2d/world_map_2d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/ops/mission_ops_providers.dart';
import 'package:orbital_simulation_dashboard/ui/ops/mission_ops_tab.dart';
import 'package:orbital_simulation_dashboard/ui/optimizer/optimizer_tab.dart';
import 'package:orbital_simulation_dashboard/ui/panels/events_and_analysis_panel.dart';
import 'package:orbital_simulation_dashboard/ui/panels/orbit_editor_panel.dart';
import 'package:orbital_simulation_dashboard/ui/panels/simulation_clock_bar.dart';
import 'package:orbital_simulation_dashboard/ui/panels/telemetry_and_tracking_panel.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

enum _ExportChoice {
  statesCsv,
  statesJson,
  passesCsv,
  passesJson,
  eclipsesCsv,
  eclipsesJson,
  bomCsv,
  spacecraftConfigJson,
  budgetsCsv,
  issueRegisterCsv,
  busTelemetryCsv,
  busEventLogCsv,
  busConfigJson,
  busVtResultsCsv,
  opsPassesCsv,
  opsCapturesCsv,
  opsThermalCsv,
  opsTelemetryCsv,
  opsSummaryJson,
}

enum _DashboardTab {
  orbit('Orbit Simulation'),
  spacecraft('Spacecraft'),
  optimizer('Optimizer'),
  bus('Bus Simulator'),
  ops('Mission Ops');

  const _DashboardTab(this.label);
  final String label;
}

/// Main NCDTL-1 Orbital Simulation & Spacecraft Digital Twin Dashboard.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  _DashboardTab _activeTab = _DashboardTab.orbit;

  Future<void> _handleExport(
    BuildContext context,
    SimulationState? sim,
    _ExportChoice choice,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final cfg = ref.read(spacecraftConfigProvider).asData?.value;
      final mass = ref.read(massBudgetProvider);

      late final (String, String, String) fileSpec;
      switch (choice) {
        case _ExportChoice.bomCsv:
          if (cfg == null || mass == null) {
            throw StateError('Spacecraft configuration not loaded yet.');
          }
          fileSpec = (
            'ncdtl1_bom.csv',
            SpacecraftExporter.bomToCsv(cfg, mass),
            'text/csv',
          );
        case _ExportChoice.spacecraftConfigJson:
          if (cfg == null || mass == null) {
            throw StateError('Spacecraft configuration not loaded yet.');
          }
          fileSpec = (
            'ncdtl1_spacecraft_config.json',
            SpacecraftExporter.configToJson(cfg, mass),
            'application/json',
          );
        case _ExportChoice.budgetsCsv:
          final vol = ref.read(volumeBudgetProvider);
          final pwr = ref.read(powerBudgetResultProvider);
          final data = ref.read(dataBudgetResultProvider);
          final rf = ref.read(rfBudgetResultProvider);
          if (mass == null || vol == null || pwr == null) {
            throw StateError('Budgets not loaded yet.');
          }
          fileSpec = (
            'ncdtl1_budgets.csv',
            SpacecraftExporter.budgetsToCsv(
              mass: mass,
              volume: vol,
              power: pwr,
              data: data,
              rf: rf,
            ),
            'text/csv',
          );
        case _ExportChoice.issueRegisterCsv:
          final issues = ref.read(issueRegisterProvider);
          fileSpec = (
            'ncdtl1_issue_register.csv',
            SpacecraftExporter.issueRegisterToCsv(issues),
            'text/csv',
          );
        case _ExportChoice.busTelemetryCsv:
          final bus = ref.read(busSimulatorProvider);
          fileSpec = (
            'ncdtl1_bus_telemetry.csv',
            BusTabExports.buildTelemetryCsv(bus),
            'text/csv',
          );
        case _ExportChoice.busEventLogCsv:
          final bus = ref.read(busSimulatorProvider);
          fileSpec = (
            'ncdtl1_bus_events.csv',
            BusTabExports.buildEventLogCsv(bus),
            'text/csv',
          );
        case _ExportChoice.busConfigJson:
          final bus = ref.read(busSimulatorProvider);
          fileSpec = (
            'ncdtl1_bus_config.json',
            BusTabExports.buildConfigJson(bus),
            'application/json',
          );
        case _ExportChoice.busVtResultsCsv:
          final bus = ref.read(busSimulatorProvider);
          fileSpec = (
            'ncdtl1_bus_vt_results.csv',
            BusTabExports.buildVtResultsCsv(bus),
            'text/csv',
          );
        case _ExportChoice.opsPassesCsv:
          final opsRes = ref.read(missionOpsProvider).result;
          if (opsRes == null) {
            throw StateError('Run Mission Ops simulation first.');
          }
          fileSpec = (
            'ncdtl1_t04_passes.csv',
            MissionOpsExporter.passesToCsv(opsRes),
            'text/csv',
          );
        case _ExportChoice.opsCapturesCsv:
          final opsRes = ref.read(missionOpsProvider).result;
          if (opsRes == null) {
            throw StateError('Run Mission Ops simulation first.');
          }
          fileSpec = (
            'ncdtl1_t04_captures.csv',
            MissionOpsExporter.capturesToCsv(opsRes),
            'text/csv',
          );
        case _ExportChoice.opsThermalCsv:
          final opsRes = ref.read(missionOpsProvider).result;
          if (opsRes == null) {
            throw StateError('Run Mission Ops simulation first.');
          }
          fileSpec = (
            'ncdtl1_t04_thermal_violations.csv',
            MissionOpsExporter.thermalViolationsToCsv(opsRes),
            'text/csv',
          );
        case _ExportChoice.opsTelemetryCsv:
          final opsRes = ref.read(missionOpsProvider).result;
          if (opsRes == null) {
            throw StateError('Run Mission Ops simulation first.');
          }
          fileSpec = (
            'ncdtl1_t04_telemetry_decimated.csv',
            MissionOpsExporter.telemetryDecimatedToCsv(opsRes),
            'text/csv',
          );
        case _ExportChoice.opsSummaryJson:
          final opsRes = ref.read(missionOpsProvider).result;
          if (opsRes == null) {
            throw StateError('Run Mission Ops simulation first.');
          }
          fileSpec = (
            'ncdtl1_t04_summary.json',
            MissionOpsExporter.summaryToJson(opsRes),
            'application/json',
          );
        default:
          if (sim == null) {
            throw StateError('Orbit simulation not loaded yet.');
          }
          fileSpec = switch (choice) {
            _ExportChoice.statesCsv => (
                'ncdtl1_states_1s.csv',
                SimulationExporter.statesToCsv(sim),
                'text/csv',
              ),
            _ExportChoice.statesJson => (
                'ncdtl1_states_1s.json',
                SimulationExporter.statesToJson(sim),
                'application/json',
              ),
            _ExportChoice.passesCsv => (
                'ncdtl1_passes_${sim.config.station.id}.csv',
                SimulationExporter.passesToCsv(sim),
                'text/csv',
              ),
            _ExportChoice.passesJson => (
                'ncdtl1_passes_${sim.config.station.id}.json',
                SimulationExporter.passesToJson(sim),
                'application/json',
              ),
            _ExportChoice.eclipsesCsv => (
                'ncdtl1_eclipses.csv',
                SimulationExporter.eclipsesToCsv(sim),
                'text/csv',
              ),
            _ExportChoice.eclipsesJson => (
                'ncdtl1_eclipses.json',
                SimulationExporter.eclipsesToJson(sim),
                'application/json',
              ),
            _ => throw StateError('Unhandled export choice'),
          };
      }

      final msg = await saveTextFile(
        filename: fileSpec.$1,
        contents: fileSpec.$2,
        mimeType: fileSpec.$3,
      );
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final simAsync = ref.watch(simulationProvider);
    final sim = simAsync.asData?.value;
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: const Color(0xFF04070E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1120),
        elevation: 0,
        titleSpacing: 14,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0x1F38BDF8),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0x5538BDF8)),
              ),
              child: const Icon(
                Icons.public,
                size: 18,
                color: Color(0xFF38BDF8),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'NCDTL-1 Orbital Simulation Dashboard',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF8FAFC),
                    ),
                  ),
                  Text(
                    'NCGSA CubeSat Digital Twin Laboratory • Tasks 01–04',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (width >= 1360)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SegmentedButton<_DashboardTab>(
                segments: const [
                  ButtonSegment<_DashboardTab>(
                    value: _DashboardTab.orbit,
                    label: Text('Orbit Simulation', key: Key('tab-orbit')),
                  ),
                  ButtonSegment<_DashboardTab>(
                    value: _DashboardTab.spacecraft,
                    label: Text('Spacecraft', key: Key('tab-spacecraft')),
                  ),
                  ButtonSegment<_DashboardTab>(
                    value: _DashboardTab.optimizer,
                    label: Text('Optimizer', key: Key('tab-optimizer')),
                  ),
                  ButtonSegment<_DashboardTab>(
                    value: _DashboardTab.bus,
                    label: Text('Bus Simulator', key: Key('tab-bus')),
                  ),
                  ButtonSegment<_DashboardTab>(
                    value: _DashboardTab.ops,
                    label: Text('Mission Ops', key: Key('tab-ops')),
                  ),
                ],
                selected: <_DashboardTab>{_activeTab},
                onSelectionChanged: (sel) =>
                    setState(() => _activeTab = sel.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          if (simAsync.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (sim != null) ...[
            if (width >= 1660)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${sim.samples.length} states • T=${sim.computedPeriodMinutes.toStringAsFixed(3)} min',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            PopupMenuButton<_ExportChoice>(
              tooltip: 'Export simulation & spacecraft data',
              onSelected: (choice) => _handleExport(context, sim, choice),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _ExportChoice.statesCsv,
                  child: Text('Export 1s States (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.statesJson,
                  child: Text('Export 1s States (JSON)'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _ExportChoice.passesCsv,
                  child: Text('Export Passes (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.passesJson,
                  child: Text('Export Passes (JSON)'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _ExportChoice.eclipsesCsv,
                  child: Text('Export Eclipses (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.eclipsesJson,
                  child: Text('Export Eclipses (JSON)'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _ExportChoice.bomCsv,
                  child: Text('Export Spacecraft BOM (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.spacecraftConfigJson,
                  child: Text('Export Spacecraft Config (JSON)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.budgetsCsv,
                  child: Text('Export All Budgets (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.issueRegisterCsv,
                  child: Text('Export Issue Register (CSV)'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _ExportChoice.busTelemetryCsv,
                  child: Text('Export Bus Telemetry (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.busEventLogCsv,
                  child: Text('Export Bus Event Log (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.busConfigJson,
                  child: Text('Export Bus Config (JSON)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.busVtResultsCsv,
                  child: Text('Export Bus VT Results (CSV)'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _ExportChoice.opsPassesCsv,
                  child: Text('Export T04 Passes (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.opsCapturesCsv,
                  child: Text('Export T04 Captures (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.opsThermalCsv,
                  child: Text('Export T04 Thermal Violations (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.opsTelemetryCsv,
                  child: Text('Export T04 Telemetry (CSV)'),
                ),
                PopupMenuItem(
                  value: _ExportChoice.opsSummaryJson,
                  child: Text('Export T04 Summary (JSON)'),
                ),
              ],
              child: Container(
                margin: const EdgeInsets.only(right: 14, top: 8, bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.download, size: 16, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      'Export',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          if (width < 1360)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<_DashboardTab>(
                  segments: const [
                    ButtonSegment<_DashboardTab>(
                      value: _DashboardTab.orbit,
                      label: Text('Orbit', key: Key('tab-orbit')),
                    ),
                    ButtonSegment<_DashboardTab>(
                      value: _DashboardTab.spacecraft,
                      label: Text('Spacecraft', key: Key('tab-spacecraft')),
                    ),
                    ButtonSegment<_DashboardTab>(
                      value: _DashboardTab.optimizer,
                      label: Text('Optimizer', key: Key('tab-optimizer')),
                    ),
                    ButtonSegment<_DashboardTab>(
                      value: _DashboardTab.bus,
                      label: Text('Bus Sim', key: Key('tab-bus')),
                    ),
                    ButtonSegment<_DashboardTab>(
                      value: _DashboardTab.ops,
                      label: Text('Mission Ops', key: Key('tab-ops')),
                    ),
                  ],
                  selected: <_DashboardTab>{_activeTab},
                  onSelectionChanged: (sel) =>
                      setState(() => _activeTab = sel.first),
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11)),
                  ),
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: SimulationClockBar(),
          ),
          Expanded(
            child: switch (_activeTab) {
              _DashboardTab.orbit => _buildOrbitSimulationTab(simAsync),
              _DashboardTab.spacecraft => const SpacecraftTab(),
              _DashboardTab.optimizer => OptimizerTab(
                onCandidateApplied: () {
                  if (mounted) {
                    setState(() => _activeTab = _DashboardTab.orbit);
                  }
                },
              ),
              _DashboardTab.bus => const BusSimulatorTab(),
              _DashboardTab.ops => const MissionOpsTab(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildOrbitSimulationTab(AsyncValue<SimulationState> simAsync) {
    if (simAsync.hasError) {
      return Center(
        child: Text(
          'Simulation error: ${simAsync.error}',
          style: const TextStyle(color: Colors.redAccent),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide =
            constraints.maxWidth >= 1180 && constraints.maxHeight >= 600;
        if (isWide) {
          return const Padding(
            padding: EdgeInsets.all(10),
            child: Row(
              children: [
                SizedBox(
                  width: 320,
                  child: TelemetryAndTrackingPanel(),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        flex: 6,
                        child: Row(
                          children: [
                            Expanded(flex: 5, child: Globe3DWidget()),
                            SizedBox(width: 10),
                            Expanded(flex: 6, child: WorldMap2DWidget()),
                          ],
                        ),
                      ),
                      SizedBox(height: 10),
                      Expanded(
                        flex: 4,
                        child: EventsAndAnalysisPanel(),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10),
                SizedBox(
                  width: 290,
                  child: OrbitEditorPanel(),
                ),
              ],
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(10),
          children: const [
            SizedBox(height: 360, child: Globe3DWidget()),
            SizedBox(height: 10),
            SizedBox(height: 320, child: WorldMap2DWidget()),
            SizedBox(height: 10),
            SizedBox(height: 300, child: EventsAndAnalysisPanel()),
            SizedBox(height: 10),
            SizedBox(height: 520, child: TelemetryAndTrackingPanel()),
            SizedBox(height: 10),
            SizedBox(height: 500, child: OrbitEditorPanel()),
          ],
        );
      },
    );
  }
}
