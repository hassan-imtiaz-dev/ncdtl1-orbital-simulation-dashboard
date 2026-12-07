import 'package:orbital_simulation_dashboard/core/constants/mission_constants.dart';
import 'package:orbital_simulation_dashboard/core/models/ground_station.dart';
import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';
import 'package:orbital_simulation_dashboard/core/models/reference_frame.dart';

/// Earth Orientation Parameter (EOP) inputs for TEME <-> ITRS transformations.
///
/// Defaults are zero per mission baseline assumptions; configurable for
/// matching external IERS/Astropy references.
final class EopConfig {
  const EopConfig({
    this.ut1UtcSeconds = MissionConstants.defaultUt1UtcSeconds,
    this.xpArcsec = MissionConstants.defaultPolarMotionXpArcsec,
    this.ypArcsec = MissionConstants.defaultPolarMotionYpArcsec,
  });

  final double ut1UtcSeconds;
  final double xpArcsec;
  final double ypArcsec;

  double get xpRad => xpArcsec * MissionConstants.arcsecToRad;
  double get ypRad => ypArcsec * MissionConstants.arcsecToRad;

  EopConfig copyWith({
    double? ut1UtcSeconds,
    double? xpArcsec,
    double? ypArcsec,
  }) =>
      EopConfig(
        ut1UtcSeconds: ut1UtcSeconds ?? this.ut1UtcSeconds,
        xpArcsec: xpArcsec ?? this.xpArcsec,
        ypArcsec: ypArcsec ?? this.ypArcsec,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ut1UtcSeconds': ut1UtcSeconds,
        'xpArcsec': xpArcsec,
        'ypArcsec': ypArcsec,
      };

  @override
  bool operator ==(Object other) =>
      other is EopConfig &&
      ut1UtcSeconds == other.ut1UtcSeconds &&
      xpArcsec == other.xpArcsec &&
      ypArcsec == other.ypArcsec;

  @override
  int get hashCode => Object.hash(ut1UtcSeconds, xpArcsec, ypArcsec);
}

/// Generated Two-Line Element set with validated modulo-10 checksums.
final class TleData {
  const TleData({
    required this.name,
    required this.line1,
    required this.line2,
  });

  final String name;
  final String line1;
  final String line2;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'line1': line1,
        'line2': line2,
      };

  @override
  bool operator ==(Object other) =>
      other is TleData &&
      name == other.name &&
      line1 == other.line1 &&
      line2 == other.line2;

  @override
  int get hashCode => Object.hash(name, line1, line2);
}

/// Complete orbital state at a single simulation output step.
final class PropagationSample {
  const PropagationSample({
    required this.stepIndex,
    required this.tSeconds,
    required this.epochUtc,
    required this.temePositionM,
    required this.temeVelocityMps,
    required this.itrsPositionM,
    required this.itrsVelocityMps,
    required this.geodetic,
  });

  final int stepIndex;
  final double tSeconds;
  final DateTime epochUtc;
  final FramedVector3 temePositionM;
  final FramedVector3 temeVelocityMps;
  final FramedVector3 itrsPositionM;
  final FramedVector3 itrsVelocityMps;
  final GeodeticPoint geodetic;

  double get inertialSpeedMps => temeVelocityMps.norm;
  double get ecefSpeedMps => itrsVelocityMps.norm;
  double get latitudeDeg => geodetic.latitudeDeg;
  double get longitudeDeg => geodetic.longitudeDeg;
  double get altitudeKm => geodetic.altitudeKm;
  double get altitudeM => geodetic.altitudeM;
}

/// Topocentric tracking telemetry for a ground station at a given instant.
final class StationTrackingSample {
  const StationTrackingSample({
    required this.enuPositionM,
    required this.enuVelocityMps,
    required this.azimuthDeg,
    required this.elevationDeg,
    required this.slantRangeM,
    required this.rangeRateMps,
    required this.isVisible,
  });

  final FramedVector3 enuPositionM;
  final FramedVector3 enuVelocityMps;
  final double azimuthDeg;
  final double elevationDeg;
  final double slantRangeM;
  final double rangeRateMps;
  final bool isVisible;

  double get slantRangeKm => slantRangeM * MissionConstants.kmPerMeter;
  double get rangeRateKmS => rangeRateMps * MissionConstants.kmPerMeter;
}

/// Ground-station pass event over a simulation window.
final class SatellitePass {
  const SatellitePass({
    required this.stationId,
    required this.passNumber,
    required this.aosUtc,
    required this.tcaUtc,
    required this.losUtc,
    required this.aosOffsetSeconds,
    required this.tcaOffsetSeconds,
    required this.losOffsetSeconds,
    required this.durationSeconds,
    required this.maxElevationDeg,
    required this.aosAzimuthDeg,
    required this.tcaAzimuthDeg,
    required this.losAzimuthDeg,
    required this.minSlantRangeM,
    required this.truncatedAtStart,
    required this.truncatedAtEnd,
  });

  final String stationId;
  final int passNumber;
  final DateTime aosUtc;
  final DateTime tcaUtc;
  final DateTime losUtc;
  final double aosOffsetSeconds;
  final double tcaOffsetSeconds;
  final double losOffsetSeconds;
  final double durationSeconds;
  final double maxElevationDeg;
  final double aosAzimuthDeg;
  final double tcaAzimuthDeg;
  final double losAzimuthDeg;
  final double minSlantRangeM;
  final bool truncatedAtStart;
  final bool truncatedAtEnd;

  bool get isTruncated => truncatedAtStart || truncatedAtEnd;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'stationId': stationId,
        'passNumber': passNumber,
        'aosUtc': aosUtc.toUtc().toIso8601String(),
        'tcaUtc': tcaUtc.toUtc().toIso8601String(),
        'losUtc': losUtc.toUtc().toIso8601String(),
        'aosOffsetSeconds': aosOffsetSeconds,
        'tcaOffsetSeconds': tcaOffsetSeconds,
        'losOffsetSeconds': losOffsetSeconds,
        'durationSeconds': durationSeconds,
        'maxElevationDeg': maxElevationDeg,
        'aosAzimuthDeg': aosAzimuthDeg,
        'tcaAzimuthDeg': tcaAzimuthDeg,
        'losAzimuthDeg': losAzimuthDeg,
        'minSlantRangeM': minSlantRangeM,
        'truncatedAtStart': truncatedAtStart,
        'truncatedAtEnd': truncatedAtEnd,
      };
}

/// Cylindrical Earth-shadow eclipse interval.
final class EclipseEvent {
  const EclipseEvent({
    required this.eventNumber,
    required this.entryUtc,
    required this.exitUtc,
    required this.entryOffsetSeconds,
    required this.exitOffsetSeconds,
    required this.durationSeconds,
    required this.orbitNumber,
    required this.truncatedAtStart,
    required this.truncatedAtEnd,
  });

  final int eventNumber;
  final DateTime entryUtc;
  final DateTime exitUtc;
  final double entryOffsetSeconds;
  final double exitOffsetSeconds;
  final double durationSeconds;
  final int orbitNumber;
  final bool truncatedAtStart;
  final bool truncatedAtEnd;

  bool get isTruncated => truncatedAtStart || truncatedAtEnd;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'eventNumber': eventNumber,
        'orbitNumber': orbitNumber,
        'entryUtc': entryUtc.toUtc().toIso8601String(),
        'exitUtc': exitUtc.toUtc().toIso8601String(),
        'entryOffsetSeconds': entryOffsetSeconds,
        'exitOffsetSeconds': exitOffsetSeconds,
        'durationSeconds': durationSeconds,
        'truncatedAtStart': truncatedAtStart,
        'truncatedAtEnd': truncatedAtEnd,
      };
}

/// Summary of eclipse statistics across the simulation window.
final class EclipseSummary {
  const EclipseSummary({
    required this.events,
    required this.totalEclipseSeconds,
    required this.totalSunlitSeconds,
    required this.sunlitFraction,
    required this.meanEclipseDurationPerOrbitSeconds,
  });

  final List<EclipseEvent> events;
  final double totalEclipseSeconds;
  final double totalSunlitSeconds;
  final double sunlitFraction;
  final double meanEclipseDurationPerOrbitSeconds;
}

/// Ground-track repeat cycle analysis result.
final class RepeatCycleAnalysis {
  const RepeatCycleAnalysis({
    required this.revolutionsN,
    required this.daysD,
    required this.nodalPeriodSeconds,
    required this.earthRelativeRotationRadPerSec,
    required this.fundamentalIntervalDeg,
    required this.closureErrorDeg,
    required this.equatorialClosureErrorKm,
    required this.methodDescription,
  });

  final int revolutionsN;
  final int daysD;
  final double nodalPeriodSeconds;
  final double earthRelativeRotationRadPerSec;
  final double fundamentalIntervalDeg;
  final double closureErrorDeg;
  final double equatorialClosureErrorKm;
  final String methodDescription;
}

/// Multi-day revisit statistics for a selected target location.
final class RevisitAnalysis {
  const RevisitAnalysis({
    required this.station,
    required this.windowDays,
    required this.elevationMaskDeg,
    required this.passCount,
    required this.gapCount,
    required this.minGapSeconds,
    required this.meanGapSeconds,
    required this.maxGapSeconds,
    required this.coverageFraction,
    required this.gapsSeconds,
  });

  final GroundStation station;
  final int windowDays;
  final double elevationMaskDeg;
  final int passCount;
  final int gapCount;
  final double? minGapSeconds;
  final double? meanGapSeconds;
  final double? maxGapSeconds;
  final double coverageFraction;
  final List<double> gapsSeconds;
}

/// Shared configuration for an orbital simulation run.
final class SimulationConfig {
  const SimulationConfig({
    required this.elements,
    required this.station,
    this.durationSeconds = MissionConstants.baselineDurationSeconds,
    this.stepSeconds = MissionConstants.baselineStepSeconds,
    this.eop = const EopConfig(),
    this.revisitWindowDays = MissionConstants.defaultRevisitWindowDays,
  });

  factory SimulationConfig.baseline() => SimulationConfig(
        elements: OrbitalElements.baseline(),
        station: GroundStation.istDefault(),
      );

  final OrbitalElements elements;
  final GroundStation station;
  final int durationSeconds;
  final int stepSeconds;
  final EopConfig eop;
  final int revisitWindowDays;

  int get expectedSampleCount => (durationSeconds ~/ stepSeconds) + 1;

  SimulationConfig copyWith({
    OrbitalElements? elements,
    GroundStation? station,
    int? durationSeconds,
    int? stepSeconds,
    EopConfig? eop,
    int? revisitWindowDays,
  }) =>
      SimulationConfig(
        elements: elements ?? this.elements,
        station: station ?? this.station,
        durationSeconds: durationSeconds ?? this.durationSeconds,
        stepSeconds: stepSeconds ?? this.stepSeconds,
        eop: eop ?? this.eop,
        revisitWindowDays: revisitWindowDays ?? this.revisitWindowDays,
      );
}

/// Shared simulation state snapshot consumed by UI panels and future
/// CubeSat digital-twin subsystems (power, thermal, ADCS, payload, comm, OBSW).
final class SimulationState {
  const SimulationState({
    required this.config,
    required this.tle,
    required this.samples,
    required this.passes,
    required this.eclipseSummary,
    required this.sunlitFlags,
    required this.repeatCycle,
    required this.revisitAnalysis,
    required this.computedPeriodSeconds,
    required this.periodErrorPercent,
    required this.computationElapsedMs,
  });

  final SimulationConfig config;
  final TleData tle;
  final List<PropagationSample> samples;
  final List<SatellitePass> passes;
  final EclipseSummary eclipseSummary;
  final List<bool> sunlitFlags;
  final RepeatCycleAnalysis repeatCycle;
  final RevisitAnalysis revisitAnalysis;
  final double computedPeriodSeconds;
  final double periodErrorPercent;
  final double computationElapsedMs;

  double get computedPeriodMinutes =>
      computedPeriodSeconds / MissionConstants.secondsPerMinute;

  PropagationSample sampleAtOffset(double tSeconds) {
    if (samples.isEmpty) {
      throw StateError('SimulationState contains no samples.');
    }
    final clamped =
        tSeconds.clamp(0.0, config.durationSeconds.toDouble()).toDouble();
    final idx = (clamped / config.stepSeconds)
        .round()
        .clamp(0, samples.length - 1);
    return samples[idx];
  }

  bool isSunlitAtIndex(int index) {
    if (index < 0 || index >= sunlitFlags.length) return true;
    return sunlitFlags[index];
  }
}
