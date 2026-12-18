"""Sensitivity analysis for the NCDTL-1 Pakistan orbit optimizer.

Sweeps:
1. Imaging gate parameters (`max_off_nadir_deg` in {15, 20, 30, 40, 45} x
   `min_sun_elev_deg` in {0, 10, 20}) for both the best refined candidate and
   the Task 01 baseline over the 30-day horizon.
2. Best-candidate robustness across altitude {600, 650, 670, 700, 750, 800} km
   x inclination {97.4, 98.0, 98.5, 99.0, 100.0} deg (holding optimized RAAN
   and mean anomaly fixed).

Usage:
    python -m optimizer.sensitivity
"""
from __future__ import annotations

import csv
from dataclasses import replace
import json
import math
from pathlib import Path
import time

import numpy as np

from optimizer.config import RESULTS_DIR, OptimizerConfig
from optimizer.grid import CandidateSpec, TargetGrid, build_pakistan_target_grid
from optimizer.metrics import (
    compute_contact_max_gap,
    compute_imaging_eligibility_matrix,
    compute_target_max_gap,
    evaluate_candidate,
)
from optimizer.propagator import (
    TimeGridCache,
    build_time_grid_cache,
    detect_ist_passes,
    propagate_teme_to_itrs,
)
from optimizer.tle import generate_tle

GATE_OFF_NADIR_DEG: tuple[float, ...] = (15.0, 20.0, 30.0, 40.0, 45.0)
GATE_SUN_ELEV_DEG: tuple[float, ...] = (0.0, 10.0, 20.0)
ROBUST_ALTITUDES_KM: tuple[float, ...] = (600.0, 650.0, 670.0, 700.0, 750.0, 800.0)
ROBUST_INCLINATIONS_DEG: tuple[float, ...] = (97.4, 98.0, 98.5, 99.0, 100.0)


def _load_best_spec(results_dir: Path, cfg: OptimizerConfig) -> CandidateSpec:
    best_path = results_dir / "best.json"
    if best_path.exists():
        data = json.loads(best_path.read_text(encoding="utf-8"))
        return CandidateSpec(
            candidate_id=str(data["candidate_id"]),
            altitude_km=float(data["altitude_km"]),
            inclination_deg=float(data["inclination_deg"]),
            raan_deg=float(data["raan_deg"]),
            mean_anomaly_deg=float(data["mean_anomaly_deg"]),
            eccentricity=float(data.get("eccentricity", 0.0)),
            arg_perigee_deg=float(data.get("arg_perigee_deg", 0.0)),
        )
    return CandidateSpec(
        candidate_id="BEST-DEFAULT",
        altitude_km=670.0,
        inclination_deg=98.5,
        raan_deg=75.0,
        mean_anomaly_deg=285.0,
        eccentricity=cfg.fixed_eccentricity,
        arg_perigee_deg=cfg.fixed_arg_perigee_deg,
    )


def _sweep_gates_for_spec(
    *,
    sweep_type: str,
    spec: CandidateSpec,
    grid: TargetGrid,
    cache: TimeGridCache,
    horizon_days: int,
    cfg: OptimizerConfig,
    off_nadir_values: tuple[float, ...],
    sun_elev_values: tuple[float, ...],
) -> list[dict[str, object]]:
    tle = generate_tle(
        altitude_km=spec.altitude_km,
        inclination_deg=spec.inclination_deg,
        raan_deg=spec.raan_deg,
        mean_anomaly_deg=spec.mean_anomaly_deg,
        eccentricity=spec.eccentricity,
        arg_perigee_deg=spec.arg_perigee_deg,
        cfg=cfg,
    )
    r_itrs = propagate_teme_to_itrs(tle, cache)
    horizon_s = float(horizon_days * cfg.seconds_per_day)
    passes = detect_ist_passes(
        tle=tle,
        r_itrs=r_itrs,
        cache=cache,
        cfg=cfg,
        refine_bisection=True,
        bisection_tol_s=cfg.refine_bisection_tol_s,
    )
    passes_per_day = len(passes) / horizon_days
    daily_cap = sum(p.capacity_bytes for p in passes) / horizon_days
    _ = compute_contact_max_gap(passes, horizon_s)

    reasons: list[str] = []
    if passes_per_day < cfg.min_ist_passes_per_day:
        reasons.append(f"passes/day {passes_per_day:.2f} < {cfg.min_ist_passes_per_day:.2f}")
    if daily_cap < cfg.min_ist_daily_capacity_bytes:
        reasons.append(f"capacity {daily_cap:.0f} B/d < {cfg.min_ist_daily_capacity_bytes:.0f} B/d")
    feasible = len(reasons) == 0
    reason_str = "FEASIBLE" if feasible else "; ".join(reasons)

    sun_dot_up = cache.sun_itrs_unit @ grid.up_unit.T
    rows: list[dict[str, object]] = []

    for off_deg in off_nadir_values:
        for sun_deg in sun_elev_values:
            gate_cfg = replace(
                cfg,
                max_off_nadir_deg=float(off_deg),
                min_sun_elev_deg=float(sun_deg),
            )
            sun_gate = sun_dot_up >= math.sin(math.radians(sun_deg))
            obs = compute_imaging_eligibility_matrix(
                r_itrs=r_itrs,
                grid=grid,
                cache=cache,
                cfg=gate_cfg,
                sun_gate_precomputed=sun_gate,
            )
            n_targets = len(grid.target_ids)
            max_gaps = np.empty(n_targets, dtype=np.float64)
            unobserved_count = 0
            for k in range(n_targets):
                g_s, cnt = compute_target_max_gap(cache.t_s, obs[:, k], horizon_s)
                max_gaps[k] = g_s
                if cnt == 0:
                    unobserved_count += 1
            worst_s = float(np.max(max_gaps))
            median_s = float(np.median(max_gaps))
            p95_s = float(np.percentile(max_gaps, 95.0))
            cov_pct = ((n_targets - unobserved_count) / n_targets * 100.0) if n_targets > 0 else 0.0
            rows.append(
                {
                    "sweep_type": sweep_type,
                    "candidate_id": spec.candidate_id,
                    "altitude_km": spec.altitude_km,
                    "inclination_deg": spec.inclination_deg,
                    "raan_deg": spec.raan_deg,
                    "mean_anomaly_deg": spec.mean_anomaly_deg,
                    "max_off_nadir_deg": float(off_deg),
                    "min_sun_elev_deg": float(sun_deg),
                    "horizon_days": horizon_days,
                    "worst_gap_s": round(worst_s, 3),
                    "worst_gap_hr": round(worst_s / 3600.0, 4),
                    "median_gap_s": round(median_s, 3),
                    "p95_gap_s": round(p95_s, 3),
                    "coverage_pct": round(cov_pct, 2),
                    "unobserved_count": unobserved_count,
                    "ist_passes_per_day": round(passes_per_day, 3),
                    "ist_daily_capacity_bytes": round(daily_cap, 1),
                    "feasible": feasible,
                    "rejection_reason": reason_str,
                }
            )
    return rows


def run_sensitivity(
    *,
    cfg: OptimizerConfig = OptimizerConfig(),
    output_csv: Path = RESULTS_DIR / "sensitivity.csv",
    grid: TargetGrid | None = None,
    horizon_days: int | None = None,
    step_s: float | None = None,
    off_nadir_values: tuple[float, ...] = GATE_OFF_NADIR_DEG,
    sun_elev_values: tuple[float, ...] = GATE_SUN_ELEV_DEG,
    robust_altitudes: tuple[float, ...] = ROBUST_ALTITUDES_KM,
    robust_inclinations: tuple[float, ...] = ROBUST_INCLINATIONS_DEG,
    best_spec_override: CandidateSpec | None = None,
) -> list[dict[str, object]]:
    t0 = time.perf_counter()
    h_days = horizon_days if horizon_days is not None else cfg.refine_horizon_days
    dt_s = step_s if step_s is not None else cfg.refine_coarse_step_s
    tgt_grid = grid if grid is not None else build_pakistan_target_grid(cfg)
    cache = build_time_grid_cache(horizon_days=h_days, step_s=dt_s, cfg=cfg)

    best_spec = best_spec_override or _load_best_spec(RESULTS_DIR, cfg)
    baseline_spec = CandidateSpec(
        candidate_id="BASELINE-T01",
        altitude_km=cfg.baseline_alt_km,
        inclination_deg=cfg.baseline_inc_deg,
        raan_deg=cfg.baseline_raan_deg,
        mean_anomaly_deg=cfg.baseline_ma_deg,
        eccentricity=cfg.baseline_ecc,
        arg_perigee_deg=cfg.baseline_argp_deg,
    )

    print(
        f"Running gate sensitivity ({len(off_nadir_values)}x{len(sun_elev_values)} = "
        f"{len(off_nadir_values) * len(sun_elev_values)} per orbit) over {h_days} d @ {dt_s} s..."
    )
    rows: list[dict[str, object]] = []
    rows.extend(
        _sweep_gates_for_spec(
            sweep_type="gate_best",
            spec=best_spec,
            grid=tgt_grid,
            cache=cache,
            horizon_days=h_days,
            cfg=cfg,
            off_nadir_values=off_nadir_values,
            sun_elev_values=sun_elev_values,
        )
    )
    rows.extend(
        _sweep_gates_for_spec(
            sweep_type="gate_baseline",
            spec=baseline_spec,
            grid=tgt_grid,
            cache=cache,
            horizon_days=h_days,
            cfg=cfg,
            off_nadir_values=off_nadir_values,
            sun_elev_values=sun_elev_values,
        )
    )

    print(
        f"Running best-candidate (alt x inc) robustness sweep "
        f"({len(robust_altitudes)}x{len(robust_inclinations)} = "
        f"{len(robust_altitudes) * len(robust_inclinations)} points)..."
    )
    sun_gate_nom = (cache.sun_itrs_unit @ tgt_grid.up_unit.T) >= math.sin(
        math.radians(cfg.min_sun_elev_deg)
    )
    for alt in robust_altitudes:
        for inc in robust_inclinations:
            r_spec = CandidateSpec(
                candidate_id=f"ROB-{int(round(alt))}-{inc:.1f}",
                altitude_km=float(alt),
                inclination_deg=float(inc),
                raan_deg=best_spec.raan_deg,
                mean_anomaly_deg=best_spec.mean_anomaly_deg,
                eccentricity=best_spec.eccentricity,
                arg_perigee_deg=best_spec.arg_perigee_deg,
            )
            ev = evaluate_candidate(
                spec=r_spec,
                grid=tgt_grid,
                cache=cache,
                horizon_days=h_days,
                cfg=cfg,
                refine_ist_bisection=True,
                sun_gate_precomputed=sun_gate_nom,
            )
            rows.append(
                {
                    "sweep_type": "robustness_alt_inc",
                    "candidate_id": r_spec.candidate_id,
                    "altitude_km": r_spec.altitude_km,
                    "inclination_deg": r_spec.inclination_deg,
                    "raan_deg": r_spec.raan_deg,
                    "mean_anomaly_deg": r_spec.mean_anomaly_deg,
                    "max_off_nadir_deg": cfg.max_off_nadir_deg,
                    "min_sun_elev_deg": cfg.min_sun_elev_deg,
                    "horizon_days": h_days,
                    "worst_gap_s": round(ev.worst_gap_s, 3),
                    "worst_gap_hr": round(ev.worst_gap_s / 3600.0, 4),
                    "median_gap_s": round(ev.median_gap_s, 3),
                    "p95_gap_s": round(ev.p95_gap_s, 3),
                    "coverage_pct": round(ev.coverage_pct, 2),
                    "unobserved_count": len(ev.unobserved_target_ids),
                    "ist_passes_per_day": round(ev.ist_passes_per_day, 3),
                    "ist_daily_capacity_bytes": round(ev.ist_daily_capacity_bytes, 1),
                    "feasible": ev.feasible,
                    "rejection_reason": ev.rejection_reason,
                }
            )

    output_csv.parent.mkdir(parents=True, exist_ok=True)
    fieldnames = [
        "sweep_type",
        "candidate_id",
        "altitude_km",
        "inclination_deg",
        "raan_deg",
        "mean_anomaly_deg",
        "max_off_nadir_deg",
        "min_sun_elev_deg",
        "horizon_days",
        "worst_gap_s",
        "worst_gap_hr",
        "median_gap_s",
        "p95_gap_s",
        "coverage_pct",
        "unobserved_count",
        "ist_passes_per_day",
        "ist_daily_capacity_bytes",
        "feasible",
        "rejection_reason",
    ]
    with output_csv.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)

    print(f"Wrote {len(rows)} sensitivity rows to {output_csv} in {time.perf_counter() - t0:.2f} s.")
    return rows


def main() -> None:
    run_sensitivity()


if __name__ == "__main__":
    main()
