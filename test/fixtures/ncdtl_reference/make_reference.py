"""
NCDTL-1 independent Python reference generator (Task 01).

Uses the python `sgp4` package (Vallado SGP4, WGS-72, as TLEs require) and Astropy.
Produces:
  reference_eop0.csv        TEME state + ITRS/LLA/AzEl for IST with UT1-UTC = 0, xp = yp = 0
                            (the dashboard default assumption)
  reference_astropy_eop.csv ITRS + AzEl for IST using Astropy's own UT1-UTC / polar motion
  passes_eop0.csv, eclipse_events.csv, eop_used.json

Run:  pip install sgp4 astropy numpy
      python make_reference.py
"""
import json, math, warnings
import numpy as np
from datetime import datetime, timedelta, timezone
from sgp4.api import Satrec, WGS72
warnings.filterwarnings("ignore")

# ------------------------------------------------------------------ inputs
TLE1 = "1 99901U 26001A   26327.00000000  .00000000  00000+0  00000+0 0  9995"
TLE2 = "2 99901  97.4000   0.0000 0000000   0.0000   0.0000 15.21936487    06"
GS_LAT, GS_LON, GS_H_KM, MASK_DEG = 33.51981, 73.17582, 0.5, 10.0     # IST-GS-01
N_STATES, STEP_S = 86401, 1.0
EPOCH_UTC = datetime(2026, 11, 23, 0, 0, 0, tzinfo=timezone.utc)      # TLE epoch 26327.0

RE, F = 6378.137, 1 / 298.257223563                                   # WGS-84
E2 = F * (2 - F)
W_E = 7.2921150e-5                                                    # rad/s (Vallado)

sat = Satrec.twoline2rv(TLE1, TLE2, WGS72)
t_s = np.arange(N_STATES) * STEP_S
jd = np.full(N_STATES, sat.jdsatepoch)
fr = sat.jdsatepochF + t_s / 86400.0
err, r_teme, v_teme = sat.sgp4_array(jd, fr)
assert not err.any(), "SGP4 error"

def gmst82(jd_ut1):
    T = (jd_ut1 - 2451545.0) / 36525.0
    s = 67310.54841 + (876600 * 3600 + 8640184.812866) * T + 0.093104 * T**2 - 6.2e-6 * T**3
    return np.radians((s / 240.0) % 360.0)

def rot_z(th, a):                      # TEME -> PEF about z by +th (vectorised)
    c, s = np.cos(th), np.sin(th)
    return np.stack([c * a[:, 0] + s * a[:, 1], -s * a[:, 0] + c * a[:, 1], a[:, 2]], 1)

def lla(ecef):
    x, y, z = ecef.T
    lon = np.arctan2(y, x); p = np.hypot(x, y); lat = np.arctan2(z, p * (1 - E2))
    for _ in range(8):
        n = RE / np.sqrt(1 - E2 * np.sin(lat) ** 2)
        h = p / np.cos(lat) - n
        lat = np.arctan2(z, p * (1 - E2 * n / (n + h)))
    n = RE / np.sqrt(1 - E2 * np.sin(lat) ** 2)
    return np.degrees(lat), np.degrees(lon), p / np.cos(lat) - n

la, lo = math.radians(GS_LAT), math.radians(GS_LON)
n0 = RE / math.sqrt(1 - E2 * math.sin(la) ** 2)
ST = np.array([(n0 + GS_H_KM) * math.cos(la) * math.cos(lo),
               (n0 + GS_H_KM) * math.cos(la) * math.sin(lo),
               (n0 * (1 - E2) + GS_H_KM) * math.sin(la)])
E_ = np.array([-math.sin(lo), math.cos(lo), 0])
N_ = np.array([-math.sin(la) * math.cos(lo), -math.sin(la) * math.sin(lo), math.cos(la)])
U_ = np.array([math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)])

def azel(ecef):
    d = ecef - ST
    e, n, u = d @ E_, d @ N_, d @ U_
    rng = np.linalg.norm(d, axis=1)
    return np.degrees(np.arctan2(e, n)) % 360, np.degrees(np.arcsin(u / rng)), rng

# ------------------------------------------------ variant A: EOP = 0 (app default)
th = gmst82(jd + fr)
ecef0 = rot_z(th, r_teme)
v_pef = rot_z(th, v_teme)
v_ecef0 = v_pef - np.stack([-W_E * ecef0[:, 1], W_E * ecef0[:, 0], np.zeros(N_STATES)], 1)
lat0, lon0, alt0 = lla(ecef0)
az0, el0, rng0 = azel(ecef0)
d0 = ecef0 - ST
rr0 = np.einsum("ij,ij->i", d0, v_ecef0) / rng0

# ------------------------------------------------ variant B: Astropy with its EOP
import astropy.units as u
from astropy.time import Time
from astropy.utils import iers
iers.conf.auto_download = False
iers.conf.iers_degraded_accuracy = "ignore"
from astropy.coordinates import TEME, ITRS, CartesianRepresentation
from astropy.coordinates.builtin_frames.utils import get_polar_motion
times = Time(jd, fr, format="jd", scale="utc")
itrs = TEME(CartesianRepresentation(r_teme.T * u.km), obstime=times).transform_to(ITRS(obstime=times))
ecefA = np.stack([itrs.x.to_value(u.km), itrs.y.to_value(u.km), itrs.z.to_value(u.km)], 1)
azA, elA, rngA = azel(ecefA)
xp, yp = get_polar_motion(times)
eop = {"delta_ut1_utc_s": [float(times.delta_ut1_utc.min()), float(times.delta_ut1_utc.max())],
       "xp_arcsec": [float(np.degrees(xp.min()) * 3600), float(np.degrees(xp.max()) * 3600)],
       "yp_arcsec": [float(np.degrees(yp.min()) * 3600), float(np.degrees(yp.max()) * 3600)],
       "note": "Astropy (bundled IERS table, predictions/extrapolation for 2026). "
               "To match reference_astropy_eop.csv set the dashboard UT1-UTC, xp, yp to these values."}
diff = np.linalg.norm(ecefA - ecef0, axis=1) * 1000
eop["max_itrs_diff_eop_vs_eop0_m"] = float(diff.max())
json.dump(eop, open("eop_used.json", "w"), indent=2)

# ------------------------------------------------ events (EOP0 geometry)
def iso(sec): return (EPOCH_UTC + timedelta(seconds=float(sec))).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "Z"
vis = el0 >= MASK_DEG
rows, i = [], 0
while i < N_STATES:
    if vis[i]:
        j = i
        while j + 1 < N_STATES and vis[j + 1]: j += 1
        trunc_s, trunc_e = i == 0, j == N_STATES - 1
        aos = t_s[i] if trunc_s else t_s[i - 1] + (MASK_DEG - el0[i - 1]) / (el0[i] - el0[i - 1])
        los = t_s[j] if trunc_e else t_s[j] + (el0[j] - MASK_DEG) / (el0[j] - el0[j + 1])
        k = i + int(np.argmax(el0[i:j + 1]))
        rows.append([iso(aos), iso(t_s[k]), iso(los), round(los - aos, 1), round(el0[k], 3),
                     round(rng0[k], 3), int(trunc_s), int(trunc_e)])
        i = j + 1
    else:
        i += 1
np.savetxt("passes_eop0.csv", np.array(rows, dtype=object), fmt="%s", delimiter=",",
           header="aos_utc,tca_utc,los_utc,duration_s,max_el_deg,range_at_tca_km,truncated_start,truncated_end", comments="")

n_ = (jd + fr) - 2451545.0                                            # low-precision Sun (AA)
Lm = np.radians((280.460 + 0.9856474 * n_) % 360); g = np.radians((357.528 + 0.9856003 * n_) % 360)
lam = Lm + np.radians(1.915) * np.sin(g) + np.radians(0.020) * np.sin(2 * g)
eps = np.radians(23.439 - 0.0000004 * n_)
sun = np.stack([np.cos(lam), np.cos(eps) * np.sin(lam), np.sin(eps) * np.sin(lam)], 1)
proj = np.einsum("ij,ij->i", r_teme, sun)
perp = np.linalg.norm(r_teme - proj[:, None] * sun, axis=1)
gfun = np.where(proj < 0, perp - RE, 1e3)                            # <0 => in cylindrical shadow
ecl = gfun < 0
ev = []
for k in np.where(np.diff(ecl.astype(int)) != 0)[0]:
    kind = "ENTRY" if ecl[k + 1] else "EXIT"
    frac = gfun[k] / (gfun[k] - gfun[k + 1]) if abs(gfun[k]) < 1e2 and abs(gfun[k + 1]) < 1e2 else 0.5
    ev.append([kind, iso(t_s[k] + frac)])
np.savetxt("eclipse_events.csv", np.array(ev, dtype=object), fmt="%s", delimiter=",",
           header="event,time_utc", comments="")

# ------------------------------------------------ write big CSVs
hdr0 = ("t_s,teme_x_km,teme_y_km,teme_z_km,teme_vx_kms,teme_vy_kms,teme_vz_kms,"
        "itrs_x_km,itrs_y_km,itrs_z_km,lat_deg,lon_deg,alt_km,az_deg,el_deg,range_km,range_rate_kms")
M0 = np.column_stack([t_s, r_teme, v_teme, ecef0, lat0, lon0, alt0, az0, el0, rng0, rr0])
np.savetxt("reference_eop0.csv", M0, delimiter=",", header=hdr0, comments="",
           fmt=["%.0f"] + ["%.6f"] * 6 + ["%.6f"] * 3 + ["%.9f", "%.9f", "%.6f", "%.6f", "%.6f", "%.6f", "%.9f"])
MA = np.column_stack([t_s, ecefA, azA, elA, rngA])
np.savetxt("reference_astropy_eop.csv", MA, delimiter=",",
           header="t_s,itrs_x_km,itrs_y_km,itrs_z_km,az_deg,el_deg,range_km", comments="",
           fmt=["%.0f"] + ["%.6f"] * 3 + ["%.6f"] * 3)

print("rows", N_STATES, "| passes", len(rows), "| eclipse events", len(ev))
print("sunlit %", round(100 * (1 - ecl.mean()), 2))
print("EOP used:", json.dumps({k: v for k, v in eop.items() if k != "note"}))
for p in rows: print("PASS", p)
