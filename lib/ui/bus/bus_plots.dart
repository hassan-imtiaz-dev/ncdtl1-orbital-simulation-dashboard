import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:orbital_simulation_dashboard/bus/config/bus_parameters.dart';
import 'package:orbital_simulation_dashboard/bus/obsw/modes.dart';
import 'package:orbital_simulation_dashboard/bus/sim/telemetry_snapshot.dart';

/// Plot category selector covering every Task 03 §7 required telemetry curve.
enum BusPlotGroup {
  epsAndBattery('Power, Load & Battery'),
  thermal('Thermal & Heat Terms'),
  attitudeAndActuators('Attitude, Wheels & Rail');

  const BusPlotGroup(this.label);
  final String label;
}

class _SeriesSpec {
  const _SeriesSpec({
    required this.name,
    required this.color,
    required this.extract,
  });

  final String name;
  final Color color;
  final double Function(BusTelemetrySnapshot s) extract;
}

class _RefLineSpec {
  const _RefLineSpec({
    required this.value,
    required this.label,
    required this.color,
  });

  final double value;
  final String label;
  final Color color;
}

/// Interactive multi-panel 1 s bus telemetry plotter with eclipse shading,
/// min/max decimation for 11,401+ snapshots, zoom/pan, threshold lines, and
/// live cursor readout.
class BusTelemetryPlotsPanel extends StatefulWidget {
  const BusTelemetryPlotsPanel({
    super.key,
    required this.snapshots,
    required this.cursorIndex,
    required this.onCursorChanged,
  });

  final List<BusTelemetrySnapshot> snapshots;
  final int cursorIndex;
  final ValueChanged<int> onCursorChanged;

  @override
  State<BusTelemetryPlotsPanel> createState() => _BusTelemetryPlotsPanelState();
}

class _BusTelemetryPlotsPanelState extends State<BusTelemetryPlotsPanel> {
  BusPlotGroup _group = BusPlotGroup.epsAndBattery;
  double _zoom = 1.0;
  double _panStartFrac = 0.0; // 0..1 of timeline left edge
  int? _hoverIndex;

  void _setZoom(double nextZoom) {
    final z = nextZoom.clamp(1.0, 32.0);
    final windowFrac = 1.0 / z;
    final cursorFrac = widget.snapshots.length <= 1
        ? 0.0
        : widget.cursorIndex / (widget.snapshots.length - 1);
    final nextStart = (cursorFrac - windowFrac * 0.5)
        .clamp(0.0, math.max(0.0, 1.0 - windowFrac))
        .toDouble();
    setState(() {
      _zoom = z;
      _panStartFrac = nextStart;
    });
  }

  void _handlePan(double deltaDx, double chartWidth) {
    if (_zoom <= 1.0 || chartWidth <= 0.0) return;
    final windowFrac = 1.0 / _zoom;
    final deltaFrac = -(deltaDx / chartWidth) * windowFrac;
    setState(() {
      _panStartFrac = (_panStartFrac + deltaFrac)
          .clamp(0.0, math.max(0.0, 1.0 - windowFrac))
          .toDouble();
    });
  }

  @override
  Widget build(BuildContext context) {
    final snaps = widget.snapshots;
    if (snaps.isEmpty) {
      return const Center(child: Text('No telemetry snapshots.'));
    }

    final n = snaps.length;
    final windowFrac = 1.0 / _zoom;
    final maxStart = math.max(0.0, 1.0 - windowFrac);
    final startFrac = _panStartFrac.clamp(0.0, maxStart);
    final endFrac = math.min(1.0, startFrac + windowFrac);
    final iStart = (startFrac * (n - 1)).floor().clamp(0, n - 1);
    final iEnd = math.max(iStart, (endFrac * (n - 1)).ceil().clamp(0, n - 1));
    final activeIdx =
        (_hoverIndex ?? widget.cursorIndex).clamp(0, n - 1);
    final activeSnap = snaps[activeIdx];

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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              SegmentedButton<BusPlotGroup>(
                segments: BusPlotGroup.values
                    .map(
                      (g) => ButtonSegment<BusPlotGroup>(
                        value: g,
                        label: Text(g.label, style: const TextStyle(fontSize: 11)),
                      ),
                    )
                    .toList(),
                selected: <BusPlotGroup>{_group},
                onSelectionChanged: (s) => setState(() => _group = s.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: WidgetStateProperty.all(
                    const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'View t=${snaps[iStart].tSeconds.toStringAsFixed(0)}..${snaps[iEnd].tSeconds.toStringAsFixed(0)} s (${_zoom.toStringAsFixed(1)}x)',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Zoom out',
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoom > 1.0 ? () => _setZoom(_zoom / 2.0) : null,
                    icon: const Icon(Icons.zoom_out),
                  ),
                  IconButton(
                    tooltip: 'Zoom in',
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoom < 32.0 ? () => _setZoom(_zoom * 2.0) : null,
                    icon: const Icon(Icons.zoom_in),
                  ),
                  IconButton(
                    tooltip: 'Reset zoom',
                    iconSize: 16,
                    visualDensity: VisualDensity.compact,
                    onPressed: _zoom != 1.0 ? () => _setZoom(1.0) : null,
                    icon: const Icon(Icons.fit_screen),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildCursorReadoutBar(activeSnap),
          const SizedBox(height: 8),
          ..._buildChartsForGroup(snaps, iStart, iEnd, activeIdx),
          const SizedBox(height: 8),
          _buildModeTimelineBar(snaps, iStart, iEnd, activeIdx),
        ],
      ),
    );
  }

  Widget _buildCursorReadoutBar(BusTelemetrySnapshot s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          _kv('t', '${s.tSeconds.toStringAsFixed(0)} s'),
          _kv('Mode', s.mode.label),
          _kv('Sun/Ecl', s.eclipse ? 'ECLIPSE' : 'SUNLIT'),
          _kv('Array/Bus', '${s.arrayPowerW.toStringAsFixed(2)} / ${s.busGenPowerW.toStringAsFixed(2)} W'),
          _kv('Load Dem/Srv', '${s.enabledLoadW.toStringAsFixed(2)} / ${s.servedLoadW.toStringAsFixed(2)} W'),
          _kv('Batt', '${s.batteryEnergyWh.toStringAsFixed(3)} Wh (${s.batterySocPct.toStringAsFixed(2)}%)'),
          _kv('Ts/Tb', '${s.structureTempDegC.toStringAsFixed(2)} / ${s.batteryTempDegC.toStringAsFixed(2)} degC'),
          _kv('PointErr', '${s.pointingErrorDeg.toStringAsFixed(4)} deg'),
          _kv('Rail', '${s.motorRailV.toStringAsFixed(2)} V'),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Text.rich(
        TextSpan(
          text: '$k: ',
          style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          children: [
            TextSpan(
              text: v,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFFE2E8F0),
              ),
            ),
          ],
        ),
      );

  List<Widget> _buildChartsForGroup(
    List<BusTelemetrySnapshot> snaps,
    int iStart,
    int iEnd,
    int activeIdx,
  ) {
    switch (_group) {
      case BusPlotGroup.epsAndBattery:
        return [
          _singleChart(
            title: 'SOLAR FACES (+X, -X, +Y, -Y), ARRAY & BUS POWER [W]',
            unit: 'W',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            series: [
              _SeriesSpec(name: 'Array', color: const Color(0xFFFACC15), extract: (s) => s.arrayPowerW),
              _SeriesSpec(name: 'Bus Gen', color: const Color(0xFF22C55E), extract: (s) => s.busGenPowerW),
              _SeriesSpec(name: '+X', color: const Color(0xFF38BDF8), extract: (s) => s.facePlusXW),
              _SeriesSpec(name: '-X', color: const Color(0xFFA855F7), extract: (s) => s.faceMinusXW),
              _SeriesSpec(name: '+Y', color: const Color(0xFFF97316), extract: (s) => s.facePlusYW),
              _SeriesSpec(name: '-Y', color: const Color(0xFFEC4899), extract: (s) => s.faceMinusYW),
            ],
          ),
          const SizedBox(height: 8),
          _singleChart(
            title: 'LOAD DEMANDED & SERVED [W] + ACTUATOR POWER [W]',
            unit: 'W',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            series: [
              _SeriesSpec(name: 'Demanded', color: const Color(0xFFF59E0B), extract: (s) => s.enabledLoadW),
              _SeriesSpec(name: 'Served', color: const Color(0xFF10B981), extract: (s) => s.servedLoadW),
              _SeriesSpec(name: 'Actuators', color: const Color(0xFF38BDF8), extract: (s) => s.actuatorTotalPowerW),
            ],
          ),
          const SizedBox(height: 8),
          _singleChart(
            title: 'BATTERY SOC [%] (SAFE <= 20%, RECOVERY >= 30%) & ENERGY [Wh]',
            unit: '% / Wh',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            forcedMin: 0.0,
            forcedMax: 105.0,
            refLines: const [
              _RefLineSpec(value: 20.0, label: 'SAFE 20%', color: Color(0xFFEF4444)),
              _RefLineSpec(value: 30.0, label: 'RECOVER 30%', color: Color(0xFFF59E0B)),
            ],
            series: [
              _SeriesSpec(name: 'SOC %', color: const Color(0xFF38BDF8), extract: (s) => s.batterySocPct),
              _SeriesSpec(name: 'E_batt Wh', color: const Color(0xFFA855F7), extract: (s) => s.batteryEnergyWh),
            ],
          ),
        ];

      case BusPlotGroup.thermal:
        return [
          _singleChart(
            title: 'TEMPERATURES Ts & Tb [degC] (C02/C04/C05 VERIFIED LIMITS; BATTERY/ADCS TBD)',
            unit: 'degC',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            refLines: const [
              _RefLineSpec(value: BusParameters.epsC02MaxDegC, label: 'C02 +70', color: Color(0xFFEF4444)),
              _RefLineSpec(value: BusParameters.obcC05MaxDegC, label: 'C05 +65', color: Color(0xFFF97316)),
              _RefLineSpec(value: BusParameters.epsC02MinDegC, label: 'C02 -20', color: Color(0xFF38BDF8)),
              _RefLineSpec(value: BusParameters.solarC04MaxDegC, label: 'C04 +80', color: Color(0xFFF43F5E)),
              _RefLineSpec(value: BusParameters.solarC04MinDegC, label: 'C04 -40', color: Color(0xFF818CF8)),
            ],
            series: [
              _SeriesSpec(name: 'Ts (Structure)', color: const Color(0xFFF97316), extract: (s) => s.structureTempDegC),
              _SeriesSpec(name: 'Tb (Battery)', color: const Color(0xFF22D3EE), extract: (s) => s.batteryTempDegC),
            ],
          ),
          const SizedBox(height: 8),
          _singleChart(
            title: 'HEAT TERMS: Q_solar, Q_rad, Q_cond (S->B), Q_int, Q_disturb [W]',
            unit: 'W',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            series: [
              _SeriesSpec(name: 'Q_solar', color: const Color(0xFFFACC15), extract: (s) => s.qSolarW),
              _SeriesSpec(name: 'Q_rad', color: const Color(0xFFEF4444), extract: (s) => s.qRadW),
              _SeriesSpec(name: 'Q_cond', color: const Color(0xFF22D3EE), extract: (s) => s.qCondStructureToBatteryW),
              _SeriesSpec(name: 'Q_int', color: const Color(0xFF22C55E), extract: (s) => s.qInternalStructureW + s.qInternalBatteryW),
              _SeriesSpec(name: 'Q_disturb', color: const Color(0xFFA855F7), extract: (s) => s.qDisturbanceW),
            ],
          ),
        ];

      case BusPlotGroup.attitudeAndActuators:
        return [
          _singleChart(
            title: 'POINTING ERROR [deg] & MOTOR RAIL [V] (MIN 6.4 V GATE)',
            unit: 'deg / V',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            refLines: const [
              _RefLineSpec(value: BusParameters.wheelMotorRailMinV, label: 'Rail 6.4V', color: Color(0xFFEF4444)),
            ],
            series: [
              _SeriesSpec(name: 'PointErr deg', color: const Color(0xFF22D3EE), extract: (s) => s.pointingErrorDeg),
              _SeriesSpec(name: 'Rail V', color: const Color(0xFFF59E0B), extract: (s) => s.motorRailV),
            ],
          ),
          const SizedBox(height: 8),
          _singleChart(
            title: 'BODY ANGULAR RATE wx, wy, wz [rad/s]',
            unit: 'rad/s',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            series: [
              _SeriesSpec(name: 'wx', color: const Color(0xFFEF4444), extract: (s) => s.omegaBodyRadS.x),
              _SeriesSpec(name: 'wy', color: const Color(0xFF22C55E), extract: (s) => s.omegaBodyRadS.y),
              _SeriesSpec(name: 'wz', color: const Color(0xFF3B82F6), extract: (s) => s.omegaBodyRadS.z),
            ],
          ),
          const SizedBox(height: 8),
          _singleChart(
            title: 'REACTION WHEEL MOMENTUM hw [mN.m.s] (SATURATION h_max = +/-1.77 mN.m.s)',
            unit: 'mN.m.s',
            snaps: snaps,
            iStart: iStart,
            iEnd: iEnd,
            activeIdx: activeIdx,
            refLines: [
              _RefLineSpec(
                value: BusParameters.wheelMaxMomentumNms * 1000.0,
                label: '+h_max',
                color: const Color(0xFFEF4444),
              ),
              _RefLineSpec(
                value: -BusParameters.wheelMaxMomentumNms * 1000.0,
                label: '-h_max',
                color: const Color(0xFFEF4444),
              ),
            ],
            series: [
              _SeriesSpec(name: 'hw_x', color: const Color(0xFFEF4444), extract: (s) => s.wheelMomentumNms.x * 1000.0),
              _SeriesSpec(name: 'hw_y', color: const Color(0xFF22C55E), extract: (s) => s.wheelMomentumNms.y * 1000.0),
              _SeriesSpec(name: 'hw_z', color: const Color(0xFF38BDF8), extract: (s) => s.wheelMomentumNms.z * 1000.0),
            ],
          ),
        ];
    }
  }

  Widget _singleChart({
    required String title,
    required String unit,
    required List<BusTelemetrySnapshot> snaps,
    required int iStart,
    required int iEnd,
    required int activeIdx,
    required List<_SeriesSpec> series,
    List<_RefLineSpec> refLines = const <_RefLineSpec>[],
    double? forcedMin,
    double? forcedMax,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: Color(0xFFCBD5E1),
                ),
              ),
              Wrap(
                spacing: 8,
                children: series
                    .map(
                      (s) => Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 8, height: 3, color: s.color),
                          const SizedBox(width: 3),
                          Text(
                            s.name,
                            style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 122,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                void selectAtDx(double dx) {
                  final leftPad = 48.0;
                  final plotW = math.max(1.0, constraints.maxWidth - leftPad - 8.0);
                  final frac = ((dx - leftPad) / plotW).clamp(0.0, 1.0);
                  final idx = (iStart + (frac * (iEnd - iStart)).round())
                      .clamp(0, snaps.length - 1);
                  widget.onCursorChanged(idx);
                }

                return MouseRegion(
                  onExit: (_) => setState(() => _hoverIndex = null),
                  onHover: (evt) {
                    final leftPad = 48.0;
                    final plotW = math.max(1.0, constraints.maxWidth - leftPad - 8.0);
                    final frac = ((evt.localPosition.dx - leftPad) / plotW).clamp(0.0, 1.0);
                    setState(() {
                      _hoverIndex = (iStart + (frac * (iEnd - iStart)).round())
                          .clamp(0, snaps.length - 1);
                    });
                  },
                  child: GestureDetector(
                    onTapDown: (d) => selectAtDx(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) {
                      if (_zoom > 1.0) {
                        _handlePan(d.delta.dx, constraints.maxWidth - 56.0);
                      } else {
                        selectAtDx(d.localPosition.dx);
                      }
                    },
                    child: CustomPaint(
                      painter: _TimeSeriesPainter(
                        snaps: snaps,
                        iStart: iStart,
                        iEnd: iEnd,
                        activeIdx: activeIdx,
                        series: series,
                        refLines: refLines,
                        unit: unit,
                        forcedMin: forcedMin,
                        forcedMax: forcedMax,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeTimelineBar(
    List<BusTelemetrySnapshot> snaps,
    int iStart,
    int iEnd,
    int activeIdx,
  ) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF070B14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Text(
                'OBSW MODE TIMELINE (CYAN = NOMINAL, AMBER/RED = SAFE, INDIGO = ECLIPSE)',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 18,
            width: double.infinity,
            child: CustomPaint(
              painter: _ModeTimelinePainter(
                snaps: snaps,
                iStart: iStart,
                iEnd: iEnd,
                activeIdx: activeIdx,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeSeriesPainter extends CustomPainter {
  _TimeSeriesPainter({
    required this.snaps,
    required this.iStart,
    required this.iEnd,
    required this.activeIdx,
    required this.series,
    required this.refLines,
    required this.unit,
    this.forcedMin,
    this.forcedMax,
  });

  final List<BusTelemetrySnapshot> snaps;
  final int iStart;
  final int iEnd;
  final int activeIdx;
  final List<_SeriesSpec> series;
  final List<_RefLineSpec> refLines;
  final String unit;
  final double? forcedMin;
  final double? forcedMax;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 48.0;
    const rightPad = 8.0;
    const topPad = 6.0;
    const bottomPad = 16.0;
    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    final span = math.max(1, iEnd - iStart);

    // Compute min/max over visible slice (envelope scan)
    var minY = forcedMin ?? double.infinity;
    var maxY = forcedMax ?? double.negativeInfinity;
    for (var i = iStart; i <= iEnd; i++) {
      final s = snaps[i];
      for (final ser in series) {
        final v = ser.extract(s);
        if (forcedMin == null && v < minY) minY = v;
        if (forcedMax == null && v > maxY) maxY = v;
      }
    }
    if (!minY.isFinite || !maxY.isFinite) {
      minY = 0.0;
      maxY = 1.0;
    }
    if ((maxY - minY).abs() < 1e-9) {
      minY -= 1.0;
      maxY += 1.0;
    } else if (forcedMin == null || forcedMax == null) {
      final pad = (maxY - minY) * 0.08;
      if (forcedMin == null) minY -= pad;
      if (forcedMax == null) maxY += pad;
    }

    double xFor(int idx) =>
        plotRect.left + ((idx - iStart) / span) * plotRect.width;
    double yFor(double v) =>
        plotRect.bottom - ((v - minY) / (maxY - minY)) * plotRect.height;

    // 1. Eclipse vertical shading (decimated into pixel buckets)
    final buckets = math.min(plotRect.width.ceil().clamp(1, 500), span + 1);
    final eclPaint = Paint()..color = const Color(0x336366F1);
    for (var b = 0; b < buckets; b++) {
      final a = iStart + ((b * span) / buckets).floor();
      final c = iStart + (((b + 1) * span) / buckets).ceil();
      var anyEclipse = false;
      for (var k = a; k <= c && k <= iEnd; k++) {
        if (snaps[k].eclipse) {
          anyEclipse = true;
          break;
        }
      }
      if (anyEclipse) {
        final x0 = plotRect.left + (b / buckets) * plotRect.width;
        final x1 = plotRect.left + ((b + 1) / buckets) * plotRect.width;
        canvas.drawRect(
          Rect.fromLTRB(x0, plotRect.top, x1, plotRect.bottom),
          eclPaint,
        );
      }
    }

    // 2. Grid lines + Y labels
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 0.8;
    for (var g = 0; g <= 2; g++) {
      final frac = g / 2.0;
      final val = minY + frac * (maxY - minY);
      final y = yFor(val);
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
      _paintText(
        canvas,
        val.abs() >= 100 || val == 0
            ? val.toStringAsFixed(0)
            : (val.abs() >= 1 ? val.toStringAsFixed(1) : val.toStringAsFixed(3)),
        Offset(2, y - 6),
        const Color(0xFF94A3B8),
        8.5,
      );
    }
    _paintText(
      canvas,
      unit,
      Offset(2, plotRect.bottom + 2),
      const Color(0xFF64748B),
      8.5,
    );

    // 3. Reference / limit horizontal lines
    for (final rl in refLines) {
      if (rl.value >= minY && rl.value <= maxY) {
        final y = yFor(rl.value);
        canvas.drawLine(
          Offset(plotRect.left, y),
          Offset(plotRect.right, y),
          Paint()
            ..color = rl.color.withValues(alpha: 0.65)
            ..strokeWidth = 1.0,
        );
        _paintText(
          canvas,
          rl.label,
          Offset(plotRect.left + 4, y - 10),
          rl.color,
          8.5,
        );
      }
    }

    // 4. Series traces (min/max decimation envelope when span > 450)
    final maxCols = 420;
    for (final ser in series) {
      final p = Paint()
        ..color = ser.color
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke;
      final path = Path();
      if (span <= maxCols) {
        for (var i = iStart; i <= iEnd; i++) {
          final pt = Offset(xFor(i), yFor(ser.extract(snaps[i])));
          if (i == iStart) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
      } else {
        var first = true;
        for (var b = 0; b < maxCols; b++) {
          final a = iStart + ((b * span) / maxCols).floor();
          final c = math.min(iEnd, iStart + (((b + 1) * span) / maxCols).floor());
          var bMin = double.infinity;
          var bMax = double.negativeInfinity;
          for (var k = a; k <= c; k++) {
            final val = ser.extract(snaps[k]);
            if (val < bMin) bMin = val;
            if (val > bMax) bMax = val;
          }
          final x = plotRect.left + ((b + 0.5) / maxCols) * plotRect.width;
          final yLo = yFor(bMin);
          final yHi = yFor(bMax);
          if (first) {
            path.moveTo(x, yLo);
            first = false;
          } else {
            path.lineTo(x, yLo);
          }
          if ((yLo - yHi).abs() > 0.5) {
            path.lineTo(x, yHi);
          }
        }
      }
      canvas.drawPath(path, p);
    }

    // 5. X time axis labels + active cursor line
    final tStartLabel = '${snaps[iStart].tSeconds.toStringAsFixed(0)} s';
    final tMidIdx = (iStart + iEnd) ~/ 2;
    final tMidLabel = '${snaps[tMidIdx].tSeconds.toStringAsFixed(0)} s';
    final tEndLabel = '${snaps[iEnd].tSeconds.toStringAsFixed(0)} s';
    _paintText(canvas, tStartLabel, Offset(plotRect.left, plotRect.bottom + 2), const Color(0xFF94A3B8), 8.5);
    _paintText(canvas, tMidLabel, Offset(plotRect.center.dx - 16, plotRect.bottom + 2), const Color(0xFF94A3B8), 8.5);
    _paintText(canvas, tEndLabel, Offset(plotRect.right - 36, plotRect.bottom + 2), const Color(0xFF94A3B8), 8.5);

    if (activeIdx >= iStart && activeIdx <= iEnd) {
      final cx = xFor(activeIdx);
      canvas.drawLine(
        Offset(cx, plotRect.top),
        Offset(cx, plotRect.bottom),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..strokeWidth = 1.2,
      );
    }
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
    double fontSize,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: fontSize, fontFamily: 'monospace'),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _TimeSeriesPainter oldDelegate) => true;
}

class _ModeTimelinePainter extends CustomPainter {
  _ModeTimelinePainter({
    required this.snaps,
    required this.iStart,
    required this.iEnd,
    required this.activeIdx,
  });

  final List<BusTelemetrySnapshot> snaps;
  final int iStart;
  final int iEnd;
  final int activeIdx;

  @override
  void paint(Canvas canvas, Size size) {
    final buckets = math.min(size.width.ceil().clamp(1, 360), iEnd - iStart + 1);
    final span = math.max(1, iEnd - iStart);
    for (var b = 0; b < buckets; b++) {
      final a = iStart + ((b * span) / buckets).floor();
      final c = math.min(iEnd, iStart + (((b + 1) * span) / buckets).floor());
      var anySafe = false;
      for (var k = a; k <= c; k++) {
        if (snaps[k].mode == ObswMode.safe) {
          anySafe = true;
          break;
        }
      }
      final x0 = (b / buckets) * size.width;
      final x1 = ((b + 1) / buckets) * size.width;
      canvas.drawRect(
        Rect.fromLTRB(x0, 0, x1, size.height),
        Paint()
          ..color = anySafe
              ? const Color(0xFFEF4444)
              : const Color(0xFF0EA5E9).withValues(alpha: 0.75),
      );
    }
    if (activeIdx >= iStart && activeIdx <= iEnd) {
      final cx = ((activeIdx - iStart) / span) * size.width;
      canvas.drawLine(
        Offset(cx, 0),
        Offset(cx, size.height),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 2.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ModeTimelinePainter oldDelegate) => true;
}
