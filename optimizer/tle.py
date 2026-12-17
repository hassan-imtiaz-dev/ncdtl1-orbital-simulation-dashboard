"""Synthetic NORAD TLE generator matching lib/orbit/tle/tle_generator.dart."""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
import math

from optimizer.config import OptimizerConfig, keplerian_mean_motion_rev_per_day


@dataclass(frozen=True)
class TlePair:
    name: str
    line1: str
    line2: str
    mean_motion_rev_per_day: float


def compute_tle_checksum(line: str) -> int:
    if len(line) < 68:
        raise ValueError("TLE line must have at least 68 characters.")
    total = 0
    for ch in line[:68]:
        if "0" <= ch <= "9":
            total += ord(ch) - 48
        elif ch == "-":
            total += 1
    return total % 10


def verify_tle_checksum(line: str) -> bool:
    if len(line) < 69 or not line[68].isdigit():
        return False
    return int(line[68]) == compute_tle_checksum(line)


def _wrap360(deg: float) -> float:
    return deg % 360.0


def _format_epoch_day(day_of_year: float) -> str:
    whole = math.floor(day_of_year)
    frac = day_of_year - whole
    frac_str = f"{frac:.8f}"[1:]  # ".xxxxxxxx"
    return f"{whole:03d}{frac_str}"


def _format_signed_decimal_10(value: float) -> str:
    if value == 0.0:
        return " .00000000"
    sign = "-" if value < 0 else " "
    abs_val = min(abs(value), 0.99999999)
    frac = f"{abs_val:.8f}"[1:]
    return f"{sign}{frac}"


def _format_assumed_decimal_8(value: float) -> str:
    if value == 0.0:
        return " 00000+0"
    sign = "-" if value < 0 else " "
    abs_val = abs(value)
    exp_raw = math.floor(math.log10(abs_val)) + 1
    mantissa = round(abs_val / (10.0**exp_raw) * 1.0e5)
    exp = exp_raw
    if mantissa >= 100000:
        mantissa = round(mantissa / 10.0)
        exp += 1
    mantissa = max(0, min(99999, mantissa))
    exp_sign = "-" if exp < 0 else "+"
    exp_digit = min(9, abs(exp))
    return f"{sign}{mantissa:05d}{exp_sign}{exp_digit}"


def generate_tle(
    *,
    altitude_km: float,
    inclination_deg: float,
    raan_deg: float,
    mean_anomaly_deg: float,
    eccentricity: float = 0.0,
    arg_perigee_deg: float = 0.0,
    bstar: float = 0.0,
    ndot_over_2: float = 0.0,
    nddot_over_6: float = 0.0,
    cfg: OptimizerConfig = OptimizerConfig(),
) -> TlePair:
    """Builds a 69-column synthetic TLE identical to Dart TleGenerator.generate."""
    epoch = cfg.epoch_utc.astimezone(timezone.utc)
    two_digit_year = epoch.year % 100
    start_of_year = datetime(epoch.year, 1, 1, tzinfo=timezone.utc)
    day_of_year = 1.0 + (epoch - start_of_year).total_seconds() / cfg.seconds_per_day

    cat_num = f"{max(0, min(99999, cfg.norad_id)):05d}"
    classification = cfg.classification[0] if cfg.classification else "U"
    intl_des = cfg.intl_designator.ljust(8)[:8]
    year_str = f"{two_digit_year:02d}"
    day_str = _format_epoch_day(day_of_year)
    ndot_str = _format_signed_decimal_10(ndot_over_2)
    nddot_str = _format_assumed_decimal_8(nddot_over_6)
    bstar_str = _format_assumed_decimal_8(bstar)
    el_set_str = f"{max(0, min(9999, cfg.element_set_number)):4d}"

    line1_body = (
        f"1 {cat_num}{classification} {intl_des} {year_str}{day_str} "
        f"{ndot_str} {nddot_str} {bstar_str} {cfg.ephemeris_type} {el_set_str}"
    )
    assert len(line1_body) == 68, f"Expected 68 chars, got {len(line1_body)}"
    line1 = f"{line1_body}{compute_tle_checksum(line1_body)}"

    inc_clamped = max(0.0, min(179.9999, _wrap360(inclination_deg)))
    inc_str = f"{inc_clamped:8.4f}"
    raan_str = f"{_wrap360(raan_deg):8.4f}"
    ecc_int = max(0, min(9999999, round(max(0.0, min(0.9999999, eccentricity)) * 1.0e7)))
    ecc_str = f"{ecc_int:07d}"
    argp_str = f"{_wrap360(arg_perigee_deg):8.4f}"
    ma_str = f"{_wrap360(mean_anomaly_deg):8.4f}"
    mean_motion = keplerian_mean_motion_rev_per_day(altitude_km, cfg)
    mm_str = f"{mean_motion:11.8f}"
    rev_str = f"{max(0, min(99999, cfg.rev_at_epoch)):5d}"

    line2_body = (
        f"2 {cat_num} {inc_str} {raan_str} {ecc_str} "
        f"{argp_str} {ma_str} {mm_str}{rev_str}"
    )
    assert len(line2_body) == 68, f"Expected 68 chars, got {len(line2_body)}"
    line2 = f"{line2_body}{compute_tle_checksum(line2_body)}"

    return TlePair(
        name=cfg.satellite_name,
        line1=line1,
        line2=line2,
        mean_motion_rev_per_day=mean_motion,
    )
