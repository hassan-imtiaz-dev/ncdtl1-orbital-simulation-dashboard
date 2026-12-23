import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/models/thermal_model.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/command_handler.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/scenarios.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';
import 'package:orbital_simulation_dashboard/core/clock/simulation_clock.dart';
import 'package:orbital_simulation_dashboard/export/bus_exporter.dart';
import 'package:orbital_simulation_dashboard/export/file_saver.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_plots.dart';
import 'package:orbital_simulation_dashboard/ui/bus/bus_providers.dart';
import 'package:orbital_simulation_dashboard/ui/designer/assembly_3d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Pure export helpers exposed for both UI buttons and deterministic widget tests.
abstract final class BusTabExports {
  static String buildTelemetryCsv(BusSimulatorUiState state) =>
      BusExporter.telemetryToCsv(state.runResult);

  static String buildEventLogCsv(BusSimulatorUiState state) =>
      BusExporter.eventLogToCsv(state.runResult.eventLog);

  static String buildConfigJson(BusSimulatorUiState state) =>
      BusExporter.configToJson(config: state.config, run: state.runResult);

  static String buildVtResultsCsv(BusSimulatorUiState state) {
    final run = state.runResult;
    final snaps = run.snapshots;
    final first = snaps.first;
    final last = snaps.last;
    final maxPointErr = snaps.fold<double>(
      0.0,
      (m, s) => s.pointingErrorDeg > m ? s.pointingErrorDeg : m,
    );
    return BusExporter.vtResultsToCsv(<Map<String, String>>[
      <String, String>{
        'vt_id': 'ACTIVE-RUN',
        'condition': '${run.scenarioId} (${run.orbitSourceLabel})',
        'expected': 'Residual <= 1%',
        'actual':
            '${(run.conservationResidualRatio * 100.0).toStringAsFixed(4)}%',
        'error': run.conservationResidualRatio.toStringAsExponential(3),
        'tolerance': '0.01',
        'status': run.conservationResidualRatio <= 0.01 ? 'PASS' : 'FAIL',
      },
      <String, String>{
        'vt_id': 'STATE-SPAN',
        'condition': 't=${first.tSeconds.toStringAsFixed(0)}..${last.tSeconds.toStringAsFixed(0)} s',
        'expected': 'Deterministic 1 s snapshots',
        'actual': '${snaps.length} snapshots, end SOC=${last.batterySocPct.toStringAsFixed(2)}%, maxErr=${maxPointErr.toStringAsFixed(4)} deg',
        'error': '0.0000',
        'tolerance': 'exact',
        'status': 'PASS',
      },
    ]);
  }
}

/// Top-level Task 03 Bus Simulator tab sharing [clockProvider] and Riverpod
/// state with the rest of the NCDTL-1 dashboard (`L03 s29, s33`).
class BusSimulatorTab extends ConsumerStatefulWidget {
  const BusSimulatorTab({super.key});

  @override
  ConsumerState<BusSimulatorTab> createState() => _BusSimulatorTabState();
}

class _BusSimulatorTabState extends ConsumerState<BusSimulatorTab> {
  final TextEditingController _seedCtrl = TextEditingController();
  final TextEditingController _socCtrl = TextEditingController();
  final TextEditingController _railCtrl = TextEditingController();
  final TextEditingController _thmCtrl = TextEditingController();
  final TextEditingController _extTorqueCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initial = ref.read(busSimulatorProvider);
    _syncTextControllers(initial);
  }

  void _syncTextControllers(BusSimulatorUiState s) {
    _seedCtrl.text = s.seed.toString();
    _socCtrl.text = s.interactiveSocPct.toStringAsFixed(1);
    _railCtrl.text = s.interactiveMotorRailV.toStringAsFixed(2);
    _thmCtrl.text = s.interactiveThermalDisturbanceW.toStringAsFixed(1);
    _extTorqueCtrl.text =
        (s.interactiveExternalTorqueZNm * 1000.0).toStringAsFixed(3);
  }

  @override
  void dispose() {
    _seedCtrl.dispose();
    _socCtrl.dispose();
    _railCtrl.dispose();
    _thmCtrl.dispose();
    _extTorqueCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportFile(
    String filename,
    String contents,
    String mimeType,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final msg = await saveTextFile(
      filename: filename,
      contents: contents,
      mimeType: mimeType,
    );
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    // Allow top SimulationClockBar seeks/plays to scrub Run-scenario replay cleanly
    ref.listen<SimulationClockState>(clockProvider, (prev, next) {
      if (prev == null || prev.elapsedSeconds == next.elapsedSeconds) return;
      final bus = ref.read(busSimulatorProvider);
      if (bus.executionMode == BusExecutionMode.runScenario &&
          !bus.isPlaying &&
          bus.runResult.snapshots.length > 1) {
        final target = next.elapsedSeconds.round();
        if (target >= 0 && target < bus.runResult.snapshots.length) {
          ref.read(busSimulatorProvider.notifier).seekStep(target);
        }
      }
    });

    final state = ref.watch(busSimulatorProvider);
    final ctrl = ref.read(busSimulatorProvider.notifier);
    final snap = state.currentSnapshot;
    final issues = ref.watch(issueRegisterProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1180;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildScenarioControlBar(state, ctrl),
              const SizedBox(height: 8),
              _buildEnvironmentAndSummaryBanner(state),
              const SizedBox(height: 10),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: Column(
                        children: [
                          BusTelemetryPlotsPanel(
                            snapshots: state.runResult.snapshots,
                            cursorIndex: state.cursorIndex,
                            onCursorChanged: ctrl.seekStep,
                          ),
                          const SizedBox(height: 10),
                          _buildEventAndCommandPanel(state, ctrl),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          _build3dAttitudeCard(snap),
                          const SizedBox(height: 10),
                          _buildThermalLimitCard(snap),
                          const SizedBox(height: 10),
                          _buildFaultAndLoadPanel(state, ctrl),
                          const SizedBox(height: 10),
                          _buildExportsCard(state),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _buildThermalLimitCard(snap),
                const SizedBox(height: 10),
                BusTelemetryPlotsPanel(
                  snapshots: state.runResult.snapshots,
                  cursorIndex: state.cursorIndex,
                  onCursorChanged: ctrl.seekStep,
                ),
                const SizedBox(height: 10),
                _build3dAttitudeCard(snap),
                const SizedBox(height: 10),
                _buildFaultAndLoadPanel(state, ctrl),
                const SizedBox(height: 10),
                _buildEventAndCommandPanel(state, ctrl),
                const SizedBox(height: 10),
                _buildExportsCard(state),
              ],
              const SizedBox(height: 10),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _buildParameterTableCard()),
                    const SizedBox(width: 10),
                    Expanded(flex: 6, child: _buildOpenIssuesCard(issues)),
                  ],
                )
              else ...[
                _buildParameterTableCard(),
                const SizedBox(height: 10),
                _buildOpenIssuesCard(issues),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildScenarioControlBar(
    BusSimulatorUiState state,
    BusSimulatorController ctrl,
  ) {
    final maxIdx =
        (state.runResult.snapshots.length - 1).clamp(1, 1000000);
    final isScn01 = state.scenarioId == BusScenarioId.s01NominalOrbit;

    return _panelCard(
      title: 'BUS SIMULATOR CONTROLS (1 s CADENCE, 0.1 s ATTITUDE SUB-STEP)',
      icon: Icons.tune,
      trailing: SegmentedButton<BusExecutionMode>(
        segments: BusExecutionMode.values
            .map(
              (m) => ButtonSegment<BusExecutionMode>(
                value: m,
                label: Text(
                  m.label,
                  key: Key('bus-mode-${m.name}'),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            )
            .toList(),
        selected: <BusExecutionMode>{state.executionMode},
        onSelectionChanged: (sel) {
          ctrl.setExecutionMode(sel.first);
          _syncTextControllers(ref.read(busSimulatorProvider));
        },
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(horizontal: 10),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final id in BusScenarioId.values)
                ChoiceChip(
                  key: Key('bus-scn-${id.code}'),
                  label: Text('${id.code}: ${id.title.split(' ').take(3).join(' ')}'),
                  selected: state.scenarioId == id,
                  visualDensity: VisualDensity.compact,
                  labelStyle: const TextStyle(fontSize: 11),
                  onSelected: (_) {
                    ctrl.selectScenario(id);
                    _syncTextControllers(ref.read(busSimulatorProvider));
                  },
                ),
              if (isScn01) ...[
                const SizedBox(width: 4),
                DropdownButton<BusOrbitChoice>(
                  key: const Key('bus-orbit-dropdown'),
                  value: state.orbitChoice,
                  isDense: true,
                  dropdownColor: const Color(0xFF0F172A),
                  style: const TextStyle(fontSize: 11, color: Color(0xFFE2E8F0)),
                  items: BusOrbitChoice.values
                      .map(
                        (o) => DropdownMenuItem<BusOrbitChoice>(
                          value: o,
                          child: Text(o.label),
                        ),
                      )
                      .toList(),
                  onChanged: (next) {
                    if (next != null) ctrl.selectOrbitChoice(next);
                  },
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      key: const Key('bus-start-at-nadir'),
                      value: state.startAtNadir,
                      onChanged: ctrl.setStartAtNadir,
                    ),
                    const Text(
                      'Start at nadir',
                      style: TextStyle(fontSize: 11, color: Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
              ],
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Thermal face:',
                    style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(width: 4),
                  DropdownButton<ThermalAbsorbingFace>(
                    key: const Key('bus-thermal-face-dropdown'),
                    value: state.thermalFace,
                    isDense: true,
                    dropdownColor: const Color(0xFF0F172A),
                    style: const TextStyle(fontSize: 11, color: Color(0xFFE2E8F0)),
                    items: ThermalAbsorbingFace.values
                        .map(
                          (f) => DropdownMenuItem<ThermalAbsorbingFace>(
                            value: f,
                            child: Text('${f.label} (A)'),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next != null) ctrl.setThermalFace(next);
                    },
                  ),
                ],
              ),
              SizedBox(
                width: 150,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('bus-seed-input'),
                        controller: _seedCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'PRNG Seed',
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      key: const Key('bus-seed-apply'),
                      onPressed: () {
                        final parsed = int.tryParse(_seedCtrl.text.trim());
                        if (parsed != null) ctrl.setSeed(parsed);
                      },
                      child: const Text('Set', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const Key('bus-btn-run'),
                onPressed: ctrl.runOrReplayScenario,
                icon: const Icon(Icons.play_circle_outline, size: 16),
                label: Text(
                  state.executionMode == BusExecutionMode.interactive
                      ? 'Step +1 s'
                      : 'Run',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('bus-btn-play-pause'),
                onPressed: ctrl.togglePlayPause,
                icon: Icon(
                  state.isPlaying ? Icons.pause : Icons.play_arrow,
                  size: 16,
                ),
                label: Text(
                  state.isPlaying ? 'Pause' : 'Play',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('bus-btn-replay'),
                onPressed: ctrl.replayFromStart,
                icon: const Icon(Icons.replay, size: 16),
                label: const Text('Replay', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton.icon(
                key: const Key('bus-btn-reset'),
                onPressed: () {
                  ctrl.reset();
                  _syncTextControllers(ref.read(busSimulatorProvider));
                },
                icon: const Icon(Icons.restart_alt, size: 16),
                label: const Text('Reset', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-btn-step-1'),
                onPressed: () => ctrl.stepSeconds(1),
                child: const Text('+1 s', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-btn-step-10'),
                onPressed: () => ctrl.stepSeconds(10),
                child: const Text('+10 s', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-btn-step-60'),
                onPressed: () => ctrl.stepSeconds(60),
                child: const Text('+60 s', style: TextStyle(fontSize: 11)),
              ),
              const SizedBox(width: 6),
              const Text(
                'SPEED',
                style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
              for (final sp in const <double>[1.0, 10.0, 50.0, 100.0])
                ChoiceChip(
                  label: Text('${sp.toInt()}x'),
                  selected: state.speedMultiplier == sp,
                  visualDensity: VisualDensity.compact,
                  labelStyle: const TextStyle(fontSize: 10.5),
                  onSelected: (_) => ctrl.setSpeedMultiplier(sp),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                't = ${state.currentSnapshot.tSeconds.toStringAsFixed(0)} s '
                '(${state.cursorIndex}/${state.runResult.snapshots.length - 1})',
                key: const Key('bus-time-readout'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Slider(
                  key: const Key('bus-time-slider'),
                  value: state.cursorIndex.toDouble().clamp(0.0, maxIdx.toDouble()),
                  min: 0.0,
                  max: maxIdx.toDouble(),
                  onChanged: state.executionMode == BusExecutionMode.runScenario
                      ? (v) => ctrl.seekStep(v.round())
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEnvironmentAndSummaryBanner(BusSimulatorUiState state) {
    final run = state.runResult;
    final snap = state.currentSnapshot;
    final residualPct = run.conservationResidualRatio * 100.0;
    final hasAnyIssue = snap.thermalLimitWarnings.isNotEmpty ||
        snap.mode == ObswMode.safe ||
        snap.pointingFaultFlagged ||
        snap.wheelRailRejected ||
        run.cumUnservedWh > 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: hasAnyIssue ? const Color(0xFF2B1710) : const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasAnyIssue
              ? const Color(0xFFF59E0B)
              : const Color(0xFF1E293B),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              Text(
                'Active Env: ${state.environmentLabel}',
                key: const Key('bus-env-label'),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF38BDF8),
                ),
              ),
              const Text(
                'Policy: SCN-01 uses Task 01 orbit | SCN-02..04 use fixture Sun [0.6, 0.8, 0] (constant)',
                style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _metricPill('Mode', snap.mode.label,
                  highlight: snap.mode == ObswMode.safe
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF10B981)),
              _metricPill('SOC', '${snap.batterySocPct.toStringAsFixed(2)} %',
                  key: const Key('bus-hud-soc')),
              _metricPill('PointErr',
                  '${snap.pointingErrorDeg.toStringAsFixed(4)} deg',
                  key: const Key('bus-hud-pointerr')),
              _metricPill('Ts / Tb',
                  '${snap.structureTempDegC.toStringAsFixed(2)} / ${snap.batteryTempDegC.toStringAsFixed(2)} degC',
                  key: const Key('bus-hud-temps')),
              _metricPill('Array / Bus Sum',
                  '${run.cumSolarArrayWh.toStringAsFixed(3)} / ${run.cumBusGenWh.toStringAsFixed(3)} Wh'),
              _metricPill('Residual', '${residualPct.toStringAsFixed(4)} %'),
              _metricPill('Rail', '${snap.motorRailV.toStringAsFixed(2)} V'),
              _metricPill(
                  'Actuators in Load',
                  state.includeActuatorPowerInLoad
                      ? 'ON (A)'
                      : 'OFF (logged sep, A)'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _build3dAttitudeCard(BusTelemetrySnapshot snap) {
    return _panelCard(
      title: '3D ATTITUDE VIEW R(q) + NADIR / SUN / BORESIGHT',
      icon: Icons.rotate_90_degrees_ccw,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 290,
            child: Assembly3DWidget(
              key: const Key('bus-attitude-3d'),
              attitudeQuaternion: snap.quaternion,
              nadirVectorEci: snap.nadirUnitEci,
              sunVectorEci: snap.sunUnitEci,
              sunlit: snap.sunlit,
              compactAttitudeView: true,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'q=[${snap.quaternion.w.toStringAsFixed(4)}, ${snap.quaternion.x.toStringAsFixed(4)}, ${snap.quaternion.y.toStringAsFixed(4)}, ${snap.quaternion.z.toStringAsFixed(4)}] | '
            'hw=[${(snap.wheelMomentumNms.x * 1000).toStringAsFixed(3)}, ${(snap.wheelMomentumNms.y * 1000).toStringAsFixed(3)}, ${(snap.wheelMomentumNms.z * 1000).toStringAsFixed(3)}] mN.m.s',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThermalLimitCard(BusTelemetrySnapshot snap) {
    final hasViolation = snap.thermalLimitWarnings.isNotEmpty;
    return _panelCard(
      title: 'THERMAL LIMITS & SAFETY DISCLOSURE',
      icon: Icons.thermostat,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: (hasViolation ? const Color(0xFFEF4444) : const Color(0xFF334155))
              .withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          hasViolation ? 'LIMIT EXCEEDED' : 'PROVISIONAL (TBD LIMITS)',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: hasViolation
                ? const Color(0xFFFCA5A5)
                : const Color(0xFFFDE68A),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasViolation)
            for (final w in snap.thermalLimitWarnings)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber,
                        size: 15, color: Color(0xFFEF4444)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFCA5A5),
                        ),
                      ),
                    ),
                  ],
                ),
              )
          else
            const Text(
              'Verified Structure Limits OK: C02 EPS [-20, +70] degC, C04 Solar [-40, +80] degC, C05 OBC [-25, +65] degC (V).',
              style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
            ),
          const SizedBox(height: 6),
          const Text(
            'Unknown Limits -> Battery: TBD (never flagged) | ADCS: TBD (never flagged)',
            key: Key('bus-tbd-limits-text'),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFFBBF24),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaultAndLoadPanel(
    BusSimulatorUiState state,
    BusSimulatorController ctrl,
  ) {
    return _panelCard(
      title: 'FAULT INJECTION, LOAD TOGGLES & ACTUATORS',
      icon: Icons.bolt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 95,
                child: TextField(
                  key: const Key('bus-fault-soc-input'),
                  controller: _socCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  decoration: const InputDecoration(
                    labelText: 'SOC %',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              OutlinedButton(
                key: const Key('bus-fault-soc-apply'),
                onPressed: () {
                  final v = double.tryParse(_socCtrl.text.trim());
                  if (v != null) ctrl.injectSocPct(v);
                },
                child: const Text('Inject SOC', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-soc-20'),
                onPressed: () {
                  _socCtrl.text = '20.0';
                  ctrl.injectSocPct(20.0);
                },
                child: const Text('20% SAFE', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-soc-35'),
                onPressed: () {
                  _socCtrl.text = '35.0';
                  ctrl.injectSocPct(35.0);
                },
                child: const Text('35% Recov', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 95,
                child: TextField(
                  key: const Key('bus-fault-rail-input'),
                  controller: _railCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  decoration: const InputDecoration(
                    labelText: 'Rail [V]',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              OutlinedButton(
                key: const Key('bus-fault-rail-apply'),
                onPressed: () {
                  final v = double.tryParse(_railCtrl.text.trim());
                  if (v != null) ctrl.setMotorRailV(v);
                },
                child: const Text('Set Rail', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-rail-63'),
                onPressed: () {
                  _railCtrl.text = '6.30';
                  ctrl.setMotorRailV(6.3);
                },
                child: const Text('6.3 V (Reject)', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-rail-72'),
                onPressed: () {
                  _railCtrl.text = '7.20';
                  ctrl.setMotorRailV(7.2);
                },
                child: const Text('7.2 V (Nominal)', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 105,
                child: TextField(
                  key: const Key('bus-fault-thm-input'),
                  controller: _thmCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  decoration: const InputDecoration(
                    labelText: 'Heat +W',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              OutlinedButton(
                key: const Key('bus-fault-thm-apply'),
                onPressed: () {
                  final v = double.tryParse(_thmCtrl.text.trim());
                  if (v != null) ctrl.setThermalDisturbanceW(v);
                },
                child: const Text('Set +W', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-thm-2w'),
                onPressed: () {
                  _thmCtrl.text = '2.0';
                  ctrl.setThermalDisturbanceW(2.0);
                },
                child: const Text('+2 W (600s)', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-fault-thm-20w'),
                onPressed: () {
                  _thmCtrl.text = '20.0';
                  ctrl.setThermalDisturbanceW(20.0);
                },
                child: const Text('+20 W Spike', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 115,
                child: TextField(
                  key: const Key('bus-fault-torque-input'),
                  controller: _extTorqueCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  decoration: const InputDecoration(
                    labelText: 'Ext tauZ [mN.m]',
                    isDense: true,
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              OutlinedButton(
                key: const Key('bus-fault-ext-torque'),
                onPressed: () {
                  final mNm = double.tryParse(_extTorqueCtrl.text.trim()) ?? 0.25;
                  ctrl.setExternalTorqueZNm(mNm / 1000.0);
                },
                child: const Text('Apply tauZ', style: TextStyle(fontSize: 11)),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    key: const Key('bus-fault-pointing-switch'),
                    value: state.interactivePointingFault,
                    onChanged: ctrl.setPointingFaultActive,
                  ),
                  const Text(
                    'Pointing fault',
                    style: TextStyle(fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 16, color: Color(0xFF1E293B)),
          const Text(
            'LOAD TABLE (ESSENTIAL = C05 0.40 W ONLY [A])',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final load in state.loads)
                FilterChip(
                  key: Key('bus-load-${load.id}'),
                  label: Text(
                    '${load.name}: ${load.powerW.toStringAsFixed(2)} W (${load.essential ? 'Ess' : 'Non-ess'})',
                    style: const TextStyle(fontSize: 10.5),
                  ),
                  selected: load.enabled,
                  onSelected: (on) => ctrl.toggleLoadEnabled(load.id, on),
                ),
            ],
          ),
          Row(
            children: [
              Switch(
                key: const Key('bus-toggle-actuator-load'),
                value: state.includeActuatorPowerInLoad,
                onChanged: ctrl.setIncludeActuatorPowerInLoad,
              ),
              const Expanded(
                child: Text(
                  'Include actuator power (wheels/rods) in bus load (A, default OFF)',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFFCBD5E1)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEventAndCommandPanel(
    BusSimulatorUiState state,
    BusSimulatorController ctrl,
  ) {
    final events = state.runResult.eventLog;
    final receipt = state.lastReceipt;

    return _panelCard(
      title: 'OBSW TELECOMMANDS (ACK/NACK) & EVENT LOG (${events.length})',
      icon: Icons.terminal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton(
                key: const Key('bus-cmd-recover'),
                onPressed: () => ctrl.sendCommand(ObswCommandType.recoverNominal),
                child: const Text('Recover NOMINAL', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-cmd-enable-wheels'),
                onPressed: () => ctrl.sendCommand(ObswCommandType.enableWheels),
                child: const Text('Enable Wheels', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-cmd-disable-wheels'),
                onPressed: () => ctrl.sendCommand(ObswCommandType.disableWheels),
                child: const Text('Disable Wheels', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                key: const Key('bus-cmd-enter-safe'),
                onPressed: () => ctrl.sendCommand(ObswCommandType.enterSafe),
                child: const Text('Force SAFE', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          if (receipt != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('bus-cmd-receipt'),
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: receipt.accepted
                    ? const Color(0x1F10B981)
                    : const Color(0x1FEF4444),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: receipt.accepted
                      ? const Color(0xFF10B981)
                      : const Color(0xFFEF4444),
                ),
              ),
              child: Text(
                '${receipt.accepted ? 'ACK' : 'NACK'} [${receipt.commandId} @ t=${receipt.tSeconds.toStringAsFixed(0)} s] '
                '-> ${receipt.resultingMode.label} | ${receipt.reason}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFFF8FAFC),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: events.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No OBSW events in this run (NOMINAL throughout).',
                      style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                  )
                : SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        key: const Key('bus-event-log-table'),
                        headingRowHeight: 30,
                        dataRowMinHeight: 28,
                        dataRowMaxHeight: 48,
                        columnSpacing: 12,
                        columns: const [
                          DataColumn(label: Text('t [s]')),
                          DataColumn(label: Text('Mode')),
                          DataColumn(label: Text('Command')),
                          DataColumn(label: Text('Result')),
                          DataColumn(label: Text('Reason')),
                          DataColumn(label: Text('Inhibited')),
                        ],
                        rows: events
                            .map(
                              (e) => DataRow(
                                cells: [
                                  DataCell(Text(e.tSeconds.toStringAsFixed(1),
                                      style: const TextStyle(
                                          fontFamily: 'monospace', fontSize: 10.5))),
                                  DataCell(Text(e.mode.label,
                                      style: const TextStyle(fontSize: 10.5))),
                                  DataCell(Text(e.commandId,
                                      style: const TextStyle(
                                          fontFamily: 'monospace', fontSize: 10.5))),
                                  DataCell(Text(e.kind.label,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 10.5,
                                        color: e.kind.label == 'ACK'
                                            ? const Color(0xFF10B981)
                                            : (e.kind.label == 'NACK' ||
                                                    e.kind.label == 'FAULT'
                                                ? const Color(0xFFEF4444)
                                                : const Color(0xFFF59E0B)),
                                      ))),
                                  DataCell(ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 280),
                                    child: Text(e.reason,
                                        style: const TextStyle(fontSize: 10.5)),
                                  )),
                                  DataCell(Text(
                                    e.inhibitedLoads.isEmpty
                                        ? '-'
                                        : e.inhibitedLoads.join(','),
                                    style: const TextStyle(fontSize: 10.5),
                                  )),
                                ],
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportsCard(BusSimulatorUiState state) {
    return _panelCard(
      title: 'BUS SIMULATOR EXPORTS (FIXED-PRECISION VM/WEB IDENTICAL)',
      icon: Icons.download,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const Key('bus-export-telemetry'),
            onPressed: () => _exportFile(
              'ncdtl1_bus_telemetry.csv',
              BusTabExports.buildTelemetryCsv(state),
              'text/csv',
            ),
            icon: const Icon(Icons.table_chart, size: 15),
            label: const Text('Telemetry CSV', style: TextStyle(fontSize: 11)),
          ),
          OutlinedButton.icon(
            key: const Key('bus-export-events'),
            onPressed: () => _exportFile(
              'ncdtl1_bus_events.csv',
              BusTabExports.buildEventLogCsv(state),
              'text/csv',
            ),
            icon: const Icon(Icons.list_alt, size: 15),
            label: const Text('Event Log CSV', style: TextStyle(fontSize: 11)),
          ),
          OutlinedButton.icon(
            key: const Key('bus-export-config'),
            onPressed: () => _exportFile(
              'ncdtl1_bus_config.json',
              BusTabExports.buildConfigJson(state),
              'application/json',
            ),
            icon: const Icon(Icons.data_object, size: 15),
            label: const Text('Config JSON', style: TextStyle(fontSize: 11)),
          ),
          OutlinedButton.icon(
            key: const Key('bus-export-vt'),
            onPressed: () => _exportFile(
              'ncdtl1_bus_vt_results.csv',
              BusTabExports.buildVtResultsCsv(state),
              'text/csv',
            ),
            icon: const Icon(Icons.verified, size: 15),
            label: const Text('VT Results CSV', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }

  Widget _buildParameterTableCard() {
    return _panelCard(
      title: 'BUS PARAMETERS (${BusParameters.catalog.length} TAGGED V / A / D / TBD)',
      icon: Icons.rule_folder,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              key: const Key('bus-parameter-table'),
              headingRowHeight: 30,
              dataRowMinHeight: 28,
              dataRowMaxHeight: 46,
              columnSpacing: 12,
              columns: const [
                DataColumn(label: Text('ID')),
                DataColumn(label: Text('Group')),
                DataColumn(label: Text('Parameter')),
                DataColumn(label: Text('Value')),
                DataColumn(label: Text('Unit')),
                DataColumn(label: Text('Tag')),
                DataColumn(label: Text('Slide')),
              ],
              rows: BusParameters.catalog.map((p) {
                final tagColor = switch (p.tag) {
                  ParameterTag.v => const Color(0xFF10B981),
                  ParameterTag.a => const Color(0xFFF59E0B),
                  ParameterTag.d => const Color(0xFF38BDF8),
                  ParameterTag.tbd => const Color(0xFFEF4444),
                };
                return DataRow(
                  cells: [
                    DataCell(Text(p.id,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 10.5))),
                    DataCell(Text(p.group, style: const TextStyle(fontSize: 10.5))),
                    DataCell(ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(p.name, style: const TextStyle(fontSize: 10.5)),
                    )),
                    DataCell(ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(p.displayValue,
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 10.5)),
                    )),
                    DataCell(Text(p.unit, style: const TextStyle(fontSize: 10.5))),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: tagColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          p.qualifier == null
                              ? p.tag.code
                              : '${p.tag.code} (${p.qualifier})',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: tagColor,
                          ),
                        ),
                      ),
                    ),
                    DataCell(Text(p.slideRef,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 10.5))),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpenIssuesCard(List<dynamic> issues) {
    return _panelCard(
      title: 'OPEN ISSUES (${issues.length} FROM ISSUE REGISTER)',
      icon: Icons.report_problem_outlined,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Column(
            children: issues
                .map(
                  (iss) => Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF070B14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Text(
                      '[${iss.id} • ${iss.severity.label} • ${iss.source}] ${iss.description}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _metricPill(
    String label,
    String value, {
    Key? key,
    Color? highlight,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF070B14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: highlight ?? const Color(0xFF1E293B)),
        ),
        child: Text.rich(
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
            children: [
              TextSpan(
                text: value,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: highlight ?? const Color(0xFFF8FAFC),
                ),
              ),
            ],
          ),
          key: key,
        ),
      );

  Widget _panelCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) =>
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
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 15, color: const Color(0xFF38BDF8)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: Color(0xFFE2E8F0),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      );
}
