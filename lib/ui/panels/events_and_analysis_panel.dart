import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Bottom tabbed tables: Upcoming Ground-Station Passes, Eclipse Events, and
/// Repeat-Cycle / Revisit Diagnostics. Clicking any row jumps the shared clock.
class EventsAndAnalysisPanel extends ConsumerWidget {
  const EventsAndAnalysisPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sim = ref.watch(simulationProvider).asData?.value;
    if (sim == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return DefaultTabController(
      length: 3,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1E293B)),
        ),
        child: Column(
          children: [
            Container(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelStyle: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
                tabs: [
                  Tab(text: 'PASSES (${sim.passes.length})'),
                  Tab(
                    text:
                        'ECLIPSE EVENTS (${sim.eclipseSummary.events.length}) • '
                        'SUNLIT ${(sim.eclipseSummary.sunlitFraction * 100).toStringAsFixed(1)}%',
                  ),
                  const Tab(text: 'REPEAT & REVISIT ANALYSIS'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _PassesTable(passes: sim.passes),
                  _EclipseTable(summary: sim.eclipseSummary),
                  _RepeatRevisitView(sim: sim),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PassesTable extends ConsumerWidget {
  const _PassesTable({required this.passes});

  final List<SatellitePass> passes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (passes.isEmpty) {
      return const Center(
        child: Text(
          'No passes above elevation mask in the 24 h simulation window.',
          style: TextStyle(color: Color(0xFF94A3B8)),
        ),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 32,
          dataRowMinHeight: 30,
          dataRowMaxHeight: 34,
          columnSpacing: 18,
          columns: const [
            DataColumn(label: Text('#')),
            DataColumn(label: Text('AOS (UTC)')),
            DataColumn(label: Text('Max El Time (UTC)')),
            DataColumn(label: Text('LOS (UTC)')),
            DataColumn(label: Text('Duration')),
            DataColumn(label: Text('Max El')),
            DataColumn(label: Text('Az (AOS -> LOS)')),
            DataColumn(label: Text('Flags')),
          ],
          rows: passes.map((p) {
            final flags = <String>[
              if (p.truncatedAtStart) 'TRUNC_START',
              if (p.truncatedAtEnd) 'TRUNC_END',
            ].join(', ');
            return DataRow(
              onSelectChanged: (_) =>
                  ref.read(clockProvider.notifier).seekSeconds(p.tcaOffsetSeconds),
              cells: [
                DataCell(Text('${p.passNumber}')),
                DataCell(Text(_hms(p.aosUtc), style: _mono)),
                DataCell(Text(_hms(p.tcaUtc), style: _mono)),
                DataCell(Text(_hms(p.losUtc), style: _mono)),
                DataCell(
                  Text(
                    '${(p.durationSeconds / 60.0).toStringAsFixed(2)} min',
                    style: _mono,
                  ),
                ),
                DataCell(
                  Text('${p.maxElevationDeg.toStringAsFixed(2)}°', style: _mono),
                ),
                DataCell(
                  Text(
                    '${p.aosAzimuthDeg.toStringAsFixed(0)}° -> ${p.losAzimuthDeg.toStringAsFixed(0)}°',
                    style: _mono,
                  ),
                ),
                DataCell(
                  Text(
                    flags.isEmpty ? 'COMPLETE' : flags,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: p.isTruncated
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF22C55E),
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _EclipseTable extends ConsumerWidget {
  const _EclipseTable({required this.summary});

  final EclipseSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: const Color(0xFF0A101D),
          child: Row(
            children: [
              _statChip(
                'Sunlit Fraction',
                '${(summary.sunlitFraction * 100).toStringAsFixed(2)}%',
              ),
              const SizedBox(width: 12),
              _statChip(
                'Mean Eclipse / Orbit',
                '${(summary.meanEclipseDurationPerOrbitSeconds / 60.0).toStringAsFixed(2)} min',
              ),
              const SizedBox(width: 12),
              _statChip(
                'Total Eclipse',
                '${(summary.totalEclipseSeconds / 60.0).toStringAsFixed(1)} min',
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 32,
                dataRowMinHeight: 30,
                dataRowMaxHeight: 34,
                columnSpacing: 22,
                columns: const [
                  DataColumn(label: Text('Event')),
                  DataColumn(label: Text('Orbit')),
                  DataColumn(label: Text('Entry (UTC)')),
                  DataColumn(label: Text('Exit (UTC)')),
                  DataColumn(label: Text('Duration')),
                  DataColumn(label: Text('Flags')),
                ],
                rows: summary.events.map((e) {
                  final flags = <String>[
                    if (e.truncatedAtStart) 'TRUNC_START',
                    if (e.truncatedAtEnd) 'TRUNC_END',
                  ].join(', ');
                  return DataRow(
                    onSelectChanged: (_) => ref
                        .read(clockProvider.notifier)
                        .seekSeconds(e.entryOffsetSeconds),
                    cells: [
                      DataCell(Text('${e.eventNumber}')),
                      DataCell(Text('${e.orbitNumber}')),
                      DataCell(Text(_hms(e.entryUtc), style: _mono)),
                      DataCell(Text(_hms(e.exitUtc), style: _mono)),
                      DataCell(
                        Text(
                          '${(e.durationSeconds / 60.0).toStringAsFixed(2)} min',
                          style: _mono,
                        ),
                      ),
                      DataCell(
                        Text(
                          flags.isEmpty ? 'COMPLETE' : flags,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: e.isTruncated
                                ? const Color(0xFFF59E0B)
                                : const Color(0xFF38BDF8),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statChip(String label, String val) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
        ),
        Text(
          val,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFFF8FAFC),
          ),
        ),
      ],
    );
  }
}

class _RepeatRevisitView extends StatelessWidget {
  const _RepeatRevisitView({required this.sim});

  final SimulationState sim;

  @override
  Widget build(BuildContext context) {
    final rep = sim.repeatCycle;
    final rev = sim.revisitAnalysis;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0A101D),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: ListView(
                children: [
                  const Text(
                    'GROUND-TRACK REPEAT CYCLE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'N = ${rep.revolutionsN} revolutions in D = ${rep.daysD} days',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Closure Error: ${rep.closureErrorDeg.toStringAsFixed(4)}° '
                    '(${rep.equatorialClosureErrorKm.toStringAsFixed(2)} km at equator)',
                    style: _mono,
                  ),
                  Text(
                    'Fundamental Track Spacing: ${rep.fundamentalIntervalDeg.toStringAsFixed(3)}°',
                    style: _mono,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Method: ${rep.methodDescription}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0A101D),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: ListView(
                children: [
                  Text(
                    'MULTI-DAY REVISIT (${rev.windowDays} DAYS • ${rev.station.id})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Elevation Mask: ${rev.elevationMaskDeg.toStringAsFixed(1)}°  •  Total Passes: ${rev.passCount}',
                    style: _mono,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Min Gap: ${_fmt(rev.minGapSeconds)}  |  '
                    'Mean Gap: ${_fmt(rev.meanGapSeconds)}  |  '
                    'Max Gap: ${_fmt(rev.maxGapSeconds)}',
                    style: _mono,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Coverage Fraction: ${(rev.coverageFraction * 100).toStringAsFixed(3)}%',
                    style: _mono,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmt(double? sec) {
    if (sec == null) return 'N/A';
    final hrs = sec / 3600.0;
    return hrs >= 2.0
        ? '${hrs.toStringAsFixed(2)} hr'
        : '${(sec / 60.0).toStringAsFixed(1)} min';
  }
}

const TextStyle _mono = TextStyle(fontFamily: 'monospace', fontSize: 11);

String _hms(DateTime utc) {
  final u = utc.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(u.month)}-${two(u.day)} ${two(u.hour)}:${two(u.minute)}:${two(u.second)}';
}
