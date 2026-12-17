"""Evaluate a single orbital candidate and write its IST AOS/LOS contact CSV.

Usage:
    python -m optimizer.evaluate_candidate --alt 500 --inc 97.4 --raan 0 --ma 0
"""
from __future__ import annotations

import argparse
import csv
from pathlib import Path

from optimizer.config import RESULTS_DIR, OptimizerConfig
from optimizer.grid import CandidateSpec, build_pakistan_target_grid
from optimizer.metrics import evaluate_candidate
from optimizer.propagator import build_time_grid_cache


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Evaluate an NCDTL-1 candidate orbit over Pakistan & IST-GS-01."
    )
    parser.add_argument("--alt", type=float, required=True, help="Altitude (km)")
    parser.add_argument("--inc", type=float, required=True, help="Inclination (deg)")
    parser.add_argument("--raan", type=float, required=True, help="RAAN (deg)")
    parser.add_argument("--ma", type=float, required=True, help="Mean anomaly (deg)")
    parser.add_argument("--days", type=int, default=1, help="Evaluation horizon in days (default 1)")
    parser.add_argument("--step", type=float, default=1.0, help="Propagation step in seconds (default 1.0)")
    parser.add_argument(
        "--out",
        type=Path,
        default=RESULTS_DIR / "evaluated_ist_contacts.csv",
        help="Output CSV path for AOS/LOS contact table",
    )
    args = parser.parse_args()

    cfg = OptimizerConfig()
    grid = build_pakistan_target_grid(cfg)
    cache = build_time_grid_cache(horizon_days=args.days, step_s=args.step, cfg=cfg)
    spec = CandidateSpec(
        candidate_id="CLI-EVAL",
        altitude_km=args.alt,
        inclination_deg=args.inc,
        raan_deg=args.raan,
        mean_anomaly_deg=args.ma,
    )
    ev = evaluate_candidate(
        spec=spec,
        grid=grid,
        cache=cache,
        horizon_days=args.days,
        cfg=cfg,
        refine_ist_bisection=True,
    )

    args.out.parent.mkdir(parents=True, exist_ok=True)
    with args.out.open("w", newline="", encoding="utf-8") as f:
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

    print(f"TLE L1: {ev.tle.line1}")
    print(f"TLE L2: {ev.tle.line2}")
    print(f"Horizon: {args.days} day(s) @ {args.step} s | Targets: {grid.pov_target_count}")
    print(f"Worst Gap:    {ev.worst_gap_s:.3f} s ({ev.worst_gap_s / 3600.0:.4f} hr)")
    print(f"Median Gap:   {ev.median_gap_s:.3f} s ({ev.median_gap_s / 3600.0:.4f} hr)")
    print(f"P95 Gap:      {ev.p95_gap_s:.3f} s ({ev.p95_gap_s / 3600.0:.4f} hr)")
    print(f"Coverage:     {ev.coverage_pct:.2f}% ({ev.observed_count}/{len(grid.target_ids)})")
    print(
        f"IST Passes:   {ev.ist_pass_count} ({ev.ist_passes_per_day:.2f}/day) | "
        f"Total Dur: {ev.ist_total_contact_s:.1f} s | Daily Cap: {ev.ist_daily_capacity_bytes:.1f} B"
    )
    print(f"Feasible:     {ev.feasible} ({ev.rejection_reason})")
    print(f"AOS/LOS CSV:  {args.out}")


if __name__ == "__main__":
    main()
