"""Natural Earth v5.1.1 10m Pakistan boundary downloader, polygon loader,
and candidate/target grid builders.
"""
from __future__ import annotations

from dataclasses import dataclass
import hashlib
import math
from pathlib import Path
import urllib.request
import zipfile

import numpy as np
import shapefile
from shapely.geometry import Point, shape
from shapely.ops import unary_union
from shapely.prepared import prep

from optimizer.config import DATA_DIR, OptimizerConfig


@dataclass(frozen=True)
class TargetGrid:
    """Regular lat/lon grid clipped to the Natural Earth 10m Pakistan polygon."""

    target_ids: list[str]
    lat_deg: np.ndarray
    lon_deg: np.ndarray
    ecef_km: np.ndarray
    up_unit: np.ndarray
    pov_target_count: int
    defacto_target_count: int
    pov_zip_sha256: str
    defacto_zip_sha256: str
    pov_record_name: str
    defacto_record_name: str


@dataclass(frozen=True)
class CandidateSpec:
    candidate_id: str
    altitude_km: float
    inclination_deg: float
    raan_deg: float
    mean_anomaly_deg: float
    eccentricity: float = 0.0
    arg_perigee_deg: float = 0.0


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_natural_earth_dataset(
    *,
    url: str,
    dataset_name: str,
    data_dir: Path = DATA_DIR,
) -> tuple[Path, str]:
    """Downloads and extracts a Natural Earth zip if not already cached locally."""
    data_dir.mkdir(parents=True, exist_ok=True)
    zip_path = data_dir / f"{dataset_name}.zip"
    extract_dir = data_dir / dataset_name

    if not zip_path.exists():
        req = urllib.request.Request(
            url,
            headers={"User-Agent": "ncdtl1-orbit-optimizer/1.0"},
        )
        with urllib.request.urlopen(req, timeout=120) as resp, zip_path.open("wb") as out:
            while True:
                buf = resp.read(65536)
                if not buf:
                    break
                out.write(buf)

    sha256 = _sha256_file(zip_path)

    shp_path = extract_dir / f"{dataset_name}.shp"
    if not shp_path.exists():
        extract_dir.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(zip_path, "r") as zf:
            zf.extractall(extract_dir)
        # Some Natural Earth archives store files at root, others in a subfolder
        if not shp_path.exists():
            found = list(extract_dir.rglob("*.shp"))
            if not found:
                raise FileNotFoundError(f"No .shp found inside {zip_path}")
            shp_path = found[0]

    return shp_path, sha256


def _extract_pakistan_polygon(shp_path: Path) -> tuple[Any, str]:
    reader = shapefile.Reader(str(shp_path), encoding="utf-8")
    fields = [f[0] for f in reader.fields[1:]]

    matches = []
    match_names: list[str] = []
    for sr in reader.shapeRecords():
        rec = dict(zip(fields, sr.record))
        admin = str(rec.get("ADMIN", "") or "")
        name = str(rec.get("NAME", "") or "")
        sov = str(rec.get("SOVEREIGNT", "") or "")
        adm0_a3 = str(rec.get("ADM0_A3", "") or "")
        if (
            adm0_a3.upper() == "PAK"
            or admin.lower() == "pakistan"
            or name.lower() == "pakistan"
            or sov.lower() == "pakistan"
        ):
            matches.append(shape(sr.shape.__geo_interface__))
            match_names.append(f"{admin}/{name} (ADM0_A3={adm0_a3})")

    if not matches:
        raise ValueError(f"Pakistan polygon not found in {shp_path}")
    return unary_union(matches), "; ".join(match_names)


def _geodetic_to_ecef_and_up(
    lat_deg: np.ndarray,
    lon_deg: np.ndarray,
    cfg: OptimizerConfig,
) -> tuple[np.ndarray, np.ndarray]:
    lat = np.radians(lat_deg)
    lon = np.radians(lon_deg)
    sin_lat = np.sin(lat)
    cos_lat = np.cos(lat)
    sin_lon = np.sin(lon)
    cos_lon = np.cos(lon)

    e2 = cfg.wgs84_e2
    n = cfg.wgs84_a_km / np.sqrt(1.0 - e2 * sin_lat * sin_lat)
    x = n * cos_lat * cos_lon
    y = n * cos_lat * sin_lon
    z = n * (1.0 - e2) * sin_lat

    ux = cos_lat * cos_lon
    uy = cos_lat * sin_lon
    uz = sin_lat
    return np.column_stack([x, y, z]), np.column_stack([ux, uy, uz])


def _sample_grid_in_polygon(
    polygon: Any,
    spacing_deg: float,
) -> tuple[np.ndarray, np.ndarray]:
    minx, miny, maxx, maxy = polygon.bounds
    lat_start = math.floor(miny / spacing_deg) * spacing_deg
    lat_end = math.ceil(maxy / spacing_deg) * spacing_deg
    lon_start = math.floor(minx / spacing_deg) * spacing_deg
    lon_end = math.ceil(maxx / spacing_deg) * spacing_deg

    lats = np.arange(lat_start, lat_end + spacing_deg * 0.5, spacing_deg)
    lons = np.arange(lon_start, lon_end + spacing_deg * 0.5, spacing_deg)
    prepared = prep(polygon)

    pts_lat: list[float] = []
    pts_lon: list[float] = []
    for lat in lats:
        for lon in lons:
            p = Point(float(lon), float(lat))
            if prepared.covers(p):
                pts_lat.append(round(float(lat), 6))
                pts_lon.append(round(float(lon), 6))

    return np.array(pts_lat, dtype=np.float64), np.array(pts_lon, dtype=np.float64)


def build_pakistan_target_grid(
    cfg: OptimizerConfig = OptimizerConfig(),
    data_dir: Path = DATA_DIR,
) -> TargetGrid:
    """Downloads/loads Natural Earth v5.1.1 10m Pakistan POV & de facto datasets
    and builds the regular 1.0 deg target grid clipped to the POV polygon.
    """
    pov_shp, pov_sha = ensure_natural_earth_dataset(
        url=cfg.ne_pov_url,
        dataset_name=cfg.ne_pov_dataset,
        data_dir=data_dir,
    )
    defacto_shp, defacto_sha = ensure_natural_earth_dataset(
        url=cfg.ne_defacto_url,
        dataset_name=cfg.ne_defacto_dataset,
        data_dir=data_dir,
    )

    pov_poly, pov_name = _extract_pakistan_polygon(pov_shp)
    defacto_poly, defacto_name = _extract_pakistan_polygon(defacto_shp)

    pov_lat, pov_lon = _sample_grid_in_polygon(pov_poly, cfg.grid_spacing_deg)
    defacto_lat, _ = _sample_grid_in_polygon(defacto_poly, cfg.grid_spacing_deg)

    ecef_km, up_unit = _geodetic_to_ecef_and_up(pov_lat, pov_lon, cfg)
    ids = [f"PK-{i+1:03d}" for i in range(len(pov_lat))]

    return TargetGrid(
        target_ids=ids,
        lat_deg=pov_lat,
        lon_deg=pov_lon,
        ecef_km=ecef_km,
        up_unit=up_unit,
        pov_target_count=len(pov_lat),
        defacto_target_count=len(defacto_lat),
        pov_zip_sha256=pov_sha,
        defacto_zip_sha256=defacto_sha,
        pov_record_name=pov_name,
        defacto_record_name=defacto_name,
    )


def build_coarse_candidate_grid(
    cfg: OptimizerConfig = OptimizerConfig(),
) -> list[CandidateSpec]:
    """Generates the 5 x 3 x 12 x 4 = 720 candidate grid (L02 s06)."""
    candidates: list[CandidateSpec] = []
    idx = 1
    for alt in cfg.altitudes_km:
        for inc in cfg.inclinations_deg:
            for raan in cfg.raans_deg:
                for ma in cfg.mean_anomalies_deg:
                    candidates.append(
                        CandidateSpec(
                            candidate_id=f"CAND-{idx:03d}",
                            altitude_km=alt,
                            inclination_deg=inc,
                            raan_deg=raan,
                            mean_anomaly_deg=ma,
                            eccentricity=cfg.fixed_eccentricity,
                            arg_perigee_deg=cfg.fixed_arg_perigee_deg,
                        )
                    )
                    idx += 1
    return candidates


def build_refinement_neighborhood(
    seeds: list[CandidateSpec],
    cfg: OptimizerConfig = OptimizerConfig(),
) -> list[CandidateSpec]:
    """Builds a unique neighborhood around the top-K coarse candidates."""
    seen: set[tuple[float, float, float, float]] = set()
    refined: list[CandidateSpec] = []
    idx = 1
    for seed in seeds:
        for da in cfg.refine_alt_offsets_km:
            alt = round(seed.altitude_km + da, 4)
            if alt < 400.0 or alt > 750.0:
                continue
            for di in cfg.refine_inc_offsets_deg:
                inc = round(seed.inclination_deg + di, 4)
                if inc <= 0.0 or inc >= 180.0:
                    continue
                for dr in cfg.refine_raan_offsets_deg:
                    raan = round((seed.raan_deg + dr) % 360.0, 4)
                    for dm in cfg.refine_ma_offsets_deg:
                        ma = round((seed.mean_anomaly_deg + dm) % 360.0, 4)
                        key = (alt, inc, raan, ma)
                        if key in seen:
                            continue
                        seen.add(key)
                        refined.append(
                            CandidateSpec(
                                candidate_id=f"REF-{idx:04d}",
                                altitude_km=alt,
                                inclination_deg=inc,
                                raan_deg=raan,
                                mean_anomaly_deg=ma,
                                eccentricity=cfg.fixed_eccentricity,
                                arg_perigee_deg=cfg.fixed_arg_perigee_deg,
                            )
                        )
                        idx += 1
    return refined
