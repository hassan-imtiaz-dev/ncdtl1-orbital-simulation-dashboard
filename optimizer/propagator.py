"""SGP4 propagation, IAU-82 GMST, TEME->ITRS, solar ephemeris, and IST contact
geometry matching the Dart Task 01 engine (EOP = 0, WGS72 SGP4, WGS84 Earth).
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
import math

import numpy as np
from sgp4.api import Satrec, WGS72

from optimizer.config import OptimizerConfig
from optimizer.tle import TlePair


@dataclass(frozen=True)
class TimeGridCache:
    """Precomputed time, GMST, and solar ITRS vectors shared across candidates."""

    t_s: np.ndarray
    jd_base: float
    fr_offsets: np.ndarray
    cos_gmst: np.ndarray
    sin_gmst: np.ndarray
    sun_itrs_unit: np.ndarray


@dataclass(frozen=True)
class IstPass:
    pass_number: int
    aos_s: float
    tca_s: float
    los_s: float
    aos_utc: str
    tca_utc: str
    los_utc: str
    duration_s: float
    max_el_deg: float
    min_slant_range_km: float
    capacity_bytes: float
    truncated_start: bool
    truncated_end: bool


def julian_date_from_utc(dt: datetime) -> float:
    t = dt.astimezone(timezone.utc)
    y = t.year
    m = t.month
    d = t.day
    a = (14 - m) // 12
    yy = y + 4800 - a
    mm = m + 12 * a - 3
    jdn = d + ((153 * mm + 2) // 5) + 365 * yy + (yy // 4) - (yy // 100) + (yy // 400) - 32045
    sec = t.hour * 3600.0 + t.minute * 60.0 + t.second + t.microsecond / 1.0e6
    return jdn - 0.5 + sec / 86400.0


def gmst82_rad(jd_array: np.ndarray) -> np.ndarray:
    t_ut1 = (jd_array - 2451545.0) / 36525.0
    gmst_s = (
        67310.54841
        + (876600.0 * 3600.0 + 8640184.812866) * t_ut1
        + 0.093104 * (t_ut1**2)
        - 6.2e-6 * (t_ut1**3)
    )
    sec_mod = np.mod(gmst_s, 86400.0)
    return (sec_mod / 86400.0) * (2.0 * math.pi)


def build_time_grid_cache(
    *,
    horizon_days: int,
    step_s: float,
    cfg: OptimizerConfig = OptimizerConfig(),
) -> TimeGridCache:
    duration_s = horizon_days * cfg.seconds_per_day
    n_steps = int(round(duration_s / step_s)) + 1
    t_s = np.arange(n_steps, dtype=np.float64) * step_s
    jd_epoch = julian_date_from_utc(cfg.epoch_utc)
    fr_offsets = t_s / cfg.seconds_per_day
    jd_all = jd_epoch + fr_offsets

    gmst = gmst82_rad(jd_all)
    cos_g = np.cos(gmst)
    sin_g = np.sin(gmst)

    # Low-precision Meeus / Astronomical Almanac solar unit vector in TEME
    n = jd_all - cfg.j2000_jd
    lm = np.radians((280.460 + 0.9856474 * n) % 360.0)
    g = np.radians((357.528 + 0.9856003 * n) % 360.0)
    lam = lm + np.radians(1.915) * np.sin(g) + np.radians(0.020) * np.sin(2.0 * g)
    eps = np.radians(23.439 - 0.0000004 * n)
    sx_teme = np.cos(lam)
    sy_teme = np.cos(eps) * np.sin(lam)
    sz_teme = np.sin(eps) * np.sin(lam)

    # Rotate TEME -> ITRS (EOP = 0): R3(gmst)
    sx_itrs = cos_g * sx_teme + sin_g * sy_teme
    sy_itrs = -sin_g * sx_teme + cos_g * sy_teme
    sz_itrs = sz_teme
    sun_itrs = np.column_stack([sx_itrs, sy_itrs, sz_itrs])

    return TimeGridCache(
        t_s=t_s,
        jd_base=jd_epoch,
        fr_offsets=fr_offsets,
        cos_gmst=cos_g,
        sin_gmst=sin_g,
        sun_itrs_unit=sun_itrs,
    )


def propagate_teme_to_itrs(
    tle: TlePair,
    cache: TimeGridCache,
) -> np.ndarray:
    """Propagates [tle] on [cache] with SGP4 WGS72 and rotates TEME -> ITRS (km)."""
    sat = Satrec.twoline2rv(tle.line1, tle.line2, WGS72)
    jd = np.full(len(cache.t_s), sat.jdsatepoch, dtype=np.float64)
    fr = sat.jdsatepochF + cache.fr_offsets
    err, r_teme, _ = sat.sgp4_array(jd, fr)
    if err.any():
        bad = int(err[err != 0][0])
        raise RuntimeError(f"SGP4 error code {bad} for {tle.line1}")

    x_itrs = cache.cos_gmst * r_teme[:, 0] + cache.sin_gmst * r_teme[:, 1]
    y_itrs = -cache.sin_gmst * r_teme[:, 0] + cache.cos_gmst * r_teme[:, 1]
    z_itrs = r_teme[:, 2]
    return np.column_stack([x_itrs, y_itrs, z_itrs])


def station_ecef_and_enu_basis(
    cfg: OptimizerConfig = OptimizerConfig(),
) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    la = math.radians(cfg.station_lat_deg)
    lo = math.radians(cfg.station_lon_deg)
    sin_la, cos_la = math.sin(la), math.cos(la)
    sin_lo, cos_lo = math.sin(lo), math.cos(lo)
    e2 = cfg.wgs84_e2
    n0 = cfg.wgs84_a_km / math.sqrt(1.0 - e2 * sin_la * sin_la)

    st = np.array(
        [
            (n0 + cfg.station_alt_km) * cos_la * cos_lo,
            (n0 + cfg.station_alt_km) * cos_la * sin_lo,
            (n0 * (1.0 - e2) + cfg.station_alt_km) * sin_la,
        ],
        dtype=np.float64,
    )
    e_vec = np.array([-sin_lo, cos_lo, 0.0], dtype=np.float64)
    n_vec = np.array([-sin_la * cos_lo, -sin_la * sin_lo, cos_la], dtype=np.float64)
    u_vec = np.array([cos_la * cos_lo, cos_la * sin_lo, sin_la], dtype=np.float64)
    return st, e_vec, n_vec, u_vec


def _station_eval_at_t(
    sat: Satrec,
    t_s: float,
    jd_epoch: float,
    st: np.ndarray,
    u_vec: np.ndarray,
) -> tuple[float, float]:
    """Returns (elevation_deg, slant_range_km) at offset [t_s] seconds."""
    fr = sat.jdsatepochF + t_s / 86400.0
    err, r_teme, _ = sat.sgp4(sat.jdsatepoch, fr)
    if err != 0:
        raise RuntimeError(f"SGP4 error {err} at t_s={t_s}")
    gmst = float(gmst82_rad(np.array([jd_epoch + t_s / 86400.0]))[0])
    cg, sg = math.cos(gmst), math.sin(gmst)
    r_itrs = np.array(
        [
            cg * r_teme[0] + sg * r_teme[1],
            -sg * r_teme[0] + cg * r_teme[1],
            r_teme[2],
        ],
        dtype=np.float64,
    )
    d = r_itrs - st
    rng = float(np.linalg.norm(d))
    up = float(np.dot(d, u_vec))
    el_deg = math.degrees(math.asin(max(-1.0, min(1.0, up / rng)))) if rng > 0 else 0.0
    return el_deg, rng


def _bisect_mask_crossing(
    sat: Satrec,
    t_low: float,
    t_high: float,
    el_low: float,
    mask_deg: float,
    jd_epoch: float,
    st: np.ndarray,
    u_vec: np.ndarray,
    tol_s: float,
) -> float:
    a, b = t_low, t_high
    fa = el_low - mask_deg
    mid = 0.5 * (a + b)
    for _ in range(20):
        mid = 0.5 * (a + b)
        el_m, _ = _station_eval_at_t(sat, mid, jd_epoch, st, u_vec)
        fm = el_m - mask_deg
        if (b - a) <= tol_s or abs(fm) < 1e-6:
            break
        if (fa <= 0 and fm <= 0) or (fa >= 0 and fm >= 0):
            a, fa = mid, fm
        else:
            b = mid
    return mid


def _golden_peak(
    sat: Satrec,
    t_left: float,
    t_right: float,
    jd_epoch: float,
    st: np.ndarray,
    u_vec: np.ndarray,
    tol_s: float,
) -> tuple[float, float, float]:
    inv_phi = 0.6180339887498949
    a, b = t_left, t_right
    c = b - inv_phi * (b - a)
    d = a + inv_phi * (b - a)
    el_c, _ = _station_eval_at_t(sat, c, jd_epoch, st, u_vec)
    el_d, _ = _station_eval_at_t(sat, d, jd_epoch, st, u_vec)
    for _ in range(20):
        if (b - a) <= tol_s:
            break
        if el_c < el_d:
            a, c, el_c = c, d, el_d
            d = a + inv_phi * (b - a)
            el_d, _ = _station_eval_at_t(sat, d, jd_epoch, st, u_vec)
        else:
            b, d, el_d = d, c, el_c
            c = b - inv_phi * (b - a)
            el_c, _ = _station_eval_at_t(sat, c, jd_epoch, st, u_vec)
    t_peak = 0.5 * (a + b)
    el_p, rng_p = _station_eval_at_t(sat, t_peak, jd_epoch, st, u_vec)
    return t_peak, el_p, rng_p


def _iso_utc(epoch_utc: datetime, offset_s: float) -> str:
    dt = epoch_utc + timedelta(seconds=float(offset_s))
    return dt.strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"


def detect_ist_passes(
    *,
    tle: TlePair,
    r_itrs: np.ndarray,
    cache: TimeGridCache,
    cfg: OptimizerConfig = OptimizerConfig(),
    refine_bisection: bool = False,
    bisection_tol_s: float = 0.01,
) -> list[IstPass]:
    """Detects IST-GS-01 passes >= mask_deg with optional sub-second bisection."""
    st, _, _, u_vec = station_ecef_and_enu_basis(cfg)
    d = r_itrs - st
    rng = np.linalg.norm(d, axis=1)
    up = d @ u_vec
    el_deg = np.degrees(np.arcsin(np.clip(up / rng, -1.0, 1.0)))
    mask = cfg.ist_elevation_mask_deg
    vis = el_deg >= mask

    sat = Satrec.twoline2rv(tle.line1, tle.line2, WGS72) if refine_bisection else None
    t_s = cache.t_s
    n = len(t_s)
    passes: list[IstPass] = []
    i = 0
    while i < n:
        if not vis[i]:
            i += 1
            continue
        j = i
        while j + 1 < n and vis[j + 1]:
            j += 1
        trunc_s = i == 0
        trunc_e = j == n - 1

        if trunc_s:
            aos_s = float(t_s[0])
        elif refine_bisection and sat is not None:
            aos_s = _bisect_mask_crossing(
                sat, float(t_s[i - 1]), float(t_s[i]), float(el_deg[i - 1]),
                mask, cache.jd_base, st, u_vec, bisection_tol_s,
            )
        else:
            aos_s = float(
                t_s[i - 1]
                + (mask - el_deg[i - 1]) / (el_deg[i] - el_deg[i - 1]) * (t_s[i] - t_s[i - 1])
            )

        if trunc_e:
            los_s = float(t_s[-1])
        elif refine_bisection and sat is not None:
            los_s = _bisect_mask_crossing(
                sat, float(t_s[j]), float(t_s[j + 1]), float(el_deg[j]),
                mask, cache.jd_base, st, u_vec, bisection_tol_s,
            )
        else:
            los_s = float(
                t_s[j]
                + (el_deg[j] - mask) / (el_deg[j] - el_deg[j + 1]) * (t_s[j + 1] - t_s[j])
            )

        k = i + int(np.argmax(el_deg[i : j + 1]))
        if refine_bisection and sat is not None:
            left = max(aos_s, float(t_s[max(0, k - 1)]))
            right = min(los_s, float(t_s[min(n - 1, k + 1)]))
            tca_s, max_el, min_rng = _golden_peak(
                sat, left, right, cache.jd_base, st, u_vec, bisection_tol_s
            )
        else:
            tca_s = float(t_s[k])
            max_el = float(el_deg[k])
            min_rng = float(rng[k])

        dur_s = max(0.0, los_s - aos_s)
        cap_b = cfg.radio_bitrate_bps * cfg.radio_efficiency * dur_s / 8.0
        passes.append(
            IstPass(
                pass_number=len(passes) + 1,
                aos_s=aos_s,
                tca_s=tca_s,
                los_s=los_s,
                aos_utc=_iso_utc(cfg.epoch_utc, aos_s),
                tca_utc=_iso_utc(cfg.epoch_utc, tca_s),
                los_utc=_iso_utc(cfg.epoch_utc, los_s),
                duration_s=dur_s,
                max_el_deg=max_el,
                min_slant_range_km=min_rng,
                capacity_bytes=cap_b,
                truncated_start=trunc_s,
                truncated_end=trunc_e,
            )
        )
        i = j + 1

    return passes
