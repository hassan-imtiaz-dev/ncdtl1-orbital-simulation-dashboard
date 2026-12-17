"""CLI runner for the full 720-candidate + top-10 30-day Pakistan orbit optimizer.

Usage:
    python -m optimizer.run_optimizer
"""
from __future__ import annotations

import csv
import json
import math
from pathlib import Path
import time

from optimizer.config import RESULTS_DIR, OptimizerConfig
from optimizer.grid import (
    CandidateSpec,
    TargetGrid,
    build_coarse_candidate_grid,
    build_pakistan_target_grid,
    build_refinement_neighborhood,
)
from optimizer.metrics import CandidateEvaluation, evaluate_candidate, rank_evaluations
from optimizer.propagator import build_time_grid_cache


def _write_target_grid_csv(path: Path, grid: TargetGrid) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["target_id", "lat_deg", "lon_deg", "x_itrs_km", "y_itrs_km", "z_itrs_km"])
        for i, tid in enumerate(grid.target_ids):
            w.writerow(
                [
                    tid,
                    f"{grid.lat_deg[i]:.6f}",
                    f"{grid.lon_deg[i]:.6f}",
                    f"{grid.ecef_km[i, 0]:.6f}",
                    f"{grid.ecef_km[i, 1]:.6f}",
                    f"{grid.ecef_km[i, 2]:.6f}",
                ]
            )


def _write_per_target_gaps_csv(
    path: Path,
    grid: TargetGrid,
    ev: CandidateEvaluation,
) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["target_id", "lat_deg", "lon_deg", "max_gap_s", "max_gap_hr", "opportunities", "observed"])
        for i, tid in enumerate(grid.target_ids):
            gap_s = float(ev.per_target_max_gap_s[i])
            cnt = int(ev.per_target_opportunity_count[i])
            w.writerow(
                [
                    tid,
                    f"{grid.lat_deg[i]:.6f}",
                    f"{grid.lon_deg[i]:.6f}",
                    f"{gap_s:.3f}",
                    f"{gap_s / 3600.0:.4f}",
                    cnt,
                    cnt > 0,
                ]
            )


def _write_ist_contacts_csv(path: Path, ev: CandidateEvaluation) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(
            [
                "pass_number",
                "aos_utc",
                "tca_utc",
                "los_utc",
                "aos_offset_s",
                "tca_offset_s",
                "los_offset_s",
                "duration_s",
                "max_el_deg",
                "min_slant_range_km",
                "capacity_bytes",
                "truncated_start",
                "truncated_end",
            ]
        )
        for p in ev.ist_passes:
            w.writerow(
                [
                    p.pass_number,
                    p.aos_utc,
                    p.tca_utc,
                    p.los_utc,
                    f"{p.aos_s:.3f}",
                    f"{p.tca_s:.3f}",
                    f"{p.los_s:.3f}",
                    f"{p.duration_s:.3f}",
                    f"{p.max_el_deg:.4f}",
                    f"{p.min_slant_range_km:.3f}",
                    f"{p.capacity_bytes:.1f}",
                    int(p.truncated_start),
                    int(p.truncated_end),
                ]
            )


def _write_ranked_csv(
    path: Path,
    ranked: list[CandidateEvaluation],
    baseline_worst_gap_s: float,
) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(
            [
                "rank",
                "candidate_id",
                "altitude_km",
                "inclination_deg",
                "raan_deg",
                "mean_anomaly_deg",
                "worst_gap_s",
                "median_gap_s",
                "p95_gap_s",
                "coverage_pct",
                "improvement_pct",
                "ist_passes_per_day",
                "ist_daily_capacity_bytes",
                "ist_max_contact_gap_s",
                "feasible",
                "rejection_reason",
                "tle_line1",
                "tle_line2",
            ]
        )
        for rank, ev in enumerate(ranked, start=1):
            d = ev.to_summary_dict(baseline_worst_gap_s=baseline_worst_gap_s)
            w.writerow(
                [
                    rank,
                    d["candidate_id"],
                    d["altitude_km"],
                    d["inclination_deg"],
                    d["raan_deg"],
                    d["mean_anomaly_deg"],
                    d["worst_gap_s"],
                    d["median_gap_s"],
                    d["p95_gap_s"],
                    d["coverage_pct"],
                    d["improvement_vs_baseline_pct"],
                    d["ist_passes_per_day"],
                    d["ist_daily_capacity_bytes"],
                    d["ist_max_contact_gap_s"],
                    d["feasible"],
                    d["rejection_reason"],
                    d["tle_line1"],
                    d["tle_line2"],
                ]
            )


def run_optimization(
    cfg: OptimizerConfig = OptimizerConfig(),
    output_dir: Path = RESULTS_DIR,
) -> dict[str, object]:
    t0 = time.perf_counter()
    output_dir.mkdir(parents=True, exist_ok=True)

    print("1/4 Loading Natural Earth v5.1.1 10m Pakistan POV & de facto datasets...")
    grid = build_pakistan_target_grid(cfg)
    _write_target_grid_csv(output_dir / "target_grid.csv", grid)
    print(
        f"    POV targets: {grid.pov_target_count} | De facto targets: {grid.defacto_target_count}"
    )

    print(
        f"2/4 Coarse search: {cfg.coarse_horizon_days} days @ {cfg.coarse_step_s} s across 720 candidates..."
    )
    coarse_cache = build_time_grid_cache(
        horizon_days=cfg.coarse_horizon_days,
        step_s=cfg.coarse_step_s,
        cfg=cfg,
    )
    sin_sun_elev_min = math.sin(math.radians(cfg.min_sun_elev_deg))
    sun_gate_coarse = (coarse_cache.sun_itrs_unit @ grid.up_unit.T) >= sin_sun_elev_min

    coarse_specs = build_coarse_candidate_grid(cfg)
    assert len(coarse_specs) == 720

    coarse_evals = []
    for idx, s in enumerate(coarse_specs, start=1):
        coarse_evals.append(
            evaluate_candidate(
                spec=s,
                grid=grid,
                cache=coarse_cache,
                horizon_days=cfg.coarse_horizon_days,
                cfg=cfg,
                refine_ist_bisection=False,
                sun_gate_precomputed=sun_gate_coarse,
            )
        )
        if idx % 180 == 0:
            print(f"    Coarse progress: {idx}/720 ({time.perf_counter() - t0:.1f} s elapsed)")

    coarse_ranked = rank_evaluations(coarse_evals)

    baseline_spec = CandidateSpec(
        candidate_id="BASELINE-T01",
        altitude_km=cfg.baseline_alt_km,
        inclination_deg=cfg.baseline_inc_deg,
        raan_deg=cfg.baseline_raan_deg,
        mean_anomaly_deg=cfg.baseline_ma_deg,
        eccentricity=cfg.baseline_ecc,
        arg_perigee_deg=cfg.baseline_argp_deg,
    )
    coarse_baseline = evaluate_candidate(
        spec=baseline_spec,
        grid=grid,
        cache=coarse_cache,
        horizon_days=cfg.coarse_horizon_days,
        cfg=cfg,
        refine_ist_bisection=False,
        sun_gate_precomputed=sun_gate_coarse,
    )
    _write_ranked_csv(
        output_dir / "candidates_ranked.csv",
        coarse_ranked,
        coarse_baseline.worst_gap_s,
    )

    top_seeds = [e.spec for e in coarse_ranked[: cfg.refine_top_k]]
    neighborhood = build_refinement_neighborhood(top_seeds, cfg)
    print(
        f"3/4 Fine neighborhood search around top-{cfg.refine_top_k}: "
        f"{len(neighborhood)} unique neighbors (14 d screen -> top-{cfg.refine_verify_top_k} verified at {cfg.refine_horizon_days} d + 1 s bisection)..."
    )
    screen_evals = []
    for idx, s in enumerate(neighborhood, start=1):
        screen_evals.append(
            evaluate_candidate(
                spec=s,
                grid=grid,
                cache=coarse_cache,
                horizon_days=cfg.coarse_horizon_days,
                cfg=cfg,
                refine_ist_bisection=False,
                sun_gate_precomputed=sun_gate_coarse,
            )
        )
        if idx % 500 == 0:
            print(f"    Neighborhood screen: {idx}/{len(neighborhood)} ({time.perf_counter() - t0:.1f} s elapsed)")

    screen_ranked = rank_evaluations(screen_evals)

    # Combine top finalists from neighborhood screening with original top-K seeds (deduplicated)
    verify_specs: list[CandidateSpec] = []
    seen_verify: set[tuple[float, float, float, float]] = set()
    for ev in screen_ranked[: cfg.refine_verify_top_k]:
        key = (ev.spec.altitude_km, ev.spec.inclination_deg, ev.spec.raan_deg, ev.spec.mean_anomaly_deg)
        if key not in seen_verify:
            seen_verify.add(key)
            verify_specs.append(ev.spec)
    for seed in top_seeds:
        key = (seed.altitude_km, seed.inclination_deg, seed.raan_deg, seed.mean_anomaly_deg)
        if key not in seen_verify:
            seen_verify.add(key)
            verify_specs.append(seed)

    print(
        f"    Re-testing {len(verify_specs)} finalists + baseline over {cfg.refine_horizon_days} days @ {cfg.refine_coarse_step_s} s + {cfg.refine_bisection_tol_s} s IST bisection..."
    )
    refine_cache = build_time_grid_cache(
        horizon_days=cfg.refine_horizon_days,
        step_s=cfg.refine_coarse_step_s,
        cfg=cfg,
    )
    sun_gate_refine = (refine_cache.sun_itrs_unit @ grid.up_unit.T) >= sin_sun_elev_min

    refined_baseline = evaluate_candidate(
        spec=baseline_spec,
        grid=grid,
        cache=refine_cache,
        horizon_days=cfg.refine_horizon_days,
        cfg=cfg,
        refine_ist_bisection=True,
        sun_gate_precomputed=sun_gate_refine,
    )
    refined_evals = [
        evaluate_candidate(
            spec=s,
            grid=grid,
            cache=refine_cache,
            horizon_days=cfg.refine_horizon_days,
            cfg=cfg,
            refine_ist_bisection=True,
            sun_gate_precomputed=sun_gate_refine,
        )
        for s in verify_specs
    ]
    refined_ranked = rank_evaluations(refined_evals)
    best = refined_ranked[0]

    print("4/4 Writing baseline.json, best.json, gap tables, IST contacts, and settings.json...")
    _write_ranked_csv(
        output_dir / "refined_ranked.csv",
        refined_ranked,
        refined_baseline.worst_gap_s,
    )
    _write_per_target_gaps_csv(output_dir / "baseline_target_gaps.csv", grid, refined_baseline)
    _write_per_target_gaps_csv(output_dir / "best_target_gaps.csv", grid, best)
    _write_ist_contacts_csv(output_dir / "baseline_ist_contacts.csv", refined_baseline)
    _write_ist_contacts_csv(output_dir / "best_ist_contacts.csv", best)

    elapsed_s = time.perf_counter() - t0
    rejected_coarse = [e for e in coarse_ranked if not e.feasible]

    baseline_dict = refined_baseline.to_summary_dict(
        baseline_worst_gap_s=refined_baseline.worst_gap_s
    )
    baseline_dict["horizon_days"] = cfg.refine_horizon_days
    (output_dir / "baseline.json").write_text(
        json.dumps(baseline_dict, indent=2), encoding="utf-8"
    )

    best_dict = best.to_summary_dict(baseline_worst_gap_s=refined_baseline.worst_gap_s)
    best_dict["horizon_days"] = cfg.refine_horizon_days
    (output_dir / "best.json").write_text(
        json.dumps(best_dict, indent=2), encoding="utf-8"
    )

    settings_dict = cfg.to_metadata_dict()
    settings_dict.update(
        {
            "runtime_seconds": round(elapsed_s, 3),
            "pov_target_count": grid.pov_target_count,
            "defacto_target_count": grid.defacto_target_count,
            "ne_pov_zip_sha256": grid.pov_zip_sha256,
            "ne_defacto_zip_sha256": grid.defacto_zip_sha256,
            "ne_pov_record": grid.pov_record_name,
            "ne_defacto_record": grid.defacto_record_name,
            "coarse_candidates_evaluated": len(coarse_evals),
            "coarse_feasible_count": len(coarse_evals) - len(rejected_coarse),
            "coarse_rejected_count": len(rejected_coarse),
            "neighborhood_screened_count": len(screen_evals),
            "refined_candidates_evaluated": len(refined_evals),
        }
    )
    (output_dir / "settings.json").write_text(
        json.dumps(settings_dict, indent=2), encoding="utf-8"
    )

    print(f"Done in {elapsed_s:.2f} s.")
    return {
        "runtime_s": elapsed_s,
        "grid": grid,
        "coarse_ranked": coarse_ranked,
        "coarse_rejected": rejected_coarse,
        "baseline": refined_baseline,
        "best": best,
    }


def main() -> None:
    run_optimization()


if __name__ == "__main__":
    main()
