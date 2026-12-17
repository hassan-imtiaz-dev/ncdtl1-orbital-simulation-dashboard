"""Unit tests for the NCDTL-1 orbit optimizer package."""

from __future__ import annotations

import numpy as np
import pytest

from optimizer.config import OptimizerConfig
from optimizer.grid import TargetGrid, build_coarse_candidate_grid
from optimizer.metrics import compute_target_max_gap, evaluate_candidate
from optimizer.propagator import build_time_grid_cache
from optimizer.tle import generate_tle, verify_tle_checksum


def test_coarse_grid_size_is_720() -> None:
    cfg = OptimizerConfig()
    candidates = build_coarse_candidate_grid(cfg)
    assert len(candidates) == 720
    keys = {
        (c.altitude_km, c.inclination_deg, c.raan_deg, c.mean_anomaly_deg)
        for c in candidates
    }
    assert len(keys) == 720


def test_synthetic_tle_matches_task01_baseline() -> None:
    cfg = OptimizerConfig()
    tle = generate_tle(
        altitude_km=500.0,
        inclination_deg=97.4,
        raan_deg=0.0,
        mean_anomaly_deg=0.0,
        cfg=cfg,
    )
    assert tle.line1 == (
        "1 99901U 26001A   26327.00000000  .00000000  00000+0  00000+0 0  9995"
    )
    assert tle.line2 == (
        "2 99901  97.4000   0.0000 0000000   0.0000   0.0000 15.21936487    06"
    )
    assert verify_tle_checksum(tle.line1)
    assert verify_tle_checksum(tle.line2)


def test_gap_logic_merges_consecutive_and_finds_max_interior_gap() -> None:
    # 10 s step from t=0 to t=100 s (horizon = 100 s).
    # Observations at [20, 30] -> opp [20, 30]
    # and at [70] -> opp [70, 70]
    # Horizon gaps: start edge [0, 20] = 20 s, interior [30, 70] = 40 s, end edge [70, 100] = 30 s.
    times_s = np.arange(0.0, 101.0, 10.0)
    observed = np.array(
        [False, False, True, True, False, False, False, True, False, False, False],
        dtype=bool,
    )
    max_gap, opp_count = compute_target_max_gap(times_s, observed, horizon_s=100.0)
    assert opp_count == 2
    assert max_gap == pytest.approx(40.0)


def test_gap_logic_horizon_edges_dominate() -> None:
    times_s = np.arange(0.0, 1001.0, 100.0)
    # Single observation at t=100 -> start gap 100 s, end gap 1000 - 100 = 900 s.
    observed = np.zeros_like(times_s, dtype=bool)
    observed[1] = True
    max_gap, opp_count = compute_target_max_gap(times_s, observed, horizon_s=1000.0)
    assert opp_count == 1
    assert max_gap == pytest.approx(900.0)

    # Single observation near the end t=900 -> start edge gap = 900 s.
    observed_late = np.zeros_like(times_s, dtype=bool)
    observed_late[9] = True
    max_gap_late, opp_count_late = compute_target_max_gap(
        times_s, observed_late, horizon_s=1000.0
    )
    assert opp_count_late == 1
    assert max_gap_late == pytest.approx(900.0)


def test_unobserved_target_is_flagged_with_full_horizon_gap() -> None:
    cfg = OptimizerConfig(coarse_horizon_days=1, coarse_step_s=60.0)
    cache = build_time_grid_cache(horizon_days=1, step_s=60.0, cfg=cfg)
    # Synthetic 2-target grid:
    # Target 1 in Pakistan (Islamabad) vs Target 2 at the South Pole where sun elev < 10 deg
    # Wait: Nov 23 is near southern summer solstice, so South Pole is sunlit 24h!
    # Put Target 2 at North Pole (90 N, 0 E) where Nov 23 is polar night (sun elev < 0 deg),
    # guaranteeing 0 sunlit opportunities -> unobserved!
    lat_deg = np.array([33.5, 90.0], dtype=np.float64)
    lon_deg = np.array([73.2, 0.0], dtype=np.float64)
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
    grid = TargetGrid(
        target_ids=["PAK-0001", "NP-0002"],
        lat_deg=lat_deg,
        lon_deg=lon_deg,
        ecef_km=ecef_km,
        up_unit=up_unit,
        pov_target_count=2,
        defacto_target_count=2,
        pov_zip_sha256="test",
        defacto_zip_sha256="test",
        pov_record_name="Pakistan",
        defacto_record_name="Pakistan",
    )
    from optimizer.grid import CandidateSpec

    cand = CandidateSpec(
        candidate_id="TEST-01",
        altitude_km=500.0,
        inclination_deg=97.4,
        raan_deg=0.0,
        mean_anomaly_deg=0.0,
    )
    evaluation = evaluate_candidate(
        spec=cand,
        grid=grid,
        cache=cache,
        horizon_days=1,
        cfg=cfg,
    )
    assert "NP-0002" in evaluation.unobserved_target_ids
    assert evaluation.coverage_pct < 100.0
    assert evaluation.worst_gap_s == pytest.approx(86400.0)
