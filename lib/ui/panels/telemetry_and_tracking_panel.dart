import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/ui/state/simulation_providers.dart';

/// Spacecraft telemetry (ECI TEME, ECEF ITRS, LLA, sunlit, TLE) and ground
/// station tracking (Az/El/Range/Range-rate/ENU) + custom location selector.
class TelemetryAndTrackingPanel extends ConsumerStatefulWidget {
  const TelemetryAndTrackingPanel({super.key});

  @override
  ConsumerState<TelemetryAndTrackingPanel> createState() =>
      _TelemetryAndTrackingPanelState();
}

class _TelemetryAndTrackingPanelState
    extends ConsumerState<TelemetryAndTrackingPanel> {
  final _nameCtrl = TextEditingController();
  final _latCtrl = TextEditingController();
  final _lonCtrl = TextEditingController();
  final _altCtrl = TextEditingController();
  final _maskCtrl = TextEditingController();
  String? _lastStationKey;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _latCtrl.dispose();
    _lonCtrl.dispose();
    _altCtrl.dispose();
    _maskCtrl.dispose();
    super.dispose();
  }

  void _syncStationInputs(GroundStation st) {
    final key =
        '${st.id}|${st.latitudeDeg}|${st.longitudeDeg}|${st.altitudeM}|${st.elevationMaskDeg}';
    if (_lastStationKey == key) return;
    _lastStationKey = key;
    _nameCtrl.text = st.id;
    _latCtrl.text = st.latitudeDeg.toStringAsFixed(5);
    _lonCtrl.text = st.longitudeDeg.toStringAsFixed(5);
    _altCtrl.text = st.altitudeM.toStringAsFixed(1);
    _maskCtrl.text = st.elevationMaskDeg.toStringAsFixed(1);
  }

  void _applyStation(GroundStation current) {
    final lat = double.tryParse(_latCtrl.text.trim());
    final lon = double.tryParse(_lonCtrl.text.trim());
    final alt = double.tryParse(_altCtrl.text.trim());
    final mask = double.tryParse(_maskCtrl.text.trim());
    if (lat == null ||
        lon == null ||
        alt == null ||
        mask == null ||
        lat < -90 ||
        lat > 90 ||
        lon < -180 ||
        lon > 180 ||
        mask < 0 ||
        mask > 89) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid ground station coordinates/mask.')),
      );
      return;
    }
    final label = _nameCtrl.text.trim().isEmpty ? 'CUSTOM' : _nameCtrl.text.trim();
    ref.read(simulationProvider.notifier).updateStation(
          current.copyWith(
            id: label,
            name: label,
            latitudeDeg: lat,
            longitudeDeg: lon,
            altitudeM: alt,
            elevationMaskDeg: mask,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final sim = ref.watch(simulationProvider).asData?.value;
    final instant = ref.watch(currentInstantProvider);
    final tracking = ref.watch(currentTrackingProvider);

    if (sim == null || instant == null || tracking == null) {
      return const Center(child: CircularProgressIndicator());
    }
    _syncStationInputs(sim.config.station);

    final s = instant.sample;

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _sectionCard(
          title: 'SPACECRAFT TELEMETRY',
          icon: Icons.satellite_alt,
          trailing: _statusPill(
            instant.isSunlit ? 'SUNLIT' : 'ECLIPSE',
            instant.isSunlit
                ? const Color(0xFFF59E0B)
                : const Color(0xFF818CF8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kvRow(
                'Geodetic (WGS84)',
                '${s.latitudeDeg.toStringAsFixed(4)}°, ${s.longitudeDeg.toStringAsFixed(4)}°',
              ),
              _kvRow(
                'Altitude / Speed',
                '${s.altitudeKm.toStringAsFixed(2)} km  •  ${(s.inertialSpeedMps / 1000.0).toStringAsFixed(3)} km/s',
              ),
              const Divider(height: 14, color: Color(0xFF1E293B)),
              _vectorBlock(
                'ECI Position [${s.temePositionM.frame.code}] (km)',
                s.temePositionM.xKm,
                s.temePositionM.yKm,
                s.temePositionM.zKm,
              ),
              const SizedBox(height: 6),
              _vectorBlock(
                'ECI Velocity [${s.temeVelocityMps.frame.code}] (km/s)',
                s.temeVelocityMps.xKm,
                s.temeVelocityMps.yKm,
                s.temeVelocityMps.zKm,
              ),
              const SizedBox(height: 6),
              _vectorBlock(
                'ECEF Position [${s.itrsPositionM.frame.code}] (km)',
                s.itrsPositionM.xKm,
                s.itrsPositionM.yKm,
                s.itrsPositionM.zKm,
              ),
              const SizedBox(height: 6),
              _vectorBlock(
                'ECEF Velocity [${s.itrsVelocityMps.frame.code}] (km/s)',
                s.itrsVelocityMps.xKm,
                s.itrsVelocityMps.yKm,
                s.itrsVelocityMps.zKm,
              ),
              const Divider(height: 14, color: Color(0xFF1E293B)),
              _kvRow(
                'Orbital Period',
                '${sim.computedPeriodMinutes.toStringAsFixed(3)} min (err ${sim.periodErrorPercent.toStringAsFixed(4)}%)',
              ),
              const SizedBox(height: 4),
              SelectableText(
                '${sim.tle.line1}\n${sim.tle.line2}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'STATION TRACKING (${sim.config.station.id})',
          icon: Icons.settings_input_antenna,
          trailing: _statusPill(
            tracking.isVisible ? 'VISIBLE (AOS)' : 'BELOW MASK',
            tracking.isVisible
                ? const Color(0xFF22C55E)
                : const Color(0xFF64748B),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _metricTile(
                      'Azimuth',
                      '${tracking.azimuthDeg.toStringAsFixed(2)}°',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _metricTile(
                      'Elevation',
                      '${tracking.elevationDeg.toStringAsFixed(2)}°',
                      highlight: tracking.isVisible,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _metricTile(
                      'Slant Range',
                      '${tracking.slantRangeKm.toStringAsFixed(2)} km',
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _metricTile(
                      'Range-Rate',
                      '${tracking.rangeRateKmS.toStringAsFixed(3)} km/s',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _vectorBlock(
                'Topocentric [${tracking.enuPositionM.frame.code}] (km)',
                tracking.enuPositionM.xKm,
                tracking.enuPositionM.yKm,
                tracking.enuPositionM.zKm,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          title: 'TARGET LOCATION & MASK',
          icon: Icons.place_outlined,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _compactField(_nameCtrl, 'Site ID'),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _compactField(_maskCtrl, 'Mask (°)'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: _compactField(_latCtrl, 'Lat (°)')),
                  const SizedBox(width: 6),
                  Expanded(child: _compactField(_lonCtrl, 'Lon (°)')),
                  const SizedBox(width: 6),
                  Expanded(child: _compactField(_altCtrl, 'Alt (m)')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => _applyStation(sim.config.station),
                      child: const Text('Update Site'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: () => ref
                        .read(simulationProvider.notifier)
                        .updateStation(GroundStation.istDefault()),
                    child: const Text(MissionConstants.defaultStationId),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _compactField(TextEditingController ctrl, String label) {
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

  Widget _metricTile(String label, String value, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? const Color(0x1A22C55E) : const Color(0xFF0A101D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlight ? const Color(0xFF22C55E) : const Color(0xFF1E293B),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFFF8FAFC),
            ),
          ),
        ],
      ),
    );
  }

  Widget _vectorBlock(String label, double x, double y, double z) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
        ),
        const SizedBox(height: 2),
        Text(
          'X ${x.toStringAsFixed(3)}  Y ${y.toStringAsFixed(3)}  Z ${z.toStringAsFixed(3)}',
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: Color(0xFFE2E8F0),
          ),
        ),
      ],
    );
  }

  Widget _kvRow(String key, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            key,
            style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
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

  Widget _statusPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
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
          Row(
            children: [
              Icon(icon, size: 15, color: const Color(0xFF38BDF8)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: Color(0xFFE2E8F0),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
