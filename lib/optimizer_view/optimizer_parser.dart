import 'dart:convert';

import 'package:orbital_simulation_dashboard/optimizer_view/optimizer_models.dart';

/// Pure-Dart parser for all Python optimizer CSV and JSON output files.
abstract final class OptimizerParser {
  static List<String> _splitCsvLine(String line) {
    final fields = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        fields.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    fields.add(buf.toString().trim());
    return fields;
  }

  static List<Map<String, String>> _parseCsvTable(String csvText) {
    final lines = const LineSplitter()
        .convert(csvText)
        .map((l) => l.trimRight())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) {
      throw const FormatException('CSV must contain a header and at least one row.');
    }
    final headers = _splitCsvLine(lines.first);
    final rows = <Map<String, String>>[];
    for (var i = 1; i < lines.length; i++) {
      final cols = _splitCsvLine(lines[i]);
      if (cols.length != headers.length) {
        throw FormatException(
          'CSV column count mismatch on line ${i + 1}: expected ${headers.length}, got ${cols.length}.',
        );
      }
      final map = <String, String>{};
      for (var j = 0; j < headers.length; j++) {
        map[headers[j]] = cols[j];
      }
      rows.add(map);
    }
    return rows;
  }

  static bool _parseBool(String raw) {
    final v = raw.trim().toLowerCase();
    return v == 'true' || v == '1' || v == 'yes';
  }

  /// Parses `candidates_ranked.csv` or `refined_ranked.csv`.
  static List<OptimizerCandidateRow> parseCandidatesCsv(String csvText) {
    final rows = _parseCsvTable(csvText);
    return rows.map((r) {
      return OptimizerCandidateRow(
        rank: int.parse(r['rank']!),
        candidateId: r['candidate_id']!,
        altitudeKm: double.parse(r['altitude_km']!),
        inclinationDeg: double.parse(r['inclination_deg']!),
        raanDeg: double.parse(r['raan_deg']!),
        meanAnomalyDeg: double.parse(r['mean_anomaly_deg']!),
        worstGapS: double.parse(r['worst_gap_s']!),
        medianGapS: double.parse(r['median_gap_s']!),
        p95GapS: double.parse(r['p95_gap_s']!),
        coveragePct: double.parse(r['coverage_pct']!),
        improvementPct: double.tryParse(r['improvement_pct'] ?? '0') ?? 0.0,
        istPassesPerDay: double.parse(r['ist_passes_per_day']!),
        istDailyCapacityBytes: double.parse(r['ist_daily_capacity_bytes']!),
        istMaxContactGapS:
            double.tryParse(r['ist_max_contact_gap_s'] ?? '0') ?? 0.0,
        feasible: _parseBool(r['feasible']!),
        rejectionReason: r['rejection_reason']!,
        tleLine1: r['tle_line1'] ?? '',
        tleLine2: r['tle_line2'] ?? '',
      );
    }).toList(growable: false);
  }

  /// Parses `baseline.json` or `best.json`.
  static OptimizerSummary parseSummaryJson(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    final unobserved = (m['unobserved_targets'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    return OptimizerSummary(
      candidateId: m['candidate_id'] as String,
      altitudeKm: (m['altitude_km'] as num).toDouble(),
      inclinationDeg: (m['inclination_deg'] as num).toDouble(),
      eccentricity: (m['eccentricity'] as num?)?.toDouble() ?? 0.0,
      raanDeg: (m['raan_deg'] as num).toDouble(),
      argPerigeeDeg: (m['arg_perigee_deg'] as num?)?.toDouble() ?? 0.0,
      meanAnomalyDeg: (m['mean_anomaly_deg'] as num).toDouble(),
      tleLine1: m['tle_line1'] as String? ?? '',
      tleLine2: m['tle_line2'] as String? ?? '',
      worstGapS: (m['worst_gap_s'] as num).toDouble(),
      worstGapHr: (m['worst_gap_hr'] as num).toDouble(),
      medianGapS: (m['median_gap_s'] as num).toDouble(),
      medianGapHr: (m['median_gap_hr'] as num).toDouble(),
      p95GapS: (m['p95_gap_s'] as num).toDouble(),
      p95GapHr: (m['p95_gap_hr'] as num).toDouble(),
      coveragePct: (m['coverage_pct'] as num).toDouble(),
      observedTargets: (m['observed_targets'] as num).toInt(),
      totalTargets: (m['total_targets'] as num).toInt(),
      unobservedTargets: unobserved,
      istPassCount: (m['ist_pass_count'] as num).toInt(),
      istPassesPerDay: (m['ist_passes_per_day'] as num).toDouble(),
      istTotalContactS: (m['ist_total_contact_s'] as num).toDouble(),
      istMeanDurationS: (m['ist_mean_duration_s'] as num).toDouble(),
      istMinSlantRangeKm: (m['ist_min_slant_range_km'] as num).toDouble(),
      istDailyCapacityBytes: (m['ist_daily_capacity_bytes'] as num).toDouble(),
      istMaxContactGapS: (m['ist_max_contact_gap_s'] as num).toDouble(),
      istMaxContactGapHr: (m['ist_max_contact_gap_hr'] as num).toDouble(),
      feasible: m['feasible'] as bool,
      rejectionReason: m['rejection_reason'] as String,
      improvementVsBaselinePct:
          (m['improvement_vs_baseline_pct'] as num?)?.toDouble() ?? 0.0,
      horizonDays: (m['horizon_days'] as num?)?.toInt() ?? 30,
    );
  }

  /// Parses `baseline_target_gaps.csv` or `best_target_gaps.csv`.
  static List<TargetGapPoint> parseTargetGapsCsv(String csvText) {
    final rows = _parseCsvTable(csvText);
    return rows.map((r) {
      return TargetGapPoint(
        targetId: r['target_id']!,
        latDeg: double.parse(r['lat_deg']!),
        lonDeg: double.parse(r['lon_deg']!),
        maxGapS: double.parse(r['max_gap_s']!),
        maxGapHr: double.parse(r['max_gap_hr']!),
        opportunities: int.parse(r['opportunities']!),
        observed: _parseBool(r['observed']!),
      );
    }).toList(growable: false);
  }

  /// Parses `baseline_ist_contacts.csv`, `best_ist_contacts.csv`, or `evaluated_ist_contacts.csv`.
  static List<PythonIstContact> parseIstContactsCsv(String csvText) {
    final rows = _parseCsvTable(csvText);
    return rows.map((r) {
      return PythonIstContact(
        passNumber: int.parse(r['pass_number']!),
        aosUtc: r['aos_utc']!,
        tcaUtc: r['tca_utc']!,
        losUtc: r['los_utc']!,
        aosOffsetS: double.parse(r['aos_offset_s']!),
        tcaOffsetS: double.parse(r['tca_offset_s']!),
        losOffsetS: double.parse(r['los_offset_s']!),
        durationS: double.parse(r['duration_s']!),
        maxElDeg: double.parse(r['max_el_deg']!),
        minSlantRangeKm: double.parse(r['min_slant_range_km']!),
        capacityBytes: double.parse(r['capacity_bytes']!),
        truncatedStart: _parseBool(r['truncated_start']!),
        truncatedEnd: _parseBool(r['truncated_end']!),
      );
    }).toList(growable: false);
  }

  /// Parses `settings.json`.
  static OptimizerSettings parseSettingsJson(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    return OptimizerSettings(
      raw: m,
      epochUtcIso: m['epoch_utc_iso'] as String,
      stationId: m['station_id'] as String,
      stationLatDeg: (m['station_lat_deg'] as num).toDouble(),
      stationLonDeg: (m['station_lon_deg'] as num).toDouble(),
      stationAltKm: (m['station_alt_km'] as num).toDouble(),
      istElevationMaskDeg: (m['ist_elevation_mask_deg'] as num).toDouble(),
      neVersion: m['ne_version'] as String,
      neScale: m['ne_scale'] as String,
      nePovDataset: m['ne_pov_dataset'] as String,
      nePovUrl: m['ne_pov_url'] as String,
      neDefactoDataset: m['ne_defacto_dataset'] as String,
      neDefactoUrl: m['ne_defacto_url'] as String,
      gridSpacingDeg: (m['grid_spacing_deg'] as num).toDouble(),
      coarseHorizonDays: (m['coarse_horizon_days'] as num).toInt(),
      coarseStepS: (m['coarse_step_s'] as num).toDouble(),
      refineTopK: (m['refine_top_k'] as num).toInt(),
      refineHorizonDays: (m['refine_horizon_days'] as num).toInt(),
      refineCoarseStepS: (m['refine_coarse_step_s'] as num).toDouble(),
      refineBisectionTolS: (m['refine_bisection_tol_s'] as num).toDouble(),
      maxOffNadirDeg: (m['max_off_nadir_deg'] as num).toDouble(),
      minSunElevDeg: (m['min_sun_elev_deg'] as num).toDouble(),
      radioBitrateBps: (m['radio_bitrate_bps'] as num).toInt(),
      radioEfficiency: (m['radio_efficiency'] as num).toDouble(),
      minIstPassesPerDay: (m['min_ist_passes_per_day'] as num).toDouble(),
      minIstDailyCapacityBytes:
          (m['min_ist_daily_capacity_bytes'] as num).toDouble(),
      runtimeSeconds: (m['runtime_seconds'] as num).toDouble(),
      povTargetCount: (m['pov_target_count'] as num).toInt(),
      defactoTargetCount: (m['defacto_target_count'] as num).toInt(),
      nePovZipSha256: m['ne_pov_zip_sha256'] as String,
      neDefactoZipSha256: m['ne_defacto_zip_sha256'] as String,
      coarseCandidatesEvaluated:
          (m['coarse_candidates_evaluated'] as num).toInt(),
      coarseFeasibleCount: (m['coarse_feasible_count'] as num).toInt(),
      coarseRejectedCount: (m['coarse_rejected_count'] as num).toInt(),
      neighborhoodScreenedCount:
          (m['neighborhood_screened_count'] as num?)?.toInt() ?? 0,
      refinedCandidatesEvaluated:
          (m['refined_candidates_evaluated'] as num).toInt(),
      assumptionsNote: m['assumptions_note'] as String,
    );
  }

  /// Parses `sensitivity.csv`.
  static List<SensitivityRow> parseSensitivityCsv(String csvText) {
    final rows = _parseCsvTable(csvText);
    return rows.map((r) {
      return SensitivityRow(
        sweepType: r['sweep_type']!,
        candidateId: r['candidate_id']!,
        altitudeKm: double.parse(r['altitude_km']!),
        inclinationDeg: double.parse(r['inclination_deg']!),
        raanDeg: double.parse(r['raan_deg']!),
        meanAnomalyDeg: double.parse(r['mean_anomaly_deg']!),
        maxOffNadirDeg: double.parse(r['max_off_nadir_deg']!),
        minSunElevDeg: double.parse(r['min_sun_elev_deg']!),
        horizonDays: int.parse(r['horizon_days']!),
        worstGapS: double.parse(r['worst_gap_s']!),
        worstGapHr: double.parse(r['worst_gap_hr']!),
        medianGapS: double.parse(r['median_gap_s']!),
        p95GapS: double.parse(r['p95_gap_s']!),
        coveragePct: double.parse(r['coverage_pct']!),
        unobservedCount: int.parse(r['unobserved_count']!),
        istPassesPerDay: double.parse(r['ist_passes_per_day']!),
        istDailyCapacityBytes: double.parse(r['ist_daily_capacity_bytes']!),
        feasible: _parseBool(r['feasible']!),
        rejectionReason: r['rejection_reason']!,
      );
    }).toList(growable: false);
  }

  /// Parses `pakistan_boundary.json`.
  static PakistanBoundary parseBoundaryJson(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    final rawRings = m['rings'] as List<dynamic>;
    final rings = rawRings.map((ring) {
      return (ring as List<dynamic>).map((pt) {
        final pair = pt as List<dynamic>;
        return ((pair[0] as num).toDouble(), (pair[1] as num).toDouble());
      }).toList(growable: false);
    }).toList(growable: false);
    return PakistanBoundary(
      dataset: m['dataset'] as String,
      version: m['version'] as String,
      record: m['record'] as String,
      rings: rings,
    );
  }

  /// Applies one or more user-selected custom CSV/JSON files onto an existing
  /// [OptimizerBundle], routing by filename or content schema.
  static OptimizerBundle applyCustomFiles(
    OptimizerBundle base,
    Map<String, String> filesByName,
  ) {
    var updated = base;
    final loaded = <String>[];

    for (final entry in filesByName.entries) {
      final lower = entry.key.toLowerCase();
      final text = entry.value;

      if (lower.contains('refined') && lower.endsWith('.csv')) {
        updated = updated.copyWith(refinedCandidates: parseCandidatesCsv(text));
        loaded.add(entry.key);
      } else if ((lower.contains('candidates') || lower.contains('ranked')) &&
          lower.endsWith('.csv')) {
        updated = updated.copyWith(coarseCandidates: parseCandidatesCsv(text));
        loaded.add(entry.key);
      } else if (lower.contains('baseline_target_gaps') &&
          lower.endsWith('.csv')) {
        updated =
            updated.copyWith(baselineTargetGaps: parseTargetGapsCsv(text));
        loaded.add(entry.key);
      } else if ((lower.contains('target_gaps') || lower.contains('best_target')) &&
          lower.endsWith('.csv')) {
        updated = updated.copyWith(bestTargetGaps: parseTargetGapsCsv(text));
        loaded.add(entry.key);
      } else if (lower.contains('baseline_ist_contacts') &&
          lower.endsWith('.csv')) {
        updated =
            updated.copyWith(baselineIstContacts: parseIstContactsCsv(text));
        loaded.add(entry.key);
      } else if (lower.contains('ist_contacts') && lower.endsWith('.csv')) {
        updated = updated.copyWith(bestIstContacts: parseIstContactsCsv(text));
        loaded.add(entry.key);
      } else if (lower.contains('baseline') && lower.endsWith('.json')) {
        updated = updated.copyWith(baseline: parseSummaryJson(text));
        loaded.add(entry.key);
      } else if (lower.contains('best') && lower.endsWith('.json')) {
        updated = updated.copyWith(best: parseSummaryJson(text));
        loaded.add(entry.key);
      } else if (lower.contains('settings') && lower.endsWith('.json')) {
        updated = updated.copyWith(settings: parseSettingsJson(text));
        loaded.add(entry.key);
      } else if (lower.contains('sensitivity') && lower.endsWith('.csv')) {
        updated = updated.copyWith(sensitivityRows: parseSensitivityCsv(text));
        loaded.add(entry.key);
      } else if (lower.contains('boundary') && lower.endsWith('.json')) {
        updated = updated.copyWith(boundary: parseBoundaryJson(text));
        loaded.add(entry.key);
      } else if (lower.endsWith('.csv')) {
        // Fallback schema detection by header
        final firstLine = const LineSplitter().convert(text).first.toLowerCase();
        if (firstLine.contains('worst_gap_s') &&
            firstLine.contains('altitude_km')) {
          updated =
              updated.copyWith(coarseCandidates: parseCandidatesCsv(text));
          loaded.add(entry.key);
        } else if (firstLine.contains('max_gap_s') &&
            firstLine.contains('opportunities')) {
          updated = updated.copyWith(bestTargetGaps: parseTargetGapsCsv(text));
          loaded.add(entry.key);
        } else if (firstLine.contains('aos_offset_s')) {
          updated =
              updated.copyWith(bestIstContacts: parseIstContactsCsv(text));
          loaded.add(entry.key);
        } else if (firstLine.contains('sweep_type') &&
            firstLine.contains('max_off_nadir_deg')) {
          updated = updated.copyWith(sensitivityRows: parseSensitivityCsv(text));
          loaded.add(entry.key);
        }
      } else if (lower.endsWith('.json')) {
        final decoded = jsonDecode(text) as Map<String, dynamic>;
        if (decoded.containsKey('worst_gap_s')) {
          updated = updated.copyWith(best: parseSummaryJson(text));
          loaded.add(entry.key);
        } else if (decoded.containsKey('max_off_nadir_deg')) {
          updated = updated.copyWith(settings: parseSettingsJson(text));
          loaded.add(entry.key);
        }
      }
    }

    if (loaded.isEmpty) {
      throw const FormatException(
        'No recognized optimizer CSV/JSON schema found in selected file(s).',
      );
    }

    return updated.copyWith(
      sourceLabel: 'Custom (${loaded.join(', ')})',
      customLoadedFiles: loaded,
    );
  }
}
