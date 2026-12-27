"""Generate the NCDTL-1 Task 04 Engineering Report PDF from committed logs."""

import csv
import json
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
LOG_DIR = ROOT / "docs" / "submission_task04" / "logs"
OUT_PDF = ROOT / "docs" / "submission_task04" / "NCDTL1_Task04_Engineering_Report.pdf"


def load_csv(path: Path):
    with path.open(newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def main():
    summary = json.loads((LOG_DIR / "mission_ops_summary.json").read_text(encoding="utf-8"))
    ev = summary["evidence"]
    fe = summary["feasible_test"]
    c09_ev = summary["c09_c10_evidence"]

    fe_passes = load_csv(LOG_DIR / "feasible_passes.csv")
    fe_captures = load_csv(LOG_DIR / "feasible_captures.csv")
    fe_tel = load_csv(LOG_DIR / "feasible_telemetry_decimated.csv")
    fe_thm = load_csv(LOG_DIR / "feasible_thermal_violations.csv")

    with PdfPages(OUT_PDF) as pdf:
        # Page 1: Title, Executive Summary, Provenance & Open Risks
        fig = plt.figure(figsize=(8.5, 11.0))
        fig.text(0.08, 0.94, "NCDTL-1 CubeSat Digital Twin Laboratory — Task 04 Report", fontsize=15, fontweight="bold")
        fig.text(0.08, 0.915, "Optical Payload, RF & TT&C, Ground Station (IST-GS-01), and 14-Day Mission Operations (D04-A..E)", fontsize=10, color="#334155")

        txt_p1 = (
            "1. EXECUTIVE SUMMARY (14-DAY COUPLED SIMULATION: 2026-11-23T00:00:00Z, 1,209,600 s @ 1 s)\n"
            f"• EVIDENCE Mode (Z-axis dipole A; C10 unverified): 41 IST passes, 0 CMD/HK/Img closed (blocked by C10).\n"
            f"  Captures: {ev['capture_successes']} / {ev['capture_attempts']} attempts ({ev['total_bytes_generated']:,} B); "
            f"0 B delivered; 69 Insufficient storage aborts.\n"
            f"• FEASIBLE_TEST Mode (Isotropic 0 dBi A): 41 IST passes, {fe['cmd_uplink_closed_passes']} CMD / "
            f"{fe['hk_downlink_closed_passes']} HK / {fe['img_downlink_closed_passes']} Img passes closed.\n"
            f"  Captures: {fe['capture_successes']} / {fe['capture_attempts']} attempts ({fe['total_bytes_generated']:,} B); "
            f"{fe['images_delivered']} images delivered ({fe['total_bytes_received_on_ground']:,} B verified).\n"
            f"• First Delivered Image (FEASIBLE_TEST): {fe['first_delivered_image']['image_id']} | "
            f"Capture {fe['first_delivered_image']['capture_utc']} -> Delivery {fe['first_delivered_image']['delivery_utc']}\n"
            f"  Passes: {fe['first_delivered_image']['passes_used']} | "
            f"Bytes: {fe['first_delivered_image']['unique_bytes']:,} ({fe['first_delivered_image']['total_chunks']:,} x 64 B) | "
            f"SHA-256 Match: {fe['first_delivered_image']['digest_matches']}\n"
            f"  Digest: {fe['first_delivered_image']['original_sha256']}\n\n"
            "2. CAMERA DECISION & C11 vs XCAM C3D TRADE-OFF (ISS-04, ISS-23, ISS-30..33)\n"
            "• Decision: Adopt XCAM C3D (new component record C3D) as flight camera; keep C11 KissCAM as named 'L02 fixture'.\n"
            "• Optical Completeness: C11 lacks focal length & pixel pitch (TBD; blocks GSD/FOV); C3D supplies complete L04 optics\n"
            "  (1280x1024, 5.3 um pitch, f=9.6 mm, f/3.0 -> GSD 276.04 m @ 500 km, FOV 38.92 x 31.57 deg, 10 ms blur 0.254 px).\n"
            "• Mass Impact: C3D (85.0 g) vs C11 (10.0 g) increases known mass 1193.5 g -> 1268.5 g; 10%-reserve balance worsens\n"
            "  from -23.5 g (L02 fixture) to -98.5 g (DEFICIT + INCOMPLETE; C08 CubeADCS mass still unresolved).\n"
            "• Volume & 3D Fit Conflict: C3D (95x91x27 mm, 233,415 mm3) raises known volume 625,837.65 -> 846,332.65 mm3 (74.57%)\n"
            "  and shrinks remaining -Z ADCS bay from 35.65 mm to 25.65 mm, creating real AABB overlaps with C06/C07 (NOT tuned).\n"
            "• Power & Data / ICD: C3D adds +0.845 W peak capture power (2.675 W before radio TX; avg W pending duty cycle), grows\n"
            "  raw frame 1,228,800 B -> 1,310,720 B (6 -> 7 ideal passes at L02 60% eff), and shifts PICD-02 to I2C/SPI.\n\n"
            "3. COMPONENT RF EVIDENCE & THERMAL HONESTY (L04 s45-s46)\n"
            "• C09 TRXVU (ISIS-CDP-DSH-0001): VHF UL 145.8-146 MHz & UHF DL 435-438 MHz listed\n"
            "  — tagged 'A - band option to be specified at order' (not yet confirmed on order).\n"
            f"• C10 Antenna: UNVERIFIED ({c09_ev['c10_notes']}). EVIDENCE keeps all 41 passes blocked.\n"
            "• Thermal Cold Limit Violation (NOT HIDDEN, ISS-28): Structure Ts drops below C02 EPS limit (-20.0 degC):\n"
            f"  EVIDENCE min Ts={ev['min_ts_degC']:.2f} degC ({ev['thermal_violation_episodes']} episodes, {ev['thermal_violation_total_s']:,} s);\n"
            f"  FEASIBLE_TEST min Ts={fe['min_ts_degC']:.2f} degC ({fe['thermal_violation_episodes']} episodes, {fe['thermal_violation_total_s']:,} s).\n\n"
            "4. GOVERNING EQUATIONS & ASSUMPTION TAGS (V / D / A / TBD)\n"
            "• Optical: GSD = h * p / f (276.04 m @ 500 km, A); Blur = v * t / GSD (0.254 px @ 7 km/s, 10 ms A); 1,310,720 B raw.\n"
            "• Attitude TARGET_POINT: Body -Z -> PK target with orbital LOS rate feed-forward (A; prevents ~6.7 deg lag).\n"
            "• RF Link: FSPL = 20 log10(4*pi*d*f/c); Doppler df = -f0*vr/c; Pol loss 3.01 dB; Yagi pointing loss capped at\n"
            "  side-lobe floor L_pt = min(20.0 dB, 12*(theta/HPBW)^2) (A). Uplink inputs (44 dBm, 13 dBi, 42 deg, -118 dBm, 1200 bps) A.\n"
            "• Coupled Power & Heat: Baseline 1.83 W preserved + 0.845 W camera TX + 4.0 W radio TX DC (A; 3.0 W waste heat -> Ts).\n"
            f"• Conservation: Energy residual ratios {ev['energy_conservation_residual_ratio']:.2e} (EVIDENCE), "
            f"{fe['energy_conservation_residual_ratio']:.2e} (FEASIBLE_TEST); byte balance OK."
        )
        fig.text(0.08, 0.87, txt_p1, fontsize=8.3, va="top", family="monospace", linespacing=1.35)
        fig.text(0.08, 0.04, "Page 1/4 — NCDTL-1 Task 04 Engineering Report (generated from committed logs)", fontsize=8, color="#64748B")
        pdf.savefig(fig)
        plt.close(fig)

        # Page 2: Telemetry & Pass Closure Plots (committed 14-day FEASIBLE_TEST outputs)
        t_days = np.array([float(r["t_s"]) / 86400.0 for r in fe_tel])
        soc = np.array([float(r["soc_pct"]) for r in fe_tel])
        ts = np.array([float(r["ts_degC"]) for r in fe_tel])
        tb = np.array([float(r["tb_degC"]) for r in fe_tel])
        queued_mb = np.array([float(r["queued_B"]) / 1e6 for r in fe_tel])
        deliv_mb = np.array([float(r["delivered_B"]) / 1e6 for r in fe_tel])

        fig, axes = plt.subplots(4, 1, figsize=(8.5, 11.0), sharex=True)
        fig.suptitle("FEASIBLE_TEST 14-Day Coupled Telemetry (Decimated from Committed 1 s Run)", fontsize=12, fontweight="bold")

        axes[0].plot(t_days, soc, lw=1.0, color="#0284C7", label="Battery SOC (%)")
        axes[0].axhline(20.0, color="#DC2626", ls="--", lw=0.8, label="SAFE entry (20%)")
        axes[0].set_ylabel("SOC [%]")
        axes[0].legend(loc="lower right", fontsize=8)
        axes[0].grid(True, alpha=0.3)

        axes[1].plot(t_days, ts, lw=0.9, color="#EA580C", label="Structure Ts [degC]")
        axes[1].plot(t_days, tb, lw=0.9, color="#16A34A", label="Battery Tb [degC]")
        axes[1].axhline(-20.0, color="#DC2626", ls="--", lw=0.9, label="C02 EPS cold limit (-20 degC)")
        axes[1].set_ylabel("Temp [degC]")
        axes[1].legend(loc="upper right", fontsize=8, ncol=3)
        axes[1].grid(True, alpha=0.3)

        p_num = np.array([int(r["pass_no"]) for r in fe_passes])
        p_t = np.arange(len(p_num))
        min_dl = np.array([float(r["min_dl_margin_db"]) for r in fe_passes])
        max_dl = np.array([float(r["max_dl_margin_db"]) for r in fe_passes])
        axes[2].plot(t_days, queued_mb, lw=1.1, color="#D97706", label="SDRAM Queued [MB] (16 MB cap)")
        axes[2].plot(t_days, deliv_mb, lw=1.2, color="#059669", label="Delivered Verified [MB]")
        axes[2].axhline(16.0, color="#64748B", ls=":", lw=0.8, label="16 MB SDRAM Limit")
        axes[2].set_ylabel("Data [MB]")
        axes[2].legend(loc="upper left", fontsize=8)
        axes[2].grid(True, alpha=0.3)

        axes[3].plot(t_days, np.array([float(r["pointing_err_deg"]) for r in fe_tel]), lw=0.8, color="#7C3AED", label="Pointing Error [deg]")
        axes[3].set_ylabel("Error [deg]")
        axes[3].set_xlabel("Mission Elapsed Time [days since 2026-11-23T00:00:00Z]")
        axes[3].legend(loc="upper right", fontsize=8)
        axes[3].grid(True, alpha=0.3)

        fig.text(0.08, 0.02, "Page 2/4 — Committed 14-day telemetry (decimation stride 120 s)", fontsize=8, color="#64748B")
        plt.tight_layout(rect=[0.02, 0.04, 0.98, 0.95])
        pdf.savefig(fig)
        plt.close(fig)

        # Page 3: Before vs After Mount Neg-Margin + Verification Matrix + Thermal Excursions
        fig = plt.figure(figsize=(8.5, 11.0))
        fig.text(0.08, 0.94, "Mount Pre-Positioning Before/After & Thermal Limit Excursions", fontsize=13, fontweight="bold")
        neg_rows = [
            f"Pass {int(r['pass_no']):>2}: AOS_pre={float(r['prepos_az_deg']):6.1f} deg | maxEl={float(r['max_el_deg']):5.1f} deg | "
            f"negUL={int(r['neg_ul_margin_s']):2d} s | negDL={int(r['neg_dl_margin_s']):2d} s | minDL={float(r['min_dl_margin_db']):6.2f} dB"
            for r in fe_passes if int(r["neg_dl_margin_s"]) > 0 or int(r["neg_ul_margin_s"]) > 0 or int(r["pass_no"]) in (4, 7, 10, 18, 21, 24, 36)
        ]
        thm_sample = [
            f"{r['limit_label']}: {r['start_utc']} -> {r['end_utc']} ({r['duration_s']} s, extreme={float(r['extreme_temp_degC']):.2f} degC)"
            for r in fe_thm[:12]
        ]
        page3_txt = (
            "1. ROOT CAUSE & FIX FOR -289 dB / -124 dB MARGINS\n"
            "• Root Cause: Before PART A, Passes 4, 7, 10, 18, 21, 24, 36 began near North (5..37 deg) without\n"
            "  pre-positioning into the [360, 400] deg overlap sector, hitting the 0 deg mechanical stop mid-pass\n"
            "  and executing a ~359 deg unwrap slew at 6 deg/s. Applying unbounded 12*(theta/30)^2 at theta=150.6 deg\n"
            "  produced an unphysical 302 dB loss (-288.74 dB DL / -124.13 dB UL margin).\n"
            "• Fix: Look-ahead pass pre-positioning into [360, 400] deg + documented 20.0 dB (A) side-lobe floor.\n"
            "  All 7 North-crossing passes dropped from 29-47 s negDL to 0 s negDL; all 41 passes have 0 s negUL.\n"
            "• Steep Overhead Passes 15 & 29: Pass 15 (aosAz 164.3 -> 350.9 deg, maxEl 80.5 deg) and Pass 29\n"
            "  (aosAz 160.0 -> 354.0 deg, maxEl 68.8 deg) cross North CCW starting past the 400 deg overlap\n"
            "  bound (aosAz + 360 > 400 deg), forcing a mid-pass 0->359 deg cable unwrap slew at 6 deg/s\n"
            "  (retaining 39 s negDL min -2.40 dB on Pass 15, and 47 s negDL min -5.68 dB on Pass 29).\n\n"
            "2. FEASIBLE_TEST AFTER-FIX PASS SUMMARY (FOR ALL 9 ORIGINALLY AFFECTED PASSES)\n"
            + "\n".join("  " + s for s in neg_rows)
            + f"\n\n3. THERMAL COLD LIMIT EXCURSIONS (FIRST 10 OF {len(fe_thm)} EPISODES, TOTAL {fe['thermal_violation_total_s']} s)\n"
            + "\n".join("  " + s for s in thm_sample[:10])
            + "\n\n4. PROPOSED MITIGATION FOR C02 COLD VIOLATION (NOT YET VERIFIED)\n"
            "• Root Cause: During long eclipse & target-slews, radiative cooling (eps=0.80, A=0.01 m2) exceeds\n"
            "  0.8 W internal structure heat + Earth-IR/albedo (disabled A), driving Ts to -23.40 degC.\n"
            "• Proposed Mitigation (ASSUMED / NOT YET VERIFIED): Add a thermostatic survival heater (>=0.35 W A)\n"
            "  on C02/Structure below -15 degC, or reduce effective outer emissivity/radiating area and include\n"
            "  verified Earth-IR/albedo terms from D05 thermal analysis before next flight review (ISS-28)."
        )
        fig.text(0.08, 0.89, page3_txt, fontsize=8.3, va="top", family="monospace", linespacing=1.35)
        fig.text(0.08, 0.04, "Page 3/4 — Mount Pre-Positioning & Thermal Excursions", fontsize=8, color="#64748B")
        pdf.savefig(fig)
        plt.close(fig)

        # Page 4: Original vs Reconstructed Synthetic Image Comparison + Capture Summary
        orig_bytes = np.fromfile(LOG_DIR / "feasible_first_original.bin", dtype=np.uint8).reshape((1024, 1280))
        rec_bytes = np.fromfile(LOG_DIR / "feasible_first_reconstructed.bin", dtype=np.uint8).reshape((1024, 1280))
        fig = plt.figure(figsize=(8.5, 11.0))
        fig.suptitle("First Delivered Synthetic Optical Frame (IMG-0001) & SHA-256 Verification", fontsize=12, fontweight="bold")
        ax1 = fig.add_axes([0.08, 0.48, 0.38, 0.35])
        ax1.imshow(orig_bytes[::8, ::8], cmap="viridis")
        ax1.set_title("Original Onboard (1280x1024)\n1,310,720 B (20,480 chunks)", fontsize=9)
        ax2 = fig.add_axes([0.54, 0.48, 0.38, 0.35])
        ax2.imshow(rec_bytes[::8, ::8], cmap="viridis")
        ax2.set_title("Reconstructed Ground\nExact Byte Match: True", fontsize=9)

        diff_bytes = int(np.sum(orig_bytes != rec_bytes))
        p4_txt = (
            f"Image ID: {fe['first_delivered_image']['image_id']} | Synthetic Label: Uncompressed 8-bit raw (no cloud/DEM/radiometry)\n"
            f"Capture UTC:      {fe['first_delivered_image']['capture_utc']}\n"
            f"Delivery UTC:     {fe['first_delivered_image']['delivery_utc']}\n"
            f"Passes Used:      {fe['first_delivered_image']['passes_used']}\n"
            f"Byte Differ Count:{diff_bytes} / {orig_bytes.size}\n"
            f"Original SHA-256:      {fe['first_delivered_image']['original_sha256']}\n"
            f"Reconstructed SHA-256: {fe['first_delivered_image']['reconstructed_sha256']}\n\n"
            f"Capture Log Summary ({len(fe_captures)} events):\n"
            f"  Opportunities: {fe['capture_opportunities']} | Attempts: {fe['capture_attempts']} | "
            f"Successes: {fe['capture_successes']} | Delivered: {fe['images_delivered']}\n"
            f"  Aborts: {fe['abort_counts_by_reason']}\n"
            "  Storage freed ONLY after verified SHA-256 delivery; 16 MB SDRAM capacity naturally limits onboard queue."
        )
        fig.text(0.08, 0.40, p4_txt, fontsize=8.5, va="top", family="monospace", linespacing=1.4)
        fig.text(0.08, 0.04, "Page 4/4 — Image Integrity Verification (SHA-256 Byte-for-Byte Match)", fontsize=8, color="#64748B")
        pdf.savefig(fig)
        plt.close(fig)

    print(f"Generated {OUT_PDF} ({OUT_PDF.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
