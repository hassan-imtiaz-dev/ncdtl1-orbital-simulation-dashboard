import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Editable orbital parameters & EOP panel that regenerates the synthetic TLE
/// and reruns the 86,401-state simulation.
class OrbitEditorPanel extends ConsumerStatefulWidget {
  const OrbitEditorPanel({super.key});

  @override
  ConsumerState<OrbitEditorPanel> createState() => _OrbitEditorPanelState();
}

class _OrbitEditorPanelState extends ConsumerState<OrbitEditorPanel> {
  final _altCtrl = TextEditingController();
  final _incCtrl = TextEditingController();
  final _eccCtrl = TextEditingController();
  final _raanCtrl = TextEditingController();
  final _argpCtrl = TextEditingController();
  final _maCtrl = TextEditingController();
  final _bstarCtrl = TextEditingController();
  final _ut1Ctrl = TextEditingController();
  final _xpCtrl = TextEditingController();
  final _ypCtrl = TextEditingController();

  String? _lastKey;

  @override
  void dispose() {
    _altCtrl.dispose();
    _incCtrl.dispose();
    _eccCtrl.dispose();
    _raanCtrl.dispose();
    _argpCtrl.dispose();
    _maCtrl.dispose();
    _bstarCtrl.dispose();
    _ut1Ctrl.dispose();
    _xpCtrl.dispose();
    _ypCtrl.dispose();
    super.dispose();
  }

  void _syncFromConfig(SimulationConfig cfg) {
    final el = cfg.elements;
    final eop = cfg.eop;
    final key =
        '${el.altitudeKm}|${el.inclinationDeg}|${el.eccentricity}|${el.raanDeg}|'
        '${el.argPerigeeDeg}|${el.meanAnomalyDeg}|${el.bStar}|'
        '${eop.ut1UtcSeconds}|${eop.xpArcsec}|${eop.ypArcsec}';
    if (_lastKey == key) return;
    _lastKey = key;
    _altCtrl.text = el.altitudeKm.toStringAsFixed(2);
    _incCtrl.text = el.inclinationDeg.toStringAsFixed(4);
    _eccCtrl.text = el.eccentricity.toStringAsFixed(6);
    _raanCtrl.text = el.raanDeg.toStringAsFixed(3);
    _argpCtrl.text = el.argPerigeeDeg.toStringAsFixed(3);
    _maCtrl.text = el.meanAnomalyDeg.toStringAsFixed(3);
    _bstarCtrl.text = el.bStar.toString();
    _ut1Ctrl.text = eop.ut1UtcSeconds.toStringAsFixed(3);
    _xpCtrl.text = eop.xpArcsec.toStringAsFixed(3);
    _ypCtrl.text = eop.ypArcsec.toStringAsFixed(3);
  }

  void _applyOrbit(SimulationConfig cfg) {
    final alt = double.tryParse(_altCtrl.text.trim());
    final inc = double.tryParse(_incCtrl.text.trim());
    final ecc = double.tryParse(_eccCtrl.text.trim());
    final raan = double.tryParse(_raanCtrl.text.trim());
    final argp = double.tryParse(_argpCtrl.text.trim());
    final ma = double.tryParse(_maCtrl.text.trim());
    final bstar = double.tryParse(_bstarCtrl.text.trim());
    final ut1 = double.tryParse(_ut1Ctrl.text.trim());
    final xp = double.tryParse(_xpCtrl.text.trim());
    final yp = double.tryParse(_ypCtrl.text.trim());

    if (alt == null ||
        inc == null ||
        ecc == null ||
        raan == null ||
        argp == null ||
        ma == null ||
        bstar == null ||
        ut1 == null ||
        xp == null ||
        yp == null ||
        alt < 120 ||
        alt > 40000 ||
        inc < 0 ||
        inc >= 180 ||
        ecc < 0 ||
        ecc >= 0.99) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Check bounds: Altitude 120..40000 km, Inc 0..<180°, Ecc 0..<0.99.',
          ),
        ),
      );
      return;
    }

    final updated = cfg.elements.copyWith(
      altitudeKm: alt,
      inclinationDeg: inc,
      eccentricity: ecc,
      raanDeg: raan,
      argPerigeeDeg: argp,
      meanAnomalyDeg: ma,
      bStar: bstar,
    );
    final updatedEop = cfg.eop.copyWith(
      ut1UtcSeconds: ut1,
      xpArcsec: xp,
      ypArcsec: yp,
    );
    ref.read(simulationProvider.notifier).updateElements(
          updated,
          eop: updatedEop,
        );
  }

  @override
  Widget build(BuildContext context) {
    final simAsync = ref.watch(simulationProvider);
    final sim = simAsync.asData?.value;
    if (sim == null) {
      return const Center(child: CircularProgressIndicator());
    }
    _syncFromConfig(sim.config);

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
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
                  Icon(Icons.tune, size: 15, color: Color(0xFF38BDF8)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'ORBITAL ELEMENTS & TLE',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _numField(_altCtrl, 'Altitude (km)')),
                  const SizedBox(width: 6),
                  Expanded(child: _numField(_incCtrl, 'Inclination (°)')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _numField(_eccCtrl, 'Eccentricity')),
                  const SizedBox(width: 6),
                  Expanded(child: _numField(_raanCtrl, 'RAAN (°)')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _numField(_argpCtrl, 'Arg Perigee (°)')),
                  const SizedBox(width: 6),
                  Expanded(child: _numField(_maCtrl, 'Mean Anomaly (°)')),
                ],
              ),
              const SizedBox(height: 8),
              _numField(_bstarCtrl, 'B* Drag Term'),
              const Divider(height: 18, color: Color(0xFF1E293B)),
              const Text(
                'EOP INPUTS (DEFAULT 0)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _numField(_ut1Ctrl, 'UT1-UTC (s)')),
                  const SizedBox(width: 6),
                  Expanded(child: _numField(_xpCtrl, 'xp (")')),
                  const SizedBox(width: 6),
                  Expanded(child: _numField(_ypCtrl, 'yp (")')),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: simAsync.isLoading
                          ? null
                          : () => _applyOrbit(sim.config),
                      icon: const Icon(Icons.rocket_launch, size: 16),
                      label: const Text('Propagate'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: simAsync.isLoading
                        ? null
                        : () => ref
                            .read(simulationProvider.notifier)
                            .resetToMissionBaseline(),
                    child: const Text('Baseline'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Computed ${sim.samples.length} states in ${sim.computationElapsedMs.toStringAsFixed(1)} ms',
                style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _repeatAndRevisitSummary(sim),
      ],
    );
  }

  Widget _repeatAndRevisitSummary(SimulationState sim) {
    final rep = sim.repeatCycle;
    final rev = sim.revisitAnalysis;
    return Container(
      padding: const EdgeInsets.all(10),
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
              Icon(Icons.repeat, size: 15, color: Color(0xFF38BDF8)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'REPEAT CYCLE & 7-DAY REVISIT',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _kv('Repeat Cycle', '${rep.revolutionsN} rev / ${rep.daysD} days'),
          _kv('Track Interval', '${rep.fundamentalIntervalDeg.toStringAsFixed(2)}°'),
          _kv(
            'Closure Error',
            '${rep.closureErrorDeg.toStringAsFixed(3)}° (${rep.equatorialClosureErrorKm.toStringAsFixed(1)} km)',
          ),
          const Divider(height: 14, color: Color(0xFF1E293B)),
          _kv('Target Site', '${rev.station.id} (${rev.elevationMaskDeg.toStringAsFixed(0)}° mask)'),
          _kv('Passes (${rev.windowDays} d)', '${rev.passCount} passes'),
          _kv('Min Revisit Gap', _fmtGap(rev.minGapSeconds)),
          _kv('Mean Revisit Gap', _fmtGap(rev.meanGapSeconds)),
          _kv('Max Revisit Gap', _fmtGap(rev.maxGapSeconds)),
          _kv(
            'Access Coverage',
            '${(rev.coverageFraction * 100.0).toStringAsFixed(2)}%',
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFFF8FAFC),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtGap(double? seconds) {
    if (seconds == null) return 'N/A (<2 passes)';
    final mins = seconds / 60.0;
    if (mins < 120.0) return '${mins.toStringAsFixed(1)} min';
    return '${(mins / 60.0).toStringAsFixed(2)} hr';
  }

  Widget _numField(TextEditingController ctrl, String label) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 11),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }
}
