"""Pytest checks for optimizer.sensitivity."""

from __future__ import annotations

import csv
from pathlib import Path

import numpy as np

from optimizer.config import OptimizerConfig
from optimizer.grid import TargetGrid
from optimizer.sensitivity import (
    GATE_OFF_NADIR_DEG,
    GATE_SUN_ELEV_DEG,
    ROBUST_ALTITUDES_KM,
    ROBUST_INCLINATIONS_DEG,
    run_sensitivity,
)


def _mini_pakistan_grid() -> TargetGrid:
    # Small deterministic 3-point grid inside Pakistan (South, Center, North)
    lat_deg = np.array([25.5, 30.0, 34.5], dtype=np.float64)
    lon_deg = np.array([67.0, 70.0, 73.2], dtype=np.float64)
    lat_r = np.deg2rad(lat_deg)
    lon_r = np.deg2rad(lon_deg)
    up_unit = np.column_stack(
        [
            np.cos(lat_r) * np.cos(lon_r),
            np.cos(lat_r) * np.sin(lon_r),
            np.sin(lat_r),
        ]
    )
    ecef_km = up_unit * 6378.137
    return TargetGrid(
        target_ids=["PK-S", "PK-C", "PK-N"],
        lat_deg=lat_deg,
        lon_deg=lon_deg,
        ecef_km=ecef_km,
        up_unit=up_unit,
        pov_target_count=3,
        defacto_target_count=3,
        pov_zip_sha256="test",
        defacto_zip_sha256="test",
        pov_record_name="Pakistan",
        defacto_record_name="Pakistan",
    )


def test_sensitivity_sweep_sizes_monotonicity_and_csv(tmp_path: Path) -> None:
    cfg = OptimizerConfig()
    out_csv = tmp_path / "sensitivity.csv"
    rows = run_sensitivity(
        cfg=cfg,
        output_csv=out_csv,
        grid=_mini_pakistan_grid(),
        horizon_days=5,
        step_s=60.0,
    )

    gate_best = [r for r in rows if r["sweep_type"] == "gate_best"]
    gate_base = [r for r in rows if r["sweep_type"] == "gate_baseline"]
    robust = [r for r in rows if r["sweep_type"] == "robustness_alt_inc"]

    assert len(gate_best) == len(GATE_OFF_NADIR_DEG) * len(GATE_SUN_ELEV_DEG) == 15
    assert len(gate_base) == len(GATE_OFF_NADIR_DEG) * len(GATE_SUN_ELEV_DEG) == 15
    assert len(robust) == len(ROBUST_ALTITUDES_KM) * len(ROBUST_INCLINATIONS_DEG) == 30
    assert len(rows) == 60
    assert out_csv.exists()

    # Verify CSV parses cleanly with exact row count
    with out_csv.open("r", newline="", encoding="utf-8") as f:
        parsed = list(csv.DictReader(f))
    assert len(parsed) == 60

    # Monotonicity check at sun_elev=10 deg: wider off-nadir cannot worsen gap
    by_off = {
        float(r["max_off_nadir_deg"]): float(r["worst_gap_s"])
        for r in gate_best
        if float(r["min_sun_elev_deg"]) == 10.0
    }
    assert by_off[45.0] <= by_off[30.0] <= by_off[15.0]
