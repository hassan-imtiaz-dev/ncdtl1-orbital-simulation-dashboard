import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/export/file_saver.dart';
import 'package:orbital_simulation_dashboard/export/simulation_exporter.dart';
import 'package:orbital_simulation_dashboard/ui/globe_3d/globe_3d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/map_2d/world_map_2d_widget.dart';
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
}

/// Main NCDTL-1 Orbital Simulation Dashboard screen.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _handleExport(
    BuildContext context,
    SimulationState sim,
    _ExportChoice choice,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final (filename, contents, mime) = switch (choice) {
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
      };

      final msg = await saveTextFile(
        filename: filename,
        contents: contents,
        mimeType: mime,
      );
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final simAsync = ref.watch(simulationProvider);
    final sim = simAsync.asData?.value;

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
                    'NCGSA CubeSat Digital Twin Laboratory • Task 01 (SGP4 / TEME / ITRS / WGS84)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (simAsync.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          if (sim != null) ...[
            if (MediaQuery.sizeOf(context).width >= 960)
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
              tooltip: 'Export simulation data',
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
      body: simAsync.hasError
          ? Center(
              child: Text(
                'Simulation error: ${simAsync.error}',
                style: const TextStyle(color: Colors.redAccent),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 1180 &&
                    constraints.maxHeight >= 680;
                if (isWide) {
                  return Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        const SimulationClockBar(),
                        const SizedBox(height: 10),
                        Expanded(
                          child: Row(
                            children: [
                              const SizedBox(
                                width: 320,
                                child: TelemetryAndTrackingPanel(),
                              ),
                              const SizedBox(width: 10),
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
                                    const SizedBox(height: 10),
                                    const Expanded(
                                      flex: 4,
                                      child: EventsAndAnalysisPanel(),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              const SizedBox(
                                width: 290,
                                child: OrbitEditorPanel(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                // Responsive fallback for narrower/shorter viewports
                return ListView(
                  padding: const EdgeInsets.all(10),
                  children: const [
                    SimulationClockBar(),
                    SizedBox(height: 10),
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
            ),
    );
  }
}
