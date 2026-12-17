"""Vectorized imaging revisit gap metrics, IST feasibility filtering, and ranking."""
from __future__ import annotations

from dataclasses import dataclass
import math
from typing import Any

import numpy as np

from optimizer.config import OptimizerConfig
from optimizer.grid import CandidateSpec, TargetGrid
from optimizer.propagator import (
    IstPass,
    TimeGridCache,
    detect_ist_passes,
    propagate_teme_to_itrs,
)
from optimizer.tle import TlePair, generate_tle


@dataclass(frozen=True)
class CandidateEvaluation:
    spec: CandidateSpec
    tle: TlePair
    worst_gap_s: float
    median_gap_s: float
    p95_gap_s: float
    coverage_pct: float
    observed_count: int
    unobserved_target_ids: list[str]
    per_target_max_gap_s: np.ndarray
    per_target_opportunity_count: np.ndarray
    ist_passes: list[IstPass]
    ist_pass_count: int
    ist_passes_per_day: float
    ist_total_contact_s: float
    ist_mean_duration_s: float
    ist_min_slant_range_km: float
    ist_daily_capacity_bytes: float
    ist_max_contact_gap_s: float
    feasible: bool
    rejection_reason: str

    def to_summary_dict(self, *, baseline_worst_gap_s: float | None = None) -> dict[str, Any]:
        improvement_pct: float | None = None
        if baseline_worst_gap_s and baseline_worst_gap_s > 0:
            improvement_pct = (
                (baseline_worst_gap_s - self.worst_gap_s) / baseline_worst_gap_s
            ) * 100.0
        return {
            "candidate_id": self.spec.candidate_id,
            "altitude_km": self.spec.altitude_km,
            "inclination_deg": self.spec.inclination_deg,
            "eccentricity": self.spec.eccentricity,
            "raan_deg": self.spec.raan_deg,
            "arg_perigee_deg": self.spec.arg_perigee_deg,
            "mean_anomaly_deg": self.spec.mean_anomaly_deg,
            "tle_line1": self.tle.line1,
            "tle_line2": self.tle.line2,
            "worst_gap_s": round(self.worst_gap_s, 3),
            "worst_gap_hr": round(self.worst_gap_s / 3600.0, 4),
            "median_gap_s": round(self.median_gap_s, 3),
            "median_gap_hr": round(self.median_gap_s / 3600.0, 4),
            "p95_gap_s": round(self.p95_gap_s, 3),
            "p95_gap_hr": round(self.p95_gap_s / 3600.0, 4),
            "coverage_pct": round(self.coverage_pct, 2),
            "observed_targets": self.observed_count,
            "total_targets": len(self.per_target_max_gap_s),
            "unobserved_targets": self.unobserved_target_ids,
            "ist_pass_count": self.ist_pass_count,
            "ist_passes_per_day": round(self.ist_passes_per_day, 3),
            "ist_total_contact_s": round(self.ist_total_contact_s, 2),
            "ist_mean_duration_s": round(self.ist_mean_duration_s, 2),
            "ist_min_slant_range_km": round(self.ist_min_slant_range_km, 3),
            "ist_daily_capacity_bytes": round(self.ist_daily_capacity_bytes, 1),
            "ist_max_contact_gap_s": round(self.ist_max_contact_gap_s, 2),
            "ist_max_contact_gap_hr": round(self.ist_max_contact_gap_s / 3600.0, 4),
            "feasible": self.feasible,
            "rejection_reason": self.rejection_reason,
            "improvement_vs_baseline_pct": (
                None if improvement_pct is None else round(improvement_pct, 3)
            ),
        }


def compute_target_max_gap(
    times_s: np.ndarray,
    observed: np.ndarray,
    horizon_s: float,
) -> tuple[float, int]:
    """Computes the longest gap (seconds) between merged consecutive observation
    opportunities for a single target, including both horizon edges
    `[0, first_start]` and `[last_end, horizon_s]`.

    Returns `(max_gap_s, opportunity_count)`. If `opportunity_count == 0`,
    `max_gap_s == horizon_s`.
    """
    if len(times_s) != len(observed):
        raise ValueError("times_s and observed must have the same length.")
    if len(times_s) == 0:
        return horizon_s, 0

    idx = np.flatnonzero(observed)
    if len(idx) == 0:
        return float(horizon_s), 0

    # Split contiguous index runs into opportunities
    breaks = np.where(np.diff(idx) > 1)[0]
    starts = np.concatenate(([idx[0]], idx[breaks + 1]))
    ends = np.concatenate((idx[breaks], [idx[-1]]))

    opp_starts = times_s[starts]
    opp_ends = times_s[ends]

    max_gap = float(opp_starts[0])
    if len(opp_starts) > 1:
        interior = float(np.max(opp_starts[1:] - opp_ends[:-1]))
        if interior > max_gap:
            max_gap = interior
    end_gap = float(horizon_s - opp_ends[-1])
    if end_gap > max_gap:
        max_gap = end_gap
    return max(0.0, max_gap), int(len(opp_starts))


def compute_contact_max_gap(passes: list[IstPass], horizon_s: float) -> float:
    if not passes:
        return float(horizon_s)
    max_gap = max(0.0, passes[0].aos_s)
    for k in range(1, len(passes)):
        max_gap = max(max_gap, max(0.0, passes[k].aos_s - passes[k - 1].los_s))
    max_gap = max(max_gap, max(0.0, horizon_s - passes[-1].los_s))
    return max_gap


def compute_imaging_eligibility_matrix(
    *,
    r_itrs: np.ndarray,
    grid: TargetGrid,
    cache: TimeGridCache,
    cfg: OptimizerConfig,
    sun_gate_precomputed: np.ndarray | None = None,
) -> np.ndarray:
    """Computes boolean (T, M) imaging eligibility matrix in numpy time chunks.

    Uses an exact conservative spatial/solar pre-filter (sunlit timesteps where
    the satellite unit vector lies within a generous cone around the grid center)
    so non-overlapping orbital passes are skipped with zero approximation error.
    """
    n_times = len(cache.t_s)
    n_targets = len(grid.target_ids)
    obs = np.zeros((n_times, n_targets), dtype=bool)
    if n_times == 0 or n_targets == 0:
        return obs

    cos_off_nadir_min = math.cos(math.radians(cfg.max_off_nadir_deg))
    sin_sun_elev_min = math.sin(math.radians(cfg.min_sun_elev_deg))

    tgt_ecef = grid.ecef_km  # (M, 3)
    tgt_up = grid.up_unit  # (M, 3)
    tgt_norm2 = np.sum(tgt_ecef * tgt_ecef, axis=1)[None, :]  # (1, M)
    tgt_dot_up = np.sum(tgt_ecef * tgt_up, axis=1)[None, :]  # (1, M)

    if sun_gate_precomputed is not None:
        sun_gate_full = sun_gate_precomputed
    else:
        sun_gate_full = (cache.sun_itrs_unit @ tgt_up.T) >= sin_sun_elev_min

    active_mask = np.any(sun_gate_full, axis=1)

    # Exact conservative spatial bounding cone around the target grid center.
    mean_up = np.mean(tgt_up, axis=0)
    mean_norm = float(np.linalg.norm(mean_up))
    if mean_norm > 0.2:
        center_u = mean_up / mean_norm
        grid_radius_rad = float(np.arccos(np.clip(np.min(tgt_up @ center_u), -1.0, 1.0)))
        # Horizon half-angle for altitude up to 1000 km is ~30 deg; add 5 deg margin.
        cone_rad = grid_radius_rad + math.radians(35.0)
        if cone_rad < math.pi:
            cos_cone = math.cos(cone_rad)
            sat_norm = np.linalg.norm(r_itrs, axis=1)
            cos_sat_center = (r_itrs @ center_u) / np.maximum(1.0, sat_norm)
            active_mask = active_mask & (cos_sat_center >= cos_cone)

    active_idx = np.flatnonzero(active_mask)
    if len(active_idx) == 0:
        return obs

    chunk = cfg.time_chunk_steps
    for start in range(0, len(active_idx), chunk):
        end = min(len(active_idx), start + chunk)
        idx_slice = active_idx[start:end]
        r_sat = r_itrs[idx_slice]  # (C, 3)
        sun_gate = sun_gate_full[idx_slice]  # (C, M)

        # Gate 1: Off-nadir angle <= max_off_nadir_deg & target on satellite-facing hemisphere
        r_sat_norm2 = np.sum(r_sat * r_sat, axis=1)[:, None]
        r_sat_norm = np.sqrt(r_sat_norm2)
        sat_dot_tgt = r_sat @ tgt_ecef.T
        d_norm2 = np.maximum(1e-9, r_sat_norm2 + tgt_norm2 - 2.0 * sat_dot_tgt)
        d_dot_nadir = (r_sat_norm2 - sat_dot_tgt) / r_sat_norm
        cos_off = d_dot_nadir / np.sqrt(d_norm2)
        above_tgt_horizon = (r_sat @ tgt_up.T) > tgt_dot_up

        obs[idx_slice] = sun_gate & above_tgt_horizon & (cos_off >= cos_off_nadir_min)

    return obs


def evaluate_candidate(
    *,
    spec: CandidateSpec,
    grid: TargetGrid,
    cache: TimeGridCache,
    horizon_days: int,
    cfg: OptimizerConfig = OptimizerConfig(),
    refine_ist_bisection: bool = False,
    sun_gate_precomputed: np.ndarray | None = None,
) -> CandidateEvaluation:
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

    obs = compute_imaging_eligibility_matrix(
        r_itrs=r_itrs,
        grid=grid,
        cache=cache,
        cfg=cfg,
        sun_gate_precomputed=sun_gate_precomputed,
    )

    n_targets = len(grid.target_ids)
    max_gaps = np.empty(n_targets, dtype=np.float64)
    opp_counts = np.empty(n_targets, dtype=np.int32)
    unobserved: list[str] = []

    for k in range(n_targets):
        g_s, cnt = compute_target_max_gap(cache.t_s, obs[:, k], horizon_s)
        max_gaps[k] = g_s
        opp_counts[k] = cnt
        if cnt == 0:
            unobserved.append(grid.target_ids[k])

    worst_gap = float(np.max(max_gaps))
    median_gap = float(np.median(max_gaps))
    p95_gap = float(np.percentile(max_gaps, 95.0))
    observed_count = n_targets - len(unobserved)
    coverage_pct = (observed_count / n_targets * 100.0) if n_targets > 0 else 0.0

    passes = detect_ist_passes(
        tle=tle,
        r_itrs=r_itrs,
        cache=cache,
        cfg=cfg,
        refine_bisection=refine_ist_bisection,
        bisection_tol_s=cfg.refine_bisection_tol_s,
    )
    pass_count = len(passes)
    passes_per_day = pass_count / horizon_days
    total_contact_s = sum(p.duration_s for p in passes)
    mean_dur_s = (total_contact_s / pass_count) if pass_count > 0 else 0.0
    min_rng_km = min((p.min_slant_range_km for p in passes), default=0.0)
    daily_cap_bytes = sum(p.capacity_bytes for p in passes) / horizon_days
    max_contact_gap_s = compute_contact_max_gap(passes, horizon_s)

    reasons: list[str] = []
    if passes_per_day < cfg.min_ist_passes_per_day:
        reasons.append(
            f"IST passes/day {passes_per_day:.2f} < {cfg.min_ist_passes_per_day:.2f}"
        )
    if daily_cap_bytes < cfg.min_ist_daily_capacity_bytes:
        reasons.append(
            f"IST daily capacity {daily_cap_bytes:.0f} B < {cfg.min_ist_daily_capacity_bytes:.0f} B"
        )
    feasible = len(reasons) == 0

    return CandidateEvaluation(
        spec=spec,
        tle=tle,
        worst_gap_s=worst_gap,
        median_gap_s=median_gap,
        p95_gap_s=p95_gap,
        coverage_pct=coverage_pct,
        observed_count=observed_count,
        unobserved_target_ids=unobserved,
        per_target_max_gap_s=max_gaps,
        per_target_opportunity_count=opp_counts,
        ist_passes=passes,
        ist_pass_count=pass_count,
        ist_passes_per_day=passes_per_day,
        ist_total_contact_s=total_contact_s,
        ist_mean_duration_s=mean_dur_s,
        ist_min_slant_range_km=min_rng_km,
        ist_daily_capacity_bytes=daily_cap_bytes,
        ist_max_contact_gap_s=max_contact_gap_s,
        feasible=feasible,
        rejection_reason="; ".join(reasons) if reasons else "FEASIBLE",
    )


def rank_evaluations(evals: list[CandidateEvaluation]) -> list[CandidateEvaluation]:
    """Ranks feasible candidates before infeasible ones by worst gap asc,
    then P95 asc, median asc, IST daily capacity desc.
    """
    return sorted(
        evals,
        key=lambda e: (
            0 if e.feasible else 1,
            round(e.worst_gap_s, 6),
            round(e.p95_gap_s, 6),
            round(e.median_gap_s, 6),
            -round(e.ist_daily_capacity_bytes, 3),
        ),
    )
