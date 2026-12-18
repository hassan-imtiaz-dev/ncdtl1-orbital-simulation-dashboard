import 'package:orbital_simulation_dashboard/core/models/orbital_elements.dart';

/// One row from `candidates_ranked.csv` or `refined_ranked.csv`.
class OptimizerCandidateRow {
  const OptimizerCandidateRow({
    required this.rank,
    required this.candidateId,
    required this.altitudeKm,
    required this.inclinationDeg,
    required this.raanDeg,
    required this.meanAnomalyDeg,
    required this.worstGapS,
    required this.medianGapS,
    required this.p95GapS,
    required this.coveragePct,
    required this.improvementPct,
    required this.istPassesPerDay,
    required this.istDailyCapacityBytes,
    required this.istMaxContactGapS,
    required this.feasible,
    required this.rejectionReason,
    required this.tleLine1,
    required this.tleLine2,
  });

  final int rank;
  final String candidateId;
  final double altitudeKm;
  final double inclinationDeg;
  final double raanDeg;
  final double meanAnomalyDeg;
  final double worstGapS;
  final double medianGapS;
  final double p95GapS;
  final double coveragePct;
  final double improvementPct;
  final double istPassesPerDay;
  final double istDailyCapacityBytes;
  final double istMaxContactGapS;
  final bool feasible;
  final String rejectionReason;
  final String tleLine1;
  final String tleLine2;

  OrbitalElements toOrbitalElements(OrbitalElements template) {
    return template.copyWith(
      altitudeKm: altitudeKm,
      inclinationDeg: inclinationDeg,
      eccentricity: 0.0,
      raanDeg: raanDeg,
      argPerigeeDeg: 0.0,
      meanAnomalyDeg: meanAnomalyDeg,
    );
  }
}

/// Summary metrics loaded from `baseline.json` or `best.json`.
class OptimizerSummary {
  const OptimizerSummary({
    required this.candidateId,
    required this.altitudeKm,
    required this.inclinationDeg,
    required this.eccentricity,
    required this.raanDeg,
    required this.argPerigeeDeg,
    required this.meanAnomalyDeg,
    required this.tleLine1,
    required this.tleLine2,
    required this.worstGapS,
    required this.worstGapHr,
    required this.medianGapS,
    required this.medianGapHr,
    required this.p95GapS,
    required this.p95GapHr,
    required this.coveragePct,
    required this.observedTargets,
    required this.totalTargets,
    required this.unobservedTargets,
    required this.istPassCount,
    required this.istPassesPerDay,
    required this.istTotalContactS,
    required this.istMeanDurationS,
    required this.istMinSlantRangeKm,
    required this.istDailyCapacityBytes,
    required this.istMaxContactGapS,
    required this.istMaxContactGapHr,
    required this.feasible,
    required this.rejectionReason,
    required this.improvementVsBaselinePct,
    required this.horizonDays,
  });

  final String candidateId;
  final double altitudeKm;
  final double inclinationDeg;
  final double eccentricity;
  final double raanDeg;
  final double argPerigeeDeg;
  final double meanAnomalyDeg;
  final String tleLine1;
  final String tleLine2;
  final double worstGapS;
  final double worstGapHr;
  final double medianGapS;
  final double medianGapHr;
  final double p95GapS;
  final double p95GapHr;
  final double coveragePct;
  final int observedTargets;
  final int totalTargets;
  final List<String> unobservedTargets;
  final int istPassCount;
  final double istPassesPerDay;
  final double istTotalContactS;
  final double istMeanDurationS;
  final double istMinSlantRangeKm;
  final double istDailyCapacityBytes;
  final double istMaxContactGapS;
  final double istMaxContactGapHr;
  final bool feasible;
  final String rejectionReason;
  final double improvementVsBaselinePct;
  final int horizonDays;

  OrbitalElements toOrbitalElements(OrbitalElements template) {
    return template.copyWith(
      altitudeKm: altitudeKm,
      inclinationDeg: inclinationDeg,
      eccentricity: eccentricity,
      raanDeg: raanDeg,
      argPerigeeDeg: argPerigeeDeg,
      meanAnomalyDeg: meanAnomalyDeg,
    );
  }
}

/// One target point from `baseline_target_gaps.csv` or `best_target_gaps.csv`.
class TargetGapPoint {
  const TargetGapPoint({
    required this.targetId,
    required this.latDeg,
    required this.lonDeg,
    required this.maxGapS,
    required this.maxGapHr,
    required this.opportunities,
    required this.observed,
  });

  final String targetId;
  final double latDeg;
  final double lonDeg;
  final double maxGapS;
  final double maxGapHr;
  final int opportunities;
  final bool observed;
}

/// One IST contact row from Python (`baseline_ist_contacts.csv` / `best_ist_contacts.csv`).
class PythonIstContact {
  const PythonIstContact({
    required this.passNumber,
    required this.aosUtc,
    required this.tcaUtc,
    required this.losUtc,
    required this.aosOffsetS,
    required this.tcaOffsetS,
    required this.losOffsetS,
    required this.durationS,
    required this.maxElDeg,
    required this.minSlantRangeKm,
    required this.capacityBytes,
    required this.truncatedStart,
    required this.truncatedEnd,
  });

  final int passNumber;
  final String aosUtc;
  final String tcaUtc;
  final String losUtc;
  final double aosOffsetS;
  final double tcaOffsetS;
  final double losOffsetS;
  final double durationS;
  final double maxElDeg;
  final double minSlantRangeKm;
  final double capacityBytes;
  final bool truncatedStart;
  final bool truncatedEnd;
}

/// All documented assumptions & runtime metadata from `settings.json`.
class OptimizerSettings {
  const OptimizerSettings({
    required this.raw,
    required this.epochUtcIso,
    required this.stationId,
    required this.stationLatDeg,
    required this.stationLonDeg,
    required this.stationAltKm,
    required this.istElevationMaskDeg,
    required this.neVersion,
    required this.neScale,
    required this.nePovDataset,
    required this.nePovUrl,
    required this.neDefactoDataset,
    required this.neDefactoUrl,
    required this.gridSpacingDeg,
    required this.coarseHorizonDays,
    required this.coarseStepS,
    required this.refineTopK,
    required this.refineHorizonDays,
    required this.refineCoarseStepS,
    required this.refineBisectionTolS,
    required this.maxOffNadirDeg,
    required this.minSunElevDeg,
    required this.radioBitrateBps,
    required this.radioEfficiency,
    required this.minIstPassesPerDay,
    required this.minIstDailyCapacityBytes,
    required this.runtimeSeconds,
    required this.povTargetCount,
    required this.defactoTargetCount,
    required this.nePovZipSha256,
    required this.neDefactoZipSha256,
    required this.coarseCandidatesEvaluated,
    required this.coarseFeasibleCount,
    required this.coarseRejectedCount,
    required this.neighborhoodScreenedCount,
    required this.refinedCandidatesEvaluated,
    required this.assumptionsNote,
  });

  final Map<String, dynamic> raw;
  final String epochUtcIso;
  final String stationId;
  final double stationLatDeg;
  final double stationLonDeg;
  final double stationAltKm;
  final double istElevationMaskDeg;
  final String neVersion;
  final String neScale;
  final String nePovDataset;
  final String nePovUrl;
  final String neDefactoDataset;
  final String neDefactoUrl;
  final double gridSpacingDeg;
  final int coarseHorizonDays;
  final double coarseStepS;
  final int refineTopK;
  final int refineHorizonDays;
  final double refineCoarseStepS;
  final double refineBisectionTolS;
  final double maxOffNadirDeg;
  final double minSunElevDeg;
  final int radioBitrateBps;
  final double radioEfficiency;
  final double minIstPassesPerDay;
  final double minIstDailyCapacityBytes;
  final double runtimeSeconds;
  final int povTargetCount;
  final int defactoTargetCount;
  final String nePovZipSha256;
  final String neDefactoZipSha256;
  final int coarseCandidatesEvaluated;
  final int coarseFeasibleCount;
  final int coarseRejectedCount;
  final int neighborhoodScreenedCount;
  final int refinedCandidatesEvaluated;
  final String assumptionsNote;
}

/// One row from `sensitivity.csv` (gate or alt/inc robustness sweep).
class SensitivityRow {
  const SensitivityRow({
    required this.sweepType,
    required this.candidateId,
    required this.altitudeKm,
    required this.inclinationDeg,
    required this.raanDeg,
    required this.meanAnomalyDeg,
    required this.maxOffNadirDeg,
    required this.minSunElevDeg,
    required this.horizonDays,
    required this.worstGapS,
    required this.worstGapHr,
    required this.medianGapS,
    required this.p95GapS,
    required this.coveragePct,
    required this.unobservedCount,
    required this.istPassesPerDay,
    required this.istDailyCapacityBytes,
    required this.feasible,
    required this.rejectionReason,
  });

  final String sweepType;
  final String candidateId;
  final double altitudeKm;
  final double inclinationDeg;
  final double raanDeg;
  final double meanAnomalyDeg;
  final double maxOffNadirDeg;
  final double minSunElevDeg;
  final int horizonDays;
  final double worstGapS;
  final double worstGapHr;
  final double medianGapS;
  final double p95GapS;
  final double coveragePct;
  final int unobservedCount;
  final double istPassesPerDay;
  final double istDailyCapacityBytes;
  final bool feasible;
  final String rejectionReason;
}

/// Natural Earth Pakistan POV boundary rings `(lat, lon)`.
class PakistanBoundary {
  const PakistanBoundary({
    required this.dataset,
    required this.version,
    required this.record,
    required this.rings,
  });

  final String dataset;
  final String version;
  final String record;
  final List<List<(double lat, double lon)>> rings;
}

/// Complete loaded optimizer results bundle displayed in the Optimizer tab.
class OptimizerBundle {
  const OptimizerBundle({
    required this.coarseCandidates,
    required this.refinedCandidates,
    required this.baseline,
    required this.best,
    required this.baselineTargetGaps,
    required this.bestTargetGaps,
    required this.baselineIstContacts,
    required this.bestIstContacts,
    required this.settings,
    required this.boundary,
    required this.sensitivityRows,
    required this.sourceLabel,
    this.customLoadedFiles = const <String>[],
  });

  final List<OptimizerCandidateRow> coarseCandidates;
  final List<OptimizerCandidateRow> refinedCandidates;
  final OptimizerSummary baseline;
  final OptimizerSummary best;
  final List<TargetGapPoint> baselineTargetGaps;
  final List<TargetGapPoint> bestTargetGaps;
  final List<PythonIstContact> baselineIstContacts;
  final List<PythonIstContact> bestIstContacts;
  final OptimizerSettings settings;
  final PakistanBoundary boundary;
  final List<SensitivityRow> sensitivityRows;
  final String sourceLabel;
  final List<String> customLoadedFiles;

  OptimizerBundle copyWith({
    List<OptimizerCandidateRow>? coarseCandidates,
    List<OptimizerCandidateRow>? refinedCandidates,
    OptimizerSummary? baseline,
    OptimizerSummary? best,
    List<TargetGapPoint>? baselineTargetGaps,
    List<TargetGapPoint>? bestTargetGaps,
    List<PythonIstContact>? baselineIstContacts,
    List<PythonIstContact>? bestIstContacts,
    OptimizerSettings? settings,
    PakistanBoundary? boundary,
    List<SensitivityRow>? sensitivityRows,
    String? sourceLabel,
    List<String>? customLoadedFiles,
  }) {
    return OptimizerBundle(
      coarseCandidates: coarseCandidates ?? this.coarseCandidates,
      refinedCandidates: refinedCandidates ?? this.refinedCandidates,
      baseline: baseline ?? this.baseline,
      best: best ?? this.best,
      baselineTargetGaps: baselineTargetGaps ?? this.baselineTargetGaps,
      bestTargetGaps: bestTargetGaps ?? this.bestTargetGaps,
      baselineIstContacts: baselineIstContacts ?? this.baselineIstContacts,
      bestIstContacts: bestIstContacts ?? this.bestIstContacts,
      settings: settings ?? this.settings,
      boundary: boundary ?? this.boundary,
      sensitivityRows: sensitivityRows ?? this.sensitivityRows,
      sourceLabel: sourceLabel ?? this.sourceLabel,
      customLoadedFiles: customLoadedFiles ?? this.customLoadedFiles,
    );
  }
}
