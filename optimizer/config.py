"""Centralized configuration and physical constants for the NCDTL-1 Orbit Optimizer.

All defaults marked ASSUMED are explicitly documented in docs/assumptions.md and
exported into optimizer/results/settings.json.
"""
from __future__ import annotations

from dataclasses import asdict, dataclass
from datetime import datetime, timezone
import math
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class OptimizerConfig:
    # Mission & TLE constants (identical to lib/core/constants/mission_constants.dart)
    satellite_name: str = "NCDTL-1"
    norad_id: int = 99901
    classification: str = "U"
    intl_designator: str = "26001A"
    ephemeris_type: int = 0
    element_set_number: int = 999
    rev_at_epoch: int = 0
    epoch_utc_iso: str = "2026-11-23T00:00:00Z"

    # Physical / WGS84 constants (parity with MissionConstants)
    wgs84_a_km: float = 6378.137
    wgs84_f: float = 1.0 / 298.257223563
    wgs84_mu_km3_s2: float = 398600.4418
    wgs84_omega_rad_s: float = 7.2921150e-5
    iau82_omega_rad_s: float = 7.292115146706979e-5
    seconds_per_day: float = 86400.0
    j2000_jd: float = 2451545.0

    # Ground station: IST-GS-01 (unchanged from Task 01)
    station_id: str = "IST-GS-01"
    station_lat_deg: float = 33.51981
    station_lon_deg: float = 73.17582
    station_alt_km: float = 0.5
    ist_elevation_mask_deg: float = 10.0

    # Baseline orbit (Task 01)
    baseline_alt_km: float = 500.0
    baseline_inc_deg: float = 97.4
    baseline_ecc: float = 0.0
    baseline_raan_deg: float = 0.0
    baseline_argp_deg: float = 0.0
    baseline_ma_deg: float = 0.0

    # Natural Earth v5.1.1 10m Pakistan POV & default de facto comparison
    ne_version: str = "5.1.1"
    ne_scale: str = "10m"
    ne_pov_dataset: str = "ne_10m_admin_0_countries_pak"
    ne_pov_url: str = (
        "https://naciscdn.org/naturalearth/10m/cultural/ne_10m_admin_0_countries_pak.zip"
    )
    ne_defacto_dataset: str = "ne_10m_admin_0_countries"
    ne_defacto_url: str = (
        "https://naciscdn.org/naturalearth/10m/cultural/ne_10m_admin_0_countries.zip"
    )
    grid_spacing_deg: float = 1.0

    # Candidate grid (L02 s06: 5 x 3 x 12 x 4 = 720)
    altitudes_km: tuple[float, ...] = (450.0, 500.0, 550.0, 600.0, 650.0)
    inclinations_deg: tuple[float, ...] = (95.0, 97.4, 99.0)
    raans_deg: tuple[float, ...] = tuple(float(r) for r in range(0, 360, 30))
    mean_anomalies_deg: tuple[float, ...] = (0.0, 90.0, 180.0, 270.0)
    fixed_eccentricity: float = 0.0
    fixed_arg_perigee_deg: float = 0.0

    # Horizons & sampling
    coarse_horizon_days: int = 14
    coarse_step_s: float = 20.0
    refine_top_k: int = 10
    refine_verify_top_k: int = 30
    refine_horizon_days: int = 30
    refine_coarse_step_s: float = 10.0
    refine_bisection_tol_s: float = 1.0
    time_chunk_steps: int = 10080  # ~2.3 days per chunk at 20 s step

    # Refinement neighborhood offsets (grid search, not proof of global optimum)
    refine_alt_offsets_km: tuple[float, ...] = (-20.0, -10.0, 0.0, 10.0, 20.0)
    refine_inc_offsets_deg: tuple[float, ...] = (-0.5, 0.0, 0.5)
    refine_raan_offsets_deg: tuple[float, ...] = (-15.0, -5.0, 0.0, 5.0, 15.0)
    refine_ma_offsets_deg: tuple[float, ...] = (-45.0, -15.0, 0.0, 15.0, 45.0)

    # Imaging gate (ASSUMED defaults)
    max_off_nadir_deg: float = 30.0
    min_sun_elev_deg: float = 10.0

    # IST communication capacity & feasibility thresholds (ASSUMED defaults)
    radio_bitrate_bps: int = 9600
    radio_efficiency: float = 0.60
    min_ist_passes_per_day: float = 2.0
    min_ist_daily_capacity_bytes: float = 216000.0

    @property
    def epoch_utc(self) -> datetime:
        return datetime.fromisoformat(
            self.epoch_utc_iso.replace("Z", "+00:00")
        ).astimezone(timezone.utc)

    @property
    def wgs84_e2(self) -> float:
        return self.wgs84_f * (2.0 - self.wgs84_f)

    def to_metadata_dict(self) -> dict[str, Any]:
        d = asdict(self)
        d["assumptions_note"] = (
            "Grid search only (not proof of global optimum). "
            "ASSUMED defaults: max_off_nadir_deg=30.0, min_sun_elev_deg=10.0, "
            "min_ist_passes_per_day=2.0, min_ist_daily_capacity_bytes=216000.0, "
            "grid_spacing_deg=1.0, EOP=(0,0,0) matching Task 01 baseline."
        )
        return d


PACKAGE_DIR = Path(__file__).resolve().parent
DATA_DIR = PACKAGE_DIR / "data"
RESULTS_DIR = PACKAGE_DIR / "results"


def keplerian_mean_motion_rev_per_day(
    altitude_km: float,
    cfg: OptimizerConfig = OptimizerConfig(),
) -> float:
    a_km = cfg.wgs84_a_km + altitude_km
    period_s = 2.0 * math.pi * math.sqrt((a_km**3) / cfg.wgs84_mu_km3_s2)
    return cfg.seconds_per_day / period_s
