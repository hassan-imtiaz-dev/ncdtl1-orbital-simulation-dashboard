import 'dart:convert';

import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';
import 'package:orbital_simulation_dashboard/core/models/simulation_models.dart';

/// Deterministic CSV and JSON serializers for 1 s orbital states,
/// ground-station passes, and eclipse events with full mission metadata.
abstract final class SimulationExporter {
  static Map<String, dynamic> buildMetadata(SimulationState state) =>
      <String, dynamic>{
        'mission': MissionConstants.satelliteName,
        'spacecraftType': MissionConstants.satelliteType,
        'epochUtc': state.config.elements.epochUtc.toUtc().toIso8601String(),
        'durationSeconds': state.config.durationSeconds,
        'stepSeconds': state.config.stepSeconds,
        'stateCount': state.samples.length,
        'frames': <String, dynamic>{
          'eci': ReferenceFrame.teme.code,
          'ecef': ReferenceFrame.itrs.code,
          'geodetic': 'WGS84',
          'topocentric': ReferenceFrame.enu.code,
        },
        'tle': state.tle.toJson(),
        'elements': state.config.elements.toJson(),
        'station': state.config.station.toJson(),
        'assumptions': <String, dynamic>{
          'eop': state.config.eop.toJson(),
          'gmstModel': 'IAU-1982',
          'solarModel': 'Astronomical Almanac / Meeus low-precision (~0.01 deg)',
          'shadowModel':
              'Cylindrical Earth shadow (R_earth=${MissionConstants.wgs84SemiMajorAxisKm.toStringAsFixed(3)} km)',
          'sgp4GravityModel': state.config.elements.gravityModel.name,
        },
        'computedPeriodMinutes': state.computedPeriodMinutes,
        'periodErrorPercent': state.periodErrorPercent,
      };

  static String statesToCsv(SimulationState state) {
    final buf = StringBuffer()
      ..writeln('# mission=${MissionConstants.satelliteName}')
      ..writeln(
        '# epoch_utc=${state.config.elements.epochUtc.toUtc().toIso8601String()}',
      )
      ..writeln('# eci_frame=${ReferenceFrame.teme.code}')
      ..writeln('# ecef_frame=${ReferenceFrame.itrs.code}')
      ..writeln('# geodetic_datum=WGS84')
      ..writeln('# tle_line1=${state.tle.line1}')
      ..writeln('# tle_line2=${state.tle.line2}')
      ..writeln(
        '# assumptions=ut1_utc:${state.config.eop.ut1UtcSeconds.toStringAsFixed(6)},'
        'xp_arcsec:${state.config.eop.xpArcsec.toStringAsFixed(6)},'
        'yp_arcsec:${state.config.eop.ypArcsec.toStringAsFixed(6)},'
        'solar:Meeus,shadow:cylindrical',
      )
      ..writeln(
        'step,t_s,utc,x_teme_m,y_teme_m,z_teme_m,'
        'vx_teme_mps,vy_teme_mps,vz_teme_mps,'
        'x_itrs_m,y_itrs_m,z_itrs_m,'
        'vx_itrs_mps,vy_itrs_mps,vz_itrs_mps,'
        'lat_deg,lon_deg,alt_m,sunlit',
      );

    for (var i = 0; i < state.samples.length; i++) {
      final s = state.samples[i];
      final sunlit = state.isSunlitAtIndex(i) ? 1 : 0;
      buf
        ..write(s.stepIndex)
        ..write(',')
        ..write(s.tSeconds.toStringAsFixed(3))
        ..write(',')
        ..write(s.epochUtc.toIso8601String())
        ..write(',')
        ..write(s.temePositionM.x.toStringAsFixed(4))
        ..write(',')
        ..write(s.temePositionM.y.toStringAsFixed(4))
        ..write(',')
        ..write(s.temePositionM.z.toStringAsFixed(4))
        ..write(',')
        ..write(s.temeVelocityMps.x.toStringAsFixed(6))
        ..write(',')
        ..write(s.temeVelocityMps.y.toStringAsFixed(6))
        ..write(',')
        ..write(s.temeVelocityMps.z.toStringAsFixed(6))
        ..write(',')
        ..write(s.itrsPositionM.x.toStringAsFixed(4))
        ..write(',')
        ..write(s.itrsPositionM.y.toStringAsFixed(4))
        ..write(',')
        ..write(s.itrsPositionM.z.toStringAsFixed(4))
        ..write(',')
        ..write(s.itrsVelocityMps.x.toStringAsFixed(6))
        ..write(',')
        ..write(s.itrsVelocityMps.y.toStringAsFixed(6))
        ..write(',')
        ..write(s.itrsVelocityMps.z.toStringAsFixed(6))
        ..write(',')
        ..write(s.latitudeDeg.toStringAsFixed(6))
        ..write(',')
        ..write(s.longitudeDeg.toStringAsFixed(6))
        ..write(',')
        ..write(s.altitudeM.toStringAsFixed(3))
        ..write(',')
        ..writeln(sunlit);
    }
    return buf.toString();
  }

  static String statesToJson(SimulationState state) {
    final payload = <String, dynamic>{
      'metadata': buildMetadata(state),
      'states': List<Map<String, dynamic>>.generate(state.samples.length, (i) {
        final s = state.samples[i];
        return <String, dynamic>{
          'step': s.stepIndex,
          't_s': s.tSeconds,
          'utc': s.epochUtc.toIso8601String(),
          'teme_m': <double>[
            s.temePositionM.x,
            s.temePositionM.y,
            s.temePositionM.z,
          ],
          'teme_mps': <double>[
            s.temeVelocityMps.x,
            s.temeVelocityMps.y,
            s.temeVelocityMps.z,
          ],
          'itrs_m': <double>[
            s.itrsPositionM.x,
            s.itrsPositionM.y,
            s.itrsPositionM.z,
          ],
          'itrs_mps': <double>[
            s.itrsVelocityMps.x,
            s.itrsVelocityMps.y,
            s.itrsVelocityMps.z,
          ],
          'geodetic': s.geodetic.toJson(),
          'sunlit': state.isSunlitAtIndex(i),
        };
      }, growable: false),
    };
    return jsonEncode(payload);
  }

  static String passesToCsv(SimulationState state) {
    final buf = StringBuffer()
      ..writeln('# mission=${MissionConstants.satelliteName}')
      ..writeln('# station=${state.config.station.id}')
      ..writeln('# elevation_mask_deg=${state.config.station.elevationMaskDeg.toStringAsFixed(2)}')
      ..writeln('# tle_line1=${state.tle.line1}')
      ..writeln('# tle_line2=${state.tle.line2}')
      ..writeln(
        'pass_number,station_id,aos_utc,tca_utc,los_utc,'
        'aos_offset_s,tca_offset_s,los_offset_s,duration_s,'
        'max_elevation_deg,aos_az_deg,tca_az_deg,los_az_deg,'
        'min_slant_range_m,truncated_start,truncated_end',
      );
    for (final p in state.passes) {
      buf.writeln(
        '${p.passNumber},${p.stationId},${p.aosUtc.toIso8601String()},'
        '${p.tcaUtc.toIso8601String()},${p.losUtc.toIso8601String()},'
        '${p.aosOffsetSeconds.toStringAsFixed(3)},'
        '${p.tcaOffsetSeconds.toStringAsFixed(3)},'
        '${p.losOffsetSeconds.toStringAsFixed(3)},'
        '${p.durationSeconds.toStringAsFixed(3)},'
        '${p.maxElevationDeg.toStringAsFixed(4)},'
        '${p.aosAzimuthDeg.toStringAsFixed(4)},'
        '${p.tcaAzimuthDeg.toStringAsFixed(4)},'
        '${p.losAzimuthDeg.toStringAsFixed(4)},'
        '${p.minSlantRangeM.toStringAsFixed(3)},'
        '${p.truncatedAtStart},${p.truncatedAtEnd}',
      );
    }
    return buf.toString();
  }

  static String passesToJson(SimulationState state) =>
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'metadata': buildMetadata(state),
        'passes': state.passes.map((p) => p.toJson()).toList(),
      });

  static String eclipsesToCsv(SimulationState state) {
    final summary = state.eclipseSummary;
    final buf = StringBuffer()
      ..writeln('# mission=${MissionConstants.satelliteName}')
      ..writeln('# shadow_model=cylindrical')
      ..writeln('# sunlit_fraction=${summary.sunlitFraction.toStringAsFixed(6)}')
      ..writeln('# tle_line1=${state.tle.line1}')
      ..writeln('# tle_line2=${state.tle.line2}')
      ..writeln(
        'event_number,orbit_number,entry_utc,exit_utc,'
        'entry_offset_s,exit_offset_s,duration_s,truncated_start,truncated_end',
      );
    for (final e in summary.events) {
      buf.writeln(
        '${e.eventNumber},${e.orbitNumber},${e.entryUtc.toIso8601String()},'
        '${e.exitUtc.toIso8601String()},'
        '${e.entryOffsetSeconds.toStringAsFixed(3)},'
        '${e.exitOffsetSeconds.toStringAsFixed(3)},'
        '${e.durationSeconds.toStringAsFixed(3)},'
        '${e.truncatedAtStart},${e.truncatedAtEnd}',
      );
    }
    return buf.toString();
  }

  static String eclipsesToJson(SimulationState state) =>
      const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
        'metadata': buildMetadata(state),
        'summary': <String, dynamic>{
          'totalEclipseSeconds': state.eclipseSummary.totalEclipseSeconds,
          'totalSunlitSeconds': state.eclipseSummary.totalSunlitSeconds,
          'sunlitFraction': state.eclipseSummary.sunlitFraction,
          'meanEclipseDurationPerOrbitSeconds':
              state.eclipseSummary.meanEclipseDurationPerOrbitSeconds,
        },
        'events': state.eclipseSummary.events.map((e) => e.toJson()).toList(),
      });
}
