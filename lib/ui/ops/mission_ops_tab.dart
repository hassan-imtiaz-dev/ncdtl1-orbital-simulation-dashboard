import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/comms/rf_parameters.dart';
import 'package:orbital_simulation_dashboard/export/file_saver.dart';
import 'package:orbital_simulation_dashboard/export/mission_ops_exporter.dart';
import 'package:orbital_simulation_dashboard/ops/mission_ops_models.dart';
import 'package:orbital_simulation_dashboard/payload/camera_profile.dart';
import 'package:orbital_simulation_dashboard/payload/optical_geometry.dart';
import 'package:orbital_simulation_dashboard/ui/designer/spacecraft_providers.dart';
import 'package:orbital_simulation_dashboard/ui/ops/ground_station_3d_widget.dart';
import 'package:orbital_simulation_dashboard/ui/ops/image_reassembly_view.dart';
import 'package:orbital_simulation_dashboard/ui/ops/mission_ops_providers.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

enum _OpsSubView {
  overview('Overview & RF/Optics'),
  groundStation('3D Ground Station & Passes'),
  imaging('Images & Reassembly'),
  thermal('Thermal & Constraints');

  const _OpsSubView(this.label);
  final String label;
}

/// Task 04 Mission Operations tab (`D04-A..D`).
///
/// Playback strictly reads committed simulation results (`s43`); scrubbing the
/// time cursor never triggers captures or mutates byte counters.
class MissionOpsTab extends ConsumerStatefulWidget {
  const MissionOpsTab({super.key});

  @override
  ConsumerState<MissionOpsTab> createState() => _MissionOpsTabState();
}

class _MissionOpsTabState extends ConsumerState<MissionOpsTab> {
  _OpsSubView _subView = _OpsSubView.overview;
  double _localCursorSeconds = 0.0;

  @override
  Widget build(BuildContext context) {
    final ops = ref.watch(missionOpsProvider);
    final notifier = ref.read(missionOpsProvider.notifier);
    final scAsync = ref.watch(spacecraftConfigProvider);
    final scCfg = scAsync.asData?.value;
    final clockState = ref.watch(clockProvider);
    final res = ops.result;

    // Combine local mission cursor (when >0) or shared clock cursor
    final effectiveSec = res == null
        ? 0.0
        : (_localCursorSeconds > 0.0
                ? _localCursorSeconds
                : clockState.elapsedSeconds)
            .clamp(0.0, res.config.durationSeconds - 1.0);
    final currentSample = res == null ? null : _nearestSample(res, effectiveSec);
    final cam = CameraProfile.byId(ops.cameraProfileId);
    final c09Ev = ComponentBandEvidence.fromSpacecraftConfig(scCfg);

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _buildControlHeader(context, ops, notifier, cam),
        const SizedBox(height: 10),
        _buildHonestWarningsBanner(c09Ev, cam, res),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<_OpsSubView>(
            segments: _OpsSubView.values
                .map(
                  (v) => ButtonSegment<_OpsSubView>(
                    value: v,
                    label: Text(v.label, key: Key('ops-sub-${v.name}')),
                  ),
                )
                .toList(),
            selected: <_OpsSubView>{_subView},
            onSelectionChanged: (sel) => setState(() => _subView = sel.first),
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (res != null) ...[
          _buildPlaybackBar(res, currentSample, effectiveSec),
          const SizedBox(height: 10),
        ],
        switch (_subView) {
          _OpsSubView.overview => _buildOverview(cam, c09Ev, ops, res, currentSample),
          _OpsSubView.groundStation => _buildGroundStationView(ops, res, currentSample),
          _OpsSubView.imaging => _buildImagingView(res),
          _OpsSubView.thermal => _buildThermalView(res),
        },
      ],
    );
  }

  Widget _buildControlHeader(
    BuildContext context,
    MissionOpsUiState ops,
    MissionOpsNotifier notifier,
    CameraProfile cam,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          DropdownButton<RfEvidenceMode>(
            key: const Key('ops-evidence-mode'),
            value: ops.evidenceMode,
            dropdownColor: const Color(0xFF0F172A),
            style: const TextStyle(fontSize: 11, color: Colors.white),
            items: RfEvidenceMode.values
                .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                .toList(),
            onChanged: ops.isRunning ? null : (v) => v != null ? notifier.setEvidenceMode(v) : null,
          ),
          DropdownButton<SpacecraftAntennaPattern>(
            key: const Key('ops-antenna-pattern'),
            value: ops.antennaPattern,
            dropdownColor: const Color(0xFF0F172A),
            style: const TextStyle(fontSize: 11, color: Colors.white),
            items: SpacecraftAntennaPattern.values
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: SizedBox(
                      width: 220,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                )
                .toList(),
            onChanged: ops.isRunning ? null : (v) => v != null ? notifier.setAntennaPattern(v) : null,
          ),
          DropdownButton<CameraProfileId>(
            key: const Key('ops-camera-profile'),
            value: ops.cameraProfileId,
            dropdownColor: const Color(0xFF0F172A),
            style: const TextStyle(fontSize: 11, color: Colors.white),
            items: CameraProfileId.values
                .map((id) => DropdownMenuItem(value: id, child: Text(id.label)))
                .toList(),
            onChanged: ops.isRunning ? null : (v) => v != null ? notifier.setCameraProfile(v) : null,
          ),
          DropdownButton<MissionOpsHorizon>(
            key: const Key('ops-horizon'),
            value: ops.horizon,
            dropdownColor: const Color(0xFF0F172A),
            style: const TextStyle(fontSize: 11, color: Colors.white),
            items: MissionOpsHorizon.values
                .map((h) => DropdownMenuItem(value: h, child: Text(h.label)))
                .toList(),
            onChanged: ops.isRunning ? null : (v) => v != null ? notifier.setHorizon(v) : null,
          ),
          FilterChip(
            label: const Text('TARGET_POINT Rate FF', style: TextStyle(fontSize: 11)),
            selected: ops.feedForwardEnabled,
            onSelected: ops.isRunning ? null : notifier.setFeedForward,
            visualDensity: VisualDensity.compact,
          ),
          ElevatedButton.icon(
            key: const Key('ops-run-btn'),
            onPressed: ops.isRunning ? null : () => notifier.runSimulation(),
            icon: ops.isRunning
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow, size: 16),
            label: Text(
              ops.isRunning ? 'Running...' : 'Run Simulation',
              style: const TextStyle(fontSize: 11),
            ),
          ),
          if (ops.result != null) ...[
            OutlinedButton.icon(
              key: const Key('ops-export-passes'),
              onPressed: () => _export(
                context,
                'ncdtl1_t04_passes.csv',
                MissionOpsExporter.passesToCsv(ops.result!),
                'text/csv',
              ),
              icon: const Icon(Icons.download, size: 14),
              label: const Text('Passes CSV', style: TextStyle(fontSize: 11)),
            ),
            OutlinedButton.icon(
              key: const Key('ops-export-summary'),
              onPressed: () => _export(
                context,
                'ncdtl1_t04_summary.json',
                MissionOpsExporter.summaryToJson(ops.result!),
                'application/json',
              ),
              icon: const Icon(Icons.code, size: 14),
              label: const Text('Summary JSON', style: TextStyle(fontSize: 11)),
            ),
          ],
          Text(
            ops.progressStage,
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

  Widget _buildHonestWarningsBanner(
    ComponentBandEvidence ev,
    CameraProfile cam,
    MissionOpsResult? res,
  ) {
    final hasThermalViolation = (res?.thermalViolations.isNotEmpty ?? false);
    final blockedLinks = res != null && res.cmdUplinkClosedPassCount == 0;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1612),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: (blockedLinks || hasThermalViolation)
              ? const Color(0xFFF59E0B)
              : const Color(0xFF334155),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Honest Engineering Disclosures (No Invented Evidence)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFFFBBF24),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '• C09 TRXVU: ${ev.c09Supports145_9Mhz && ev.c09Supports437Mhz ? "ISIS-CDP-DSH-0001 lists 145.8-146 MHz UL / 435-438 MHz DL (A - band option to be specified at order)" : "UNVERIFIED"} | '
            'C10 Antenna: ${ev.c10Supports145_9Mhz && ev.c10Supports437Mhz ? "VERIFIED" : "UNVERIFIED (datasheet open -> EVIDENCE blocks links)"}',
            style: const TextStyle(fontSize: 10, color: Color(0xFFFDE68A)),
          ),
          Text(
            '• Camera ${cam.id.code}: ${cam.id == CameraProfileId.xcamC3d ? "Reference optics (A); swapping C11 (10 g) -> XCAM C3D (85 g) gives 1268.5 g known mass / -98.5 g deficit" : "Task 02 C11 focal length & pitch TBD (captures blocked)"}',
            style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
          ),
          if (hasThermalViolation)
            Text(
              '• THERMAL VIOLATION (not hidden): C02 EPS cold limit (-20.0 °C) violated for '
              '${res!.totalThermalViolationSeconds} s across ${res.thermalViolations.length} episodes '
              '(min Ts = ${res.minTsDegC.toStringAsFixed(2)} °C). Logged as ISS-28.',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Color(0xFFF87171),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlaybackBar(
    MissionOpsResult res,
    OpsTelemetrySample? sample,
    double effectiveSec,
  ) {
    final maxSec = math.max(1.0, (res.config.durationSeconds - 1).toDouble());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Row(
        children: [
          const Text(
            'Committed Playback:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Color(0xFF38BDF8),
            ),
          ),
          Expanded(
            child: Slider(
              key: const Key('ops-playback-slider'),
              value: effectiveSec.clamp(0.0, maxSec),
              min: 0.0,
              max: maxSec,
              onChanged: (v) => setState(() => _localCursorSeconds = v),
            ),
          ),
          Text(
            sample == null
                ? 't=0 s'
                : 'Day ${(sample.tSeconds / 86400).toStringAsFixed(2)} | '
                    'SOC ${sample.batterySocPct.toStringAsFixed(1)}% | '
                    'Ts ${sample.structureTempDegC.toStringAsFixed(1)}°C | '
                    'Q ${sample.queuedBytes} B',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: Color(0xFFE2E8F0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(
    CameraProfile cam,
    ComponentBandEvidence ev,
    MissionOpsUiState ops,
    MissionOpsResult? res,
    OpsTelemetrySample? sample,
  ) {
    final gsdStr = cam.hasCompleteOptics
        ? '${OpticalGeometryCalculator.computeGsdM(altitudeM: 500000, pixelPitchUm: cam.pixelPitchUm!, focalLengthMm: cam.focalLengthMm!).toStringAsFixed(2)} m'
        : 'TBD';
    final fpStr = cam.hasCompleteOptics
        ? (() {
            final gsdM = OpticalGeometryCalculator.computeGsdM(
              altitudeM: 500000,
              pixelPitchUm: cam.pixelPitchUm!,
              focalLengthMm: cam.focalLengthMm!,
            );
            final fpWKm = (gsdM * cam.pixelsX) / 1000.0;
            final fpHKm = (gsdM * cam.pixelsY) / 1000.0;
            final hfov = OpticalGeometryCalculator.computeFovDeg(
              pixels: cam.pixelsX,
              pixelPitchUm: cam.pixelPitchUm!,
              focalLengthMm: cam.focalLengthMm!,
            );
            final vfov = OpticalGeometryCalculator.computeFovDeg(
              pixels: cam.pixelsY,
              pixelPitchUm: cam.pixelPitchUm!,
              focalLengthMm: cam.focalLengthMm!,
            );
            return '${fpWKm.toStringAsFixed(2)} x ${fpHKm.toStringAsFixed(2)} km '
                '(HFOV ${hfov.toStringAsFixed(2)}° / VFOV ${vfov.toStringAsFixed(2)}°)';
          })()
        : 'TBD';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _metricCard(
              'Optical Profile (${cam.id.code})',
              [
                'Frame: ${cam.pixelsX}x${cam.pixelsY} (${cam.rawFrameBytes} B)',
                'GSD @ 500 km: $gsdStr',
                'Footprint: $fpStr',
                'Swap Mass Note: ${cam.id == CameraProfileId.xcamC3d ? "1268.5 g known / -98.5 g (D)" : "1193.5 g baseline / -23.5 g"}',
              ],
            ),
            _metricCard(
              'RF & TT&C (${ops.evidenceMode.name})',
              res == null
                  ? [
                      'C09 Bands: ${ev.c09Supports145_9Mhz}/${ev.c09Supports437Mhz} (ISIS-CDP-DSH-0001)',
                      'C10 Antenna: ${ev.c10Supports145_9Mhz}/${ev.c10Supports437Mhz}',
                      'Run simulation to populate pass closure.',
                    ]
                  : [
                      'IST Passes: ${res.passes.length}',
                      'CMD UL Closed: ${res.cmdUplinkClosedPassCount} | HK DL: ${res.hkDownlinkClosedPassCount} | Img DL: ${res.imageDownlinkClosedPassCount}',
                      'Antenna: ${res.config.rfConfig.spacecraftAntennaPattern.name}',
                      'Runtime: ${res.elapsedComputeMs.toStringAsFixed(0)} ms',
                    ],
            ),
            _metricCard(
              'Captures & Deliveries',
              res == null
                  ? ['Pending run...']
                  : [
                      'Opportunities: ${res.captureOpportunities} | Attempts: ${res.captureAttempts}',
                      'Successes: ${res.captureSuccesses} | Delivered: ${res.deliveredImages.length}',
                      'Aborts: ${res.abortCountsByReason.isEmpty ? "None" : res.abortCountsByReason}',
                      'Max capture pointing err: ${res.maxCapturePointingErrorDeg.toStringAsFixed(4)}°',
                    ],
            ),
            _metricCard(
              'Conservation & Bus Health',
              res == null
                  ? ['Pending run...']
                  : [
                      'Min SOC: ${res.minSocPct.toStringAsFixed(3)} % | SAFE entries: ${res.safeEntryCount}',
                      'Ts [${res.minTsDegC.toStringAsFixed(2)}, ${res.maxTsDegC.toStringAsFixed(2)}] °C | Tb [${res.minTbDegC.toStringAsFixed(2)}, ${res.maxTbDegC.toStringAsFixed(2)}] °C',
                      'Bytes gen=${res.totalBytesGenerated}, rx=${res.totalBytesReceivedOnGround}, bal=${res.byteBalanceOk}',
                      'Energy residual ratio: ${res.energyConservationResidualRatio.toStringAsExponential(3)}',
                    ],
            ),
          ],
        ),
        if (sample != null) ...[
          const SizedBox(height: 10),
          _metricCard(
            'Cursor Snapshot (${sample.utc.toIso8601String()})',
            [
              'Orbit: ${sample.satLatDeg.toStringAsFixed(2)}°, ${sample.satLonDeg.toStringAsFixed(2)}°, alt ${sample.satAltKm.toStringAsFixed(1)} km (${sample.sunlit ? "SUNLIT" : "ECLIPSE"})',
              'Attitude: ${sample.attitudeMode.name} | Pointing err ${sample.pointingErrorDeg.toStringAsFixed(4)}° | Max h_w ${sample.maxWheelMomentumNms.toStringAsExponential(3)} Nms',
              'Power: Base ${sample.baselineLoadW.toStringAsFixed(2)} W + Cam ${sample.cameraLoadW.toStringAsFixed(3)} W + Radio ${sample.radioDcLoadW.toStringAsFixed(2)} W | SOC ${sample.batterySocPct.toStringAsFixed(2)}%',
              'IST: ${sample.inIstPass ? "IN PASS (Az ${sample.istAzDeg.toStringAsFixed(1)}°, El ${sample.istElDeg.toStringAsFixed(1)}°, DL ${sample.dlMarginDb?.toStringAsFixed(2)} dB)" : "Out of mask"}',
            ],
            fullWidth: true,
          ),
        ],
      ],
    );
  }

  Widget _buildGroundStationView(
    MissionOpsUiState ops,
    MissionOpsResult? res,
    OpsTelemetrySample? sample,
  ) {
    final notifier = ref.read(missionOpsProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 390,
          child: GroundStation3DWidget(
            selectedEquipment: ops.selectedEquipment,
            onSelectEquipment: notifier.selectEquipment,
            mountAzDeg: sample?.mountAzDeg ?? 180.0,
            mountElDeg: sample?.mountElDeg ?? 0.0,
            targetAzDeg: sample?.istAzDeg ?? 0.0,
            targetElDeg: sample?.istElDeg ?? 0.0,
            boresightErrorDeg: sample?.mountBoresightErrDeg ?? 0.0,
            inPass: sample?.inIstPass ?? false,
            utcLabel: sample?.utc.toIso8601String() ?? '2026-11-23T00:00:00.000Z',
          ),
        ),
        const SizedBox(height: 10),
        if (res != null) _buildPassTable(res),
      ],
    );
  }

  Widget _buildPassTable(MissionOpsResult res) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'IST-GS-01 Pass Summary (${res.passes.length} passes)',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFF8FAFC),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 28,
              dataRowMinHeight: 24,
              dataRowMaxHeight: 28,
              columnSpacing: 12,
              columns: const [
                DataColumn(label: Text('#', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('AOS UTC', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Dur (s)', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Max El', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('PrePos Az', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Min UL/DL (dB)', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Neg DL s', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Bytes DL', style: TextStyle(fontSize: 10))),
                DataColumn(label: Text('Gates (CMD/HK/IMG)', style: TextStyle(fontSize: 10))),
              ],
              rows: res.passes.take(25).map((p) {
                return DataRow(
                  cells: [
                    DataCell(Text('${p.passNumber}', style: const TextStyle(fontSize: 10))),
                    DataCell(Text(p.aosUtc.toIso8601String().substring(0, 19), style: const TextStyle(fontFamily: 'monospace', fontSize: 10))),
                    DataCell(Text(p.durationSeconds.toStringAsFixed(0), style: const TextStyle(fontSize: 10))),
                    DataCell(Text('${p.maxElevationDeg.toStringAsFixed(1)}°', style: const TextStyle(fontSize: 10))),
                    DataCell(Text('${p.prePositionedAzDeg.toStringAsFixed(1)}°', style: const TextStyle(fontSize: 10))),
                    DataCell(Text('${p.minUlMarginDb.toStringAsFixed(1)} / ${p.minDlMarginDb.toStringAsFixed(1)}', style: const TextStyle(fontSize: 10))),
                    DataCell(Text('${p.negDlMarginSeconds}', style: TextStyle(fontSize: 10, color: p.negDlMarginSeconds > 0 ? Colors.amber : null))),
                    DataCell(Text('${p.bytesDownlinked}', style: const TextStyle(fontSize: 10))),
                    DataCell(Text('${p.cmdUplinkClosed ? "OK" : "BLK"}/${p.hkDownlinkClosed ? "OK" : "BLK"}/${p.imageDownlinkClosed ? "OK" : "BLK"}', style: const TextStyle(fontSize: 10))),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImagingView(MissionOpsResult? res) {
    if (res == null) {
      return const Text(
        'Run simulation to inspect synthetic images, ARQ chunk reassembly, and capture logs.',
        style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ImageReassemblyView(result: res),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1120),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Capture Events Log (${res.captureLogs.length} entries)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF8FAFC),
                ),
              ),
              const SizedBox(height: 6),
              ...res.captureLogs.take(25).map(
                    (c) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${c.utc.toIso8601String()} | ${c.status} | offNadir=${c.offNadirDeg.toStringAsFixed(1)}° | '
                        'sunEl=${c.targetSunElevDeg.toStringAsFixed(1)}° | err=${c.boresightErrorDeg.toStringAsFixed(3)}° | ${c.reason}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: c.status == 'ATTEMPT_SUCCESS'
                              ? const Color(0xFF34D399)
                              : const Color(0xFFFCA5A5),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildThermalView(MissionOpsResult? res) {
    if (res == null) {
      return const Text(
        'Run simulation to inspect C02/C04/C05 temperature limit violations.',
        style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
      );
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Temperature Limit Violations (${res.thermalViolations.length} episodes, total ${res.totalThermalViolationSeconds} s)',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFF87171),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Range observed: Ts [${res.minTsDegC.toStringAsFixed(2)}, ${res.maxTsDegC.toStringAsFixed(2)}] °C | '
            'Tb [${res.minTbDegC.toStringAsFixed(2)}, ${res.maxTbDegC.toStringAsFixed(2)}] °C (Battery/ADCS limits TBD)',
            style: const TextStyle(fontSize: 10, color: Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 8),
          ...res.thermalViolations.take(30).map(
                (v) => Text(
                  '• ${v.limitLabel}: ${v.startUtc.toIso8601String()} -> ${v.endUtc.toIso8601String()} '
                  '(${v.durationSeconds} s), extreme=${v.extremeTempDegC.toStringAsFixed(3)} °C',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: Color(0xFFFCA5A5),
                  ),
                ),
              ),
          if (res.thermalViolations.length > 30)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '... (${res.thermalViolations.length - 30} additional episodes; export Thermal Violations CSV for full list)',
                style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _metricCard(
    String title,
    List<String> lines, {
    bool fullWidth = false,
  }) {
    return Container(
      width: fullWidth ? double.infinity : 340,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF38BDF8),
            ),
          ),
          const SizedBox(height: 4),
          ...lines.map(
            (l) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                l,
                style: const TextStyle(fontSize: 10, color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  OpsTelemetrySample? _nearestSample(MissionOpsResult res, double tSec) {
    final list = res.telemetryDecimated;
    if (list.isEmpty) return null;
    var lo = 0;
    var hi = list.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (list[mid].tSeconds < tSec) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return list[lo];
  }

  Future<void> _export(
    BuildContext context,
    String filename,
    String content,
    String mime,
  ) async {
    final msg = await saveTextFile(
      filename: filename,
      contents: content,
      mimeType: mime,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
